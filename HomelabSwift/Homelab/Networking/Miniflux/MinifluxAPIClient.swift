import Foundation

/// Redirects are refused so the token never reaches another host.
private final class MinifluxRedirectPolicy: NSObject, URLSessionDataDelegate {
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

/// One Miniflux base URL together with the credentials used to access it.
private struct MinifluxServer: Sendable {
    let base: String
    let token: String
    let session: URLSession

    func request<T: Decodable & Sendable>(
        _ type: T.Type, path: String, query: [URLQueryItem] = []
    ) async throws -> T {
        var request = URLRequest(url: try MinifluxAPIClient.endpoint(base: base, path: path, query: query))
        request.httpMethod = "GET"
        let body = try await send(request, accepted: 200..<300)
        do {
            return try MinifluxAPIClient.decoder().decode(type, from: body)
        } catch {
            throw APIError.decodingError(error)
        }
    }

    private func send(_ original: URLRequest, accepted: Range<Int>) async throws -> Data {
        var request = original
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(token, forHTTPHeaderField: "X-Auth-Token")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request, delegate: MinifluxRedirectPolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard accepted.contains(http.statusCode) else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        return body
    }

    func panel<T: Sendable>(_ read: @Sendable () async throws -> T) async throws -> MinifluxPanel<T> {
        do {
            return .available(try await read())
        } catch {
            try Task.checkCancellation()
            if case .httpError(statusCode: 403, body: _)? = error as? APIError { return .forbidden }
            return .failed
        }
    }
}

/// Client for the official Miniflux REST API.
actor MinifluxAPIClient {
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
        _ = try await withServer { _, profile in profile }
    }

    func ping() async -> Bool {
        (try? await authenticate()) != nil
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    static let unreadQuery = [
        URLQueryItem(name: "status", value: "unread"),
        URLQueryItem(name: "limit", value: "10"),
        URLQueryItem(name: "order", value: "published_at"),
        URLQueryItem(name: "direction", value: "desc")
    ]

    func getSummary() async throws -> MinifluxSummary {
        try await withServer { server, profile in
            async let feeds = server.request([MinifluxFeed].self, path: "feeds")
            let counters = try await server.request(MinifluxCounters.self, path: "feeds/counters")
            return try await MinifluxSummary(username: profile.username, feeds: feeds.count, unread: counters.unread)
        }
    }

    func getDashboardSnapshot() async throws -> MinifluxDashboardSnapshot {
        try await withServer { server, profile in
            async let feeds = server.panel { try await server.request([MinifluxFeed].self, path: "feeds") }
            async let categories = server.panel { try await server.request([MinifluxCategory].self, path: "categories") }
            async let counters = server.panel { try await server.request(MinifluxCounters.self, path: "feeds/counters") }
            async let entries = server.panel {
                try await server.request(MinifluxEntries.self, path: "entries", query: Self.unreadQuery)
            }
            return try await MinifluxDashboardSnapshot(
                profile: profile, feeds: feeds, categories: categories, counters: counters, entries: entries
            )
        }
    }

    private func withServer<T: Sendable>(
        _ read: @Sendable (MinifluxServer, MinifluxProfile) async throws -> T
    ) async throws -> T {
        guard !token.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        guard token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw APIError.unauthorized }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = MinifluxServer(base: base, token: token, session: session)
            let profile: MinifluxProfile
            do {
                profile = try await server.request(MinifluxProfile.self, path: "me")
                guard !profile.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw APIError.unauthorized
                }
            } catch APIError.httpError(statusCode: 403, body: _) {
                failure = APIError.unauthorized
                continue
            } catch {
                failure = error
                continue
            }
            return try await read(server, profile)
        }
        throw failure
    }

    static func endpoint(base: String, path: String, query: [URLQueryItem] = []) throws -> URL {
        let raw = base.contains("://") ? base : "https://" + base
        guard var parts = URLComponents(string: raw),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              let host = parts.host, !host.isEmpty else { throw APIError.invalidURL }
        var prefix = parts.percentEncodedPath
        while prefix.hasSuffix("/") { prefix.removeLast() }
        parts.percentEncodedPath = prefix + "/v1/" + path
        parts.queryItems = query.isEmpty ? nil : query
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        return url
    }
}
