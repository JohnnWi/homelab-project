import Foundation

/// Redirects are refused so the token never reaches another host.
private final class GotifyResponsePolicy: NSObject, URLSessionDataDelegate {
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    willCacheResponse proposedResponse: CachedURLResponse,
                    completionHandler: @escaping (CachedURLResponse?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// One Gotify base URL together with the credentials used to access it.
private struct GotifyServer: Sendable {
    let base: String
    let token: String
    let session: URLSession

    func request<T: Decodable & Sendable>(
        _ type: T.Type, path: String, query: [URLQueryItem] = []
    ) async throws -> T {
        var request = URLRequest(url: try GotifyAPIClient.endpoint(base: base, path: path, query: query))
        request.httpMethod = "GET"
        let body = try await send(request)
        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            throw APIError.decodingError(error)
        }
    }

    private func send(_ original: URLRequest) async throws -> Data {
        var request = original
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(token, forHTTPHeaderField: "X-Gotify-Key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request, delegate: GotifyResponsePolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard http.statusCode == 200 else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        return body
    }

    func messages() async throws -> [GotifyMessage] {
        let page = try await request(GotifyPage.self, path: "message", query: [
            URLQueryItem(name: "limit", value: String(GotifyPage.limit))
        ])
        return Array(page.messages.prefix(GotifyPage.limit))
    }

    func panel<T: Sendable>(_ read: @Sendable () async throws -> T) async throws -> GotifyPanel<T> {
        do {
            return .available(try await read())
        } catch {
            try Task.checkCancellation()
            if case .httpError(statusCode: 403, body: _)? = error as? APIError { return .forbidden }
            return .failed
        }
    }
}

/// Client for the official Gotify REST API.
actor GotifyAPIClient {
    let instanceId: UUID
    private var bases: [String] = []
    private var token = ""
    private var insecure = true

    init(instanceId: UUID) { self.instanceId = instanceId }

    func configure(url: String, token: String, fallbackUrl: String?, allowSelfSigned: Bool?) {
        bases = [url, fallbackUrl ?? ""].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        insecure = allowSelfSigned ?? true
    }

    func authenticate() async throws {
        _ = try await withServer { _, username in username }
    }

    func ping() async -> Bool {
        (try? await authenticate()) != nil
    }

    func getSummary() async throws -> GotifySummary {
        try await withServer { server, _ in
            async let version = server.request(GotifyVersion.self, path: "version")
            async let apps = server.request([GotifyApplication].self, path: "application")
            async let messages = server.messages()
            return try await GotifySummary(version: version.version, applications: apps.count, messages: messages.count)
        }
    }

    func getDashboardSnapshot() async throws -> GotifyDashboardSnapshot {
        try await withServer { server, username in
            async let status = server.panel {
                let version = try await server.request(GotifyVersion.self, path: "version")
                let health = try await server.request(GotifyHealth.self, path: "health")
                return GotifyStatus(version: version.version, health: health, user: username)
            }
            async let apps = server.panel { try await server.request([GotifyApplication].self, path: "application") }
            async let clients = server.panel { try await server.request([GotifyClient].self, path: "client") }
            async let messages = server.panel { try await server.messages() }
            return try await GotifyDashboardSnapshot(
                server: status, applications: apps, clients: clients, messages: messages
            )
        }
    }

    private func withServer<T: Sendable>(
        _ read: @Sendable (GotifyServer, String) async throws -> T
    ) async throws -> T {
        guard !token.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        guard token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw APIError.unauthorized }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = GotifyServer(base: base, token: token, session: session)
            let username: String
            do {
                username = try await server.request(GotifyUser.self, path: "current/user").name
                guard !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw APIError.unauthorized
                }
            } catch APIError.httpError(statusCode: 403, body: _) {
                failure = APIError.unauthorized
                continue
            } catch {
                failure = error
                continue
            }
            return try await read(server, username)
        }
        throw failure
    }

    static func endpoint(base: String, path: String, query: [URLQueryItem] = []) throws -> URL {
        let raw = base.contains("://") ? base : "https://" + base
        guard var parts = URLComponents(string: raw),
              parts.user == nil, parts.password == nil,
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              let host = parts.host, !host.isEmpty else { throw APIError.invalidURL }
        var prefix = parts.percentEncodedPath
        while prefix.hasSuffix("/") { prefix.removeLast() }
        parts.percentEncodedPath = prefix + "/" + path
        parts.queryItems = query.isEmpty ? nil : query
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        return url
    }
}
