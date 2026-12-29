import Foundation

actor DockmonAPIClient {
    private let instanceId: UUID
    private var engine: BaseNetworkEngine
    private var storedAllowSelfSigned = true
    private var baseURL: String = ""
    private var fallbackURL: String = ""
    private var apiKey: String = ""

    init(instanceId: UUID) {
        self.instanceId = instanceId
        self.engine = BaseNetworkEngine(serviceType: .dockmon, instanceId: instanceId)
    }

    func configure(url: String, apiKey: String, fallbackUrl: String? = nil, allowSelfSigned: Bool? = nil) {
        baseURL = Self.cleanURL(url)
        fallbackURL = Self.cleanURL(fallbackUrl ?? "")
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if let allowSelfSigned {
            storedAllowSelfSigned = allowSelfSigned
        }
        engine = BaseNetworkEngine(serviceType: .dockmon, instanceId: instanceId, allowSelfSigned: storedAllowSelfSigned)
    }

    func ping() async -> Bool {
        guard !baseURL.isEmpty else { return false }
        let headers = authHeaders(apiKey: apiKey)
        let primary = await engine.pingURL("\(baseURL)/api/hosts", extraHeaders: headers)
        if primary { return true }
        guard !fallbackURL.isEmpty else { return false }
        return await engine.pingURL("\(fallbackURL)/api/hosts", extraHeaders: headers)
    }

    func authenticate(url: String, apiKey: String, fallbackUrl: String? = nil) async throws {
        do {
            _ = try await requestData(
                baseURL: Self.cleanURL(url),
                fallbackURL: Self.cleanURL(fallbackUrl ?? ""),
                path: "/api/hosts",
                headers: authHeaders(apiKey: apiKey)
            )
        } catch {
            throw mapError(error)
        }
    }

    func getHosts() async throws -> [DockmonHost] {
        let response: DockmonHostsResponse = try await request(path: "/api/hosts")
        return response.hosts
    }

    func getContainers(hostId: String? = nil) async throws -> [DockmonContainer] {
        let response: DockmonContainersResponse = try await request(path: containersPath(hostId: hostId))
        return response.containers
    }

    func getDashboard() async throws -> DockmonDashboardData {
        let hosts = try await getHosts()
        var containersByHost: [String: [DockmonContainer]] = [:]

        if hosts.isEmpty {
            let containers = (try? await getContainers(hostId: nil)) ?? []
            return DockmonDashboardData(hosts: [], containersByHost: ["__all__": containers])
        }

        for host in hosts {
            containersByHost[host.id] = (try? await getContainers(hostId: host.id)) ?? []
        }

        return DockmonDashboardData(hosts: hosts, containersByHost: containersByHost)
    }

    func getSummary() async throws -> DockmonSummary {
        let dashboard = try await getDashboard()
        return DockmonSummary(
            runningContainers: dashboard.runningContainers,
            totalContainers: dashboard.totalContainers,
            updateCount: dashboard.updateCount
        )
    }

    func restartContainer(_ container: DockmonContainer) async throws -> DockmonActionResponse {
        try await requestAction(path: containerPath(container, suffix: "restart"))
    }

    func updateContainer(_ container: DockmonContainer) async throws -> DockmonActionResponse {
        try await requestAction(path: containerPath(container, suffix: "execute-update"))
    }

    private struct LogsResponse: Decodable {
        struct Entry: Decodable { let log: String }
        let logs: [Entry]
    }

    func getContainerLogs(_ container: DockmonContainer, tail: Int = 200) async throws -> String {
        let path = try containerPath(container, suffix: "logs")
        let response: LogsResponse = try await request(path: "\(path)?tail=\(max(1, tail))")
        return response.logs.map(\.log).joined(separator: "\n")
    }

    private func containersPath(hostId: String?) -> String {
        guard let hostId = hostId?.trimmingCharacters(in: .whitespacesAndNewlines), !hostId.isEmpty else {
            return "/api/containers"
        }
        var components = URLComponents()
        components.path = "/api/containers"
        components.queryItems = [URLQueryItem(name: "host_id", value: hostId)]
        return components.url?.absoluteString ?? "/api/containers?host_id=\(hostId)"
    }

    private func containerPath(_ container: DockmonContainer, suffix: String) throws -> String {
        guard let host = container.hostId, !host.isEmpty,
              !host.contains("/"), !container.id.contains("/") else {
            throw APIError.custom("Invalid DockMon host or container ID.")
        }
        return "/api/hosts/\(host)/containers/\(container.id)/\(suffix)"
    }

    private func authHeaders(apiKey: String) -> [String: String] {
        [
            "Authorization": "Bearer \(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))",
            "Content-Type": "application/json",
            "Accept": "application/json"
        ]
    }

    private static func cleanURL(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
    }

    private func request<T: Decodable>(
        path: String,
        method: String = "GET",
        body: Data? = nil
    ) async throws -> T {
        do {
            return try await engine.request(
                baseURL: baseURL,
                fallbackURL: fallbackURL,
                path: path,
                method: method,
                headers: authHeaders(apiKey: apiKey),
                body: body
            )
        } catch {
            throw mapError(error)
        }
    }

    private func requestAction(path: String, body: Data? = nil) async throws -> DockmonActionResponse {
        do {
            let data = try await engine.requestData(
                baseURL: baseURL,
                fallbackURL: fallbackURL,
                path: path,
                method: "POST",
                headers: authHeaders(apiKey: apiKey),
                body: body
            )
            guard !data.isEmpty else {
                return DockmonActionResponse()
            }
            return (try? JSONDecoder().decode(DockmonActionResponse.self, from: data))
                ?? DockmonActionResponse(message: String(data: data, encoding: .utf8))
        } catch {
            throw mapError(error)
        }
    }

    private func requestData(
        baseURL: String,
        fallbackURL: String,
        path: String,
        headers: [String: String]
    ) async throws -> Data {
        do {
            return try await engine.requestData(
                baseURL: baseURL,
                fallbackURL: fallbackURL,
                path: path,
                headers: headers
            )
        } catch {
            throw mapError(error)
        }
    }

    private func mapError(_ error: Error) -> APIError {
        let t = Translations.current()
        if let apiError = error as? APIError {
            switch apiError {
            case .httpError(let statusCode, _):
                if statusCode == 401 || statusCode == 403 {
                    return .custom(t.dockmonErrorInvalidCredentials)
                }
            case .bothURLsFailed(let primary, let fallback):
                return .bothURLsFailed(primaryError: mapError(primary), fallbackError: mapError(fallback))
            default:
                break
            }
            return apiError
        }
        return .custom(error.localizedDescription)
    }
}
