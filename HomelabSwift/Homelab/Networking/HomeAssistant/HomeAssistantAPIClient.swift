import Foundation

/// Redirects are refused so the bearer token never reaches another host.
private final class HomeAssistantRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// Client for the official Home Assistant REST API.
actor HomeAssistantAPIClient {
    let instanceId: UUID
    private var bases: [String] = []
    private var dashboardBase: String?
    private var token = ""
    private var insecure = true

    init(instanceId: UUID) { self.instanceId = instanceId }

    func configure(url: String, token: String, fallbackUrl: String?, allowSelfSigned: Bool?) {
        dashboardBase = nil
        bases = [url, fallbackUrl ?? ""].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        insecure = allowSelfSigned ?? true
    }

    func authenticate() async throws {
        try await withServer(timeout: 20) { base, session in
            let status = try await self.get(HomeAssistantStatus.self, path: "", base: base, session: session)
            guard status.message == "API running." else {
                throw APIError.decodingError(URLError(.cannotParseResponse))
            }
        }
    }

    func ping() async -> Bool { (try? await authenticate()) != nil }

    func getDashboardSnapshot() async throws -> HomeAssistantDashboardSnapshot {
        // Large installations return several megabytes from /api/states.
        let (base, snapshot) = try await withServer(timeout: 30) { base, session in
            let config = try await self.get(HomeAssistantConfig.self, path: "config", base: base, session: session)
            let states = try await self.get(HomeAssistantStates.self, path: "states", base: base, session: session)
            return (base, HomeAssistantDashboardSnapshot(config: config, entities: states.entities))
        }
        dashboardBase = base
        return snapshot
    }

    func callService(domain: String, service: String, entityId: String) async throws {
        try await post(path: "services/\(domain)/\(service)", body: ["entity_id": entityId])
    }

    private func post<Body: Encodable>(path: String, body: Body) async throws {
        // Never replay a command on fallback after an ambiguous timeout.
        guard let base = dashboardBase ?? bases.first, !token.isEmpty else {
            throw APIError.notConfigured
        }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 30)
        defer { session.finishTasksAndInvalidate() }
        var request = try makeRequest(base: base, path: path)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        _ = try await send(request, session: session, accepted: 200...200)
    }

    private func makeRequest(base: String, path: String) throws -> URLRequest {
        var request = URLRequest(url: try Self.endpoint(base: base, path: path))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func send(_ request: URLRequest, session: URLSession, accepted: ClosedRange<Int>) async throws -> Data {
        let (body, response) = try await session.data(for: request, delegate: HomeAssistantRedirectPolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if [401, 403].contains(http.statusCode) { throw APIError.unauthorized }
        guard accepted.contains(http.statusCode) else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        return body
    }

    /// Runs the whole read against one server, moving to the fallback URL only if it fails.
    private func withServer<T: Sendable>(
        timeout: TimeInterval,
        _ read: @Sendable (String, URLSession) async throws -> T
    ) async throws -> T {
        guard !token.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: timeout)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            do {
                return try await read(base, session)
            } catch {
                failure = error
            }
        }
        throw failure
    }

    private func get<T: Decodable & Sendable>(
        _ type: T.Type, path: String, base: String, session: URLSession
    ) async throws -> T {
        let request = try makeRequest(base: base, path: path)
        let body = try await send(request, session: session, accepted: 200...299)
        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            throw APIError.decodingError(error)
        }
    }

    static func endpoint(base: String, path: String) throws -> URL {
        let raw = base.contains("://") ? base : "https://" + base
        guard var parts = URLComponents(string: raw),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              let host = parts.host, !host.isEmpty else { throw APIError.invalidURL }
        var prefix = parts.percentEncodedPath
        while prefix.hasSuffix("/") { prefix.removeLast() }
        // The status endpoint is "/api/": the trailing slash is required.
        parts.percentEncodedPath = prefix + "/api/" + path
        parts.query = nil
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        return url
    }
}
