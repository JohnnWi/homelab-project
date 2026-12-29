import Foundation

actor CraftyAPIClient {
    private let instanceId: UUID
    private var engine: BaseNetworkEngine
    private var storedAllowSelfSigned = true
    private var baseURL: String = ""
    private var fallbackURL: String = ""
    private var username: String = ""
    private var password: String = ""
    private var token: String = ""
    private var isRefreshing = false
    private var onTokenRefreshed: (@Sendable (String) -> Void)?

    init(instanceId: UUID) {
        self.instanceId = instanceId
        self.engine = BaseNetworkEngine(serviceType: .craftyController, instanceId: instanceId)
    }

    func configure(
        url: String,
        username: String,
        password: String,
        token: String,
        fallbackUrl: String? = nil
    , allowSelfSigned: Bool? = nil) {
        self.baseURL = Self.cleanURL(url)
        self.fallbackURL = Self.cleanURL(fallbackUrl ?? "")
        self.username = username
        self.password = password
        self.token = token
    
        if let allowSelfSigned {
            storedAllowSelfSigned = allowSelfSigned
        }
        engine = BaseNetworkEngine(serviceType: .craftyController, instanceId: self.instanceId, allowSelfSigned: self.storedAllowSelfSigned)
    }

    func ping() async -> Bool {
        guard !baseURL.isEmpty else { return false }
        let primary = await engine.pingURL(
            "\(baseURL)/api/v2/servers",
            extraHeaders: authHeaders()
        )
        if primary { return true }
        guard !fallbackURL.isEmpty else { return false }
        return await engine.pingURL(
            "\(fallbackURL)/api/v2/servers",
            extraHeaders: authHeaders()
        )
    }

    func authenticate(
        url: String,
        username: String,
        password: String,
        fallbackUrl: String? = nil
    ) async throws -> String {
        let cleanURL = Self.cleanURL(url)
        let body = try JSONEncoder().encode(CraftyLoginRequest(username: username, password: password))
        let response: CraftyEnvelope<CraftyLoginData> = try await engine.request(
            baseURL: cleanURL,
            fallbackURL: Self.cleanURL(fallbackUrl ?? ""),
            path: "/api/v2/auth/login",
            method: "POST",
            headers: ["Content-Type": "application/json"],
            body: body
        )
        guard let token = response.data.token, !token.isEmpty else {
            throw APIError.custom("Crafty login failed")
        }
        return token
    }

    func setTokenRefreshCallback(_ callback: @escaping @Sendable (String) -> Void) {
        onTokenRefreshed = callback
    }

    private func refreshToken() async -> Bool {
        guard !username.isEmpty, !password.isEmpty, !isRefreshing else { return false }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            token = try await authenticate(
                url: baseURL,
                username: username,
                password: password,
                fallbackUrl: fallbackURL
            )
            onTokenRefreshed?(token)
            return true
        } catch {
            return false
        }
    }

    private func withAuthRetry<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch {
            guard isAuthError(error), await refreshToken() else { throw error }
            return try await operation()
        }
    }

    private func isAuthError(_ error: Error) -> Bool {
        guard let apiError = error as? APIError else { return false }
        switch apiError {
        case .unauthorized, .httpError(401, _):
            return true
        case .bothURLsFailed(let primaryError, let fallbackError):
            return isAuthError(primaryError) || isAuthError(fallbackError)
        default:
            return false
        }
    }

    func getServers() async throws -> [CraftyServer] {
        try await withAuthRetry {
            let response: CraftyEnvelope<[CraftyServer]> = try await engine.request(
                baseURL: baseURL,
                fallbackURL: fallbackURL,
                path: "/api/v2/servers",
                headers: authHeaders()
            )
            return response.data
        }
    }

    func getServerStats(serverId: String) async throws -> CraftyServerStats {
        try await withAuthRetry {
            let response: CraftyEnvelope<CraftyServerStats> = try await engine.request(
                baseURL: baseURL,
                fallbackURL: fallbackURL,
                path: "/api/v2/servers/\(serverId)/stats",
                headers: authHeaders()
            )
            return response.data
        }
    }

    func getServerLogs(serverId: String, file: Bool = false, raw: Bool = false) async throws -> [String] {
        try await withAuthRetry {
            let response: CraftyEnvelope<[String]> = try await engine.request(
                baseURL: baseURL,
                fallbackURL: fallbackURL,
                path: "/api/v2/servers/\(serverId)/logs?file=\(file)&raw=\(raw)",
                headers: authHeaders()
            )
            return response.data
        }
    }

    func sendCommand(serverId: String, command: String) async throws {
        let trimmed = command
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"^/+"#, with: "", options: .regularExpression)
        guard !trimmed.isEmpty else { return }

        try await withAuthRetry {
            var headers = authHeaders()
            headers["Content-Type"] = "text/plain"

            let response: CraftyStatusResponse = try await engine.request(
                baseURL: baseURL,
                fallbackURL: fallbackURL,
                path: "/api/v2/servers/\(serverId)/stdin",
                method: "POST",
                headers: headers,
                body: Data(trimmed.utf8)
            )
            try response.requireSuccess()
        }
    }

    func sendAction(serverId: String, action: CraftyAction) async throws {
        try await withAuthRetry {
            let response: CraftyStatusResponse = try await engine.request(
                baseURL: baseURL,
                fallbackURL: fallbackURL,
                path: "/api/v2/servers/\(serverId)/action/\(action.rawValue)",
                method: "POST",
                headers: authHeaders()
            )
            try response.requireSuccess()
        }
    }

    private func authHeaders() -> [String: String] {
        guard !token.isEmpty else { return [:] }
        return ["Authorization": "Bearer \(token)"]
    }

    private static func cleanURL(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
    }
}

