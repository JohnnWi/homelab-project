import Foundation

actor BeszelAPIClient {
    // BaseNetworkEngine uses this ID only to notify ServicesStore on 401.
    // Scope notifications to this client so the store cannot start a second login.
    private let notificationID = UUID()
    private var engine: BaseNetworkEngine
    private var storedAllowSelfSigned = true
    private var baseURL: String = ""
    private var fallbackURL: String = ""
    private var token: String = ""
    private var email: String = ""
    private var storedPassword: String = ""
    private var refreshTask: Task<Bool, Never>?
    private var onTokenRefreshed: (@Sendable (String) -> Void)?

    init(instanceId: UUID) {
        self.engine = BaseNetworkEngine(serviceType: .beszel, instanceId: notificationID)
    }

    // MARK: - Configuration

    func configure(url: String, token: String, fallbackUrl: String? = nil, email: String? = nil, password: String? = nil, allowSelfSigned: Bool? = nil) {
        refreshTask?.cancel()
        refreshTask = nil
        self.baseURL = Self.cleanURL(url)
        self.fallbackURL = Self.cleanURL(fallbackUrl ?? "")
        self.token = token
        self.email = email ?? ""
        storedPassword = password ?? ""
    
        if let allowSelfSigned {
            storedAllowSelfSigned = allowSelfSigned
        }
        engine = BaseNetworkEngine(serviceType: .beszel, instanceId: notificationID, allowSelfSigned: self.storedAllowSelfSigned)
    }

    /// Set a callback invoked after successful token refresh so the store can persist it
    func setTokenRefreshCallback(_ callback: @escaping @Sendable (String) -> Void) {
        self.onTokenRefreshed = callback
    }

    private func authHeaders() -> [String: String] {
        ["Content-Type": "application/json", "Authorization": "Bearer \(token)"]
    }

    private func refreshToken(rejected: String, using source: BaseNetworkEngine) async -> Bool {
        guard source === engine else { return false }
        if rejected != token { return !token.isEmpty }
        if let refreshTask { return await refreshTask.value }
        guard !email.isEmpty, !storedPassword.isEmpty else { return false }

        let task = Task { () -> Bool in
            defer { if source === engine { refreshTask = nil } }
            guard source === engine,
                  let fresh = try? await authenticate(
                    url: baseURL.isEmpty ? fallbackURL : baseURL,
                    email: email, password: storedPassword, fallbackUrl: fallbackURL
                  ), source === engine, !fresh.isEmpty else { return false }
            token = fresh
            onTokenRefreshed?(fresh)
            return true
        }
        refreshTask = task
        return await task.value
    }

    private func authenticatedRequest<T: Decodable>(path: String, method: String = "GET", headers: [String: String]? = nil, body: Data? = nil) async throws -> T {
        let rejected = token, source = engine
        let h = headers ?? authHeaders()
        do {
            return try await engine.request(baseURL: baseURL, fallbackURL: fallbackURL, path: path, method: method, headers: h, body: body)
        } catch {
            if isAuthError(error), await refreshToken(rejected: rejected, using: source), source === engine {
                return try await engine.request(baseURL: baseURL, fallbackURL: fallbackURL, path: path, method: method, headers: authHeaders(), body: body)
            }
            throw error
        }
    }

    private func isAuthError(_ error: Error) -> Bool {
        guard let apiError = error as? APIError else { return false }
        switch apiError {
        case .httpError(let code, _): return code == 401 || code == 403
        case .unauthorized: return true
        case .bothURLsFailed(let primary, let fallback):
            return isAuthError(primary) || isAuthError(fallback)
        default: return false
        }
    }

    // MARK: - Ping

    func ping() async -> Bool {
        if baseURL.isEmpty { return false }
        if await engine.pingURL("\(baseURL)/api/health", extraHeaders: authHeaders()) { return true }
        if !fallbackURL.isEmpty {
            return await engine.pingURL("\(fallbackURL)/api/health", extraHeaders: authHeaders())
        }
        return false
    }

    // MARK: - Authentication (PocketBase)

    func authenticate(url: String, email: String, password: String, fallbackUrl: String? = nil) async throws -> String {
        let cleanURL = Self.cleanURL(url)
        do {
            return try await authenticateAgainst(url: cleanURL, email: email, password: password)
        } catch {
            guard error is URLError else { throw error }
            let cleanFallback = Self.cleanURL(fallbackUrl ?? "")
            guard !cleanFallback.isEmpty, cleanFallback != cleanURL else { throw error }
            return try await authenticateAgainst(url: cleanFallback, email: email, password: password)
        }
    }

    private func authenticateAgainst(url: String, email: String, password: String) async throws -> String {
        guard let authURL = URL(string: "\(url)/api/collections/users/auth-with-password") else {
            throw APIError.invalidURL
        }

        let body = try JSONEncoder().encode(["identity": email, "password": password])
        var req = URLRequest(url: authURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        req.timeoutInterval = 20

        let session = BaseNetworkEngine.authSession(allowSelfSigned: storedAllowSelfSigned, timeout: 20)
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw APIError.custom("Authentication failed. Check your credentials and URL.")
        }

        let decoded = try JSONDecoder().decode(BeszelAuthResponse.self, from: data)
        return decoded.token
    }

    // MARK: - Systems

    func getSystems() async throws -> BeszelSystemsResponse {
        let perPage = 50
        var systems: [BeszelSystem] = []
        var totalItems: Int?
        for page in 1...20 {
            let response: BeszelSystemsResponse = try await authenticatedRequest(
                path: "/api/collections/systems/records?sort=-updated&perPage=\(perPage)&page=\(page)"
            )
            systems.append(contentsOf: response.items)
            totalItems = response.totalItems ?? totalItems
            if let totalItems, systems.count >= totalItems { break }
            if response.items.count < perPage { break }
        }
        return BeszelSystemsResponse(items: systems, totalItems: totalItems, page: 1, perPage: perPage)
    }

    func getSystem(id: String) async throws -> BeszelSystem {
        return try await authenticatedRequest(path: "/api/collections/systems/records/\(id)")
    }

    func getSystemRecords(systemId: String, limit: Int = 60) async throws -> BeszelRecordsResponse {
        let filter = "system='\(systemId)'".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return try await authenticatedRequest(path: "/api/collections/system_stats/records?filter=(\(filter))&sort=-created&perPage=\(limit)")
    }

    // MARK: - System Details

    func getSystemDetails(systemId: String) async throws -> BeszelSystemDetails? {
        let filter = "system='\(systemId)'".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let response: BeszelSystemDetailsResponse = try await authenticatedRequest(path: "/api/collections/system_details/records?filter=(\(filter))&perPage=1")
        return response.items.first
    }

    // MARK: - S.M.A.R.T. Devices

    func getSmartDevices(systemId: String) async throws -> [BeszelSmartDevice] {
        let filter = "system='\(systemId)'".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let response: BeszelSmartDevicesResponse = try await authenticatedRequest(path: "/api/collections/smart_devices/records?filter=\(filter)&perPage=50")
        return response.items
    }

    // MARK: - Containers

    func getContainers(systemId: String) async throws -> [BeszelContainerRecord] {
        let filter = "system='\(systemId)'".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let response: BeszelContainersResponse = try await authenticatedRequest(path: "/api/collections/containers/records?filter=(\(filter))&perPage=200")
        return response.items
    }

    func getContainerStats(systemId: String, limit: Int = 60) async throws -> [BeszelContainerStatsRecord] {
        let filter = "system='\(systemId)'".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let response: BeszelContainerStatsResponse = try await authenticatedRequest(path: "/api/collections/container_stats/records?filter=(\(filter))&sort=-created&perPage=\(limit)")
        return response.items
    }

    func getContainerLogs(systemId: String, containerId: String) async throws -> String {
        let system = systemId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? systemId
        let container = containerId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? containerId
        let path = "/api/beszel/containers/logs?system=\(system)&container=\(container)"
        let rejected = token, source = engine
        do {
            return try await engine.requestString(
                baseURL: baseURL, fallbackURL: fallbackURL,
                path: path,
                headers: authHeaders()
            )
        } catch {
            if isAuthError(error), await refreshToken(rejected: rejected, using: source), source === engine {
                return try await engine.requestString(
                    baseURL: baseURL, fallbackURL: fallbackURL,
                    path: path,
                    headers: authHeaders()
                )
            }
            throw error
        }
    }

    func getContainerInfo(systemId: String, containerId: String) async throws -> String {
        let system = systemId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? systemId
        let container = containerId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? containerId
        let path = "/api/beszel/containers/info?system=\(system)&container=\(container)"
        let rejected = token, source = engine
        let data: Data
        do {
            data = try await engine.requestData(
                baseURL: baseURL, fallbackURL: fallbackURL,
                path: path,
                headers: authHeaders()
            )
        } catch {
            if isAuthError(error), await refreshToken(rejected: rejected, using: source), source === engine {
                let retryData = try await engine.requestData(
                    baseURL: baseURL, fallbackURL: fallbackURL,
                    path: path,
                    headers: authHeaders()
                )
                if let json = try? JSONSerialization.jsonObject(with: retryData),
                   let pretty = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]),
                   let prettyString = String(data: pretty, encoding: .utf8) {
                    return prettyString
                }
                return String(data: retryData, encoding: .utf8) ?? ""
            }
            throw error
        }

        if let json = try? JSONSerialization.jsonObject(with: data),
           let pretty = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]),
           let prettyString = String(data: pretty, encoding: .utf8) {
            return prettyString
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - Helpers

    private static func cleanURL(_ url: String) -> String {
        url.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
    }
}
