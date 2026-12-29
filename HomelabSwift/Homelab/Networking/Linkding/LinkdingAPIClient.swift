import Foundation

/// Redirects are refused so the token never reaches another host.
private final class LinkdingRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// One Linkding base URL together with the credentials used to access it.
private struct LinkdingServer: Sendable {
    let base: String
    let token: String
    let session: URLSession

    func request<T: Decodable & Sendable>(
        _ type: T.Type, path: String, limit: Int? = nil
    ) async throws -> T {
        let request = try LinkdingAPIClient.makeRequest(base: base, path: path, limit: limit, token: token)
        let body = try await send(request)
        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            throw APIError.decodingError(error)
        }
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (body, response) = try await session.data(for: request, delegate: LinkdingRedirectPolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        return body
    }

    func panel<T: Sendable>(_ read: @Sendable () async throws -> T) async throws -> LinkdingPanel<T> {
        do {
            return .available(try await read())
        } catch {
            try Task.checkCancellation()
            if case .httpError(statusCode: 403, body: _)? = error as? APIError { return .forbidden }
            return .failed
        }
    }
}

/// Client for the official Linkding REST API.
actor LinkdingAPIClient {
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

    func getSummary() async throws -> LinkdingSummary {
        try await withServer { server, username in
            async let active = server.request(LinkdingCount.self, path: "bookmarks/", limit: LinkdingBookmark.pageLimit)
            let tags = try await server.request(LinkdingCount.self, path: "tags/", limit: LinkdingTag.pageLimit)
            return try await LinkdingSummary(username: username, active: active.count, tags: tags.count)
        }
    }

    func getDashboardSnapshot() async throws -> LinkdingDashboardSnapshot {
        try await withServer { server, username in
            async let bookmarks = server.panel {
                try await server.request(LinkdingPage<LinkdingBookmark>.self, path: "bookmarks/", limit: LinkdingBookmark.pageLimit)
            }
            async let tags = server.panel {
                try await server.request(LinkdingPage<LinkdingTag>.self, path: "tags/", limit: LinkdingTag.pageLimit)
            }
            let archived = try await server.panel {
                try await server.request(LinkdingCount.self, path: "bookmarks/archived/", limit: 1).count
            }
            return try await LinkdingDashboardSnapshot(
                username: username, bookmarks: bookmarks, archived: archived, tags: tags
            )
        }
    }

    private func withServer<T: Sendable>(
        _ read: @Sendable (LinkdingServer, String?) async throws -> T
    ) async throws -> T {
        guard !token.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        guard token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw APIError.unauthorized }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = LinkdingServer(base: base, token: token, session: session)
            let username: String?
            do {
                username = try await server.request(LinkdingProfile.self, path: "user/profile/").username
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

    static func makeRequest(base: String, path: String, limit: Int?, token: String) throws -> URLRequest {
        let raw = base.contains("://") ? base : "https://" + base
        guard var parts = URLComponents(string: raw),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              let host = parts.host, !host.isEmpty else { throw APIError.invalidURL }
        var prefix = parts.percentEncodedPath
        while prefix.hasSuffix("/") { prefix.removeLast() }
        parts.percentEncodedPath = prefix + "/api/" + path
        parts.queryItems = limit.map { [
            URLQueryItem(name: "limit", value: String($0)),
            URLQueryItem(name: "offset", value: "0")
        ] }
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Token " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}