struct CraftyEnvelope<T: Codable>: Codable {
    let status: String
    let data: T
}

private struct CraftyStatusResponse: Codable {
    let status: String
    let error: String?
    let errorData: String?

    enum CodingKeys: String, CodingKey {
        case status
        case error
        case errorData = "error_data"
    }

    func requireSuccess() throws {
        guard status.compare("ok", options: .caseInsensitive) == .orderedSame else {
            throw APIError.custom(errorData ?? error ?? "Crafty action failed")
        }
    }
}

struct CraftyLoginRequest: Codable {
    let username: String
    let password: String
}

struct CraftyLoginData: Codable {
    let token: String?
    let userID: String?

    enum CodingKeys: String, CodingKey {
        case token
        case userID = "user_id"
    }
}

struct CraftyServer: Codable, Identifiable, Hashable {
    let serverID: String
    let serverUUID: String?
    let serverName: String
    let type: String?
    let serverPort: Int?

    var id: String { serverID }

    enum CodingKeys: String, CodingKey {
        case serverID = "server_id"
        case serverUUID = "server_uuid"
        case serverName = "server_name"
        case type
        case serverPort = "server_port"
    }
}

struct CraftyServerStats: Codable, Hashable {
    let running: Bool
    let cpu: Double?
    let mem: String?
    let memPercent: Double?
    let online: Int?
    let max: Int?
    let worldName: String?
    let version: String?
    let updating: Bool
    let waitingStart: Bool
    let crashed: Bool
    let downloading: Bool

    enum CodingKeys: String, CodingKey {
        case running
        case cpu
        case mem
        case memPercent = "mem_percent"
        case online
        case max
        case worldName = "world_name"
        case version
        case updating
        case waitingStart = "waiting_start"
        case crashed
        case downloading
    }
}

enum CraftyAction: String {
    case start = "start_server"
    case stop = "stop_server"
    case restart = "restart_server"
    case backup = "backup_server"
    case kill = "kill_server"
    case updateExecutable = "update_executable"
}
