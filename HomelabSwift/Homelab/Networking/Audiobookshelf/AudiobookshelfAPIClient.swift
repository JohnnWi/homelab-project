import Foundation

/// Redirects are refused so the token never reaches another host.
private final class AudiobookshelfRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// One Audiobookshelf base URL together with the credentials used to access it.
private struct AudiobookshelfServer: Sendable {
    let base: String
    let token: String
    let session: URLSession

    func request<T: Decodable & Sendable>(
        _ type: T.Type, path: String, query: [URLQueryItem] = [], method: String = "GET"
    ) async throws -> T {
        var request = URLRequest(url: try AudiobookshelfAPIClient.endpoint(base: base, path: path, query: query))
        request.httpMethod = method
        let body = try await send(request, accepted: 200..<300)
        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            throw APIError.decodingError(error)
        }
    }

    private func send(_ original: URLRequest, accepted: Range<Int>) async throws -> Data {
        var request = original
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request, delegate: AudiobookshelfRedirectPolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard accepted.contains(http.statusCode) else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        return body
    }

    func libraries() async throws -> [ShelfLibrary] {
        let list = try await request(ShelfLibraries.self, path: "libraries").libraries
        for library in list {
            guard [library.id, library.name, library.mediaType].allSatisfy({
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }) else { throw APIError.invalidURL }
        }
        return list
    }

    func pages(_ libraries: [ShelfLibrary], limit: Int) async throws -> [ShelfPage?] {
        let selected = libraries.prefix(AudiobookshelfDashboardSnapshot.libraryLimit)
        return try await withThrowingTaskGroup(of: (Int, ShelfPage?).self) { group in
            for (index, library) in selected.enumerated() {
                group.addTask {
                    guard library.id != ".", library.id != "..",
                          let id = library.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~")))
                    else { return (index, nil) }
                    let page = try? await request(ShelfPage.self, path: "libraries/\(id)/items", query: [
                        URLQueryItem(name: "limit", value: String(limit)),
                        URLQueryItem(name: "page", value: "0"),
                        URLQueryItem(name: "sort", value: "addedAt"),
                        URLQueryItem(name: "desc", value: "1")
                    ])
                    try Task.checkCancellation()
                    return (index, page)
                }
            }
            var pages = [ShelfPage?](repeating: nil, count: selected.count)
            for try await (index, page) in group { pages[index] = page }
            return pages
        }
    }

    func panel<T: Sendable>(_ read: @Sendable () async throws -> T) async throws -> AudiobookshelfPanel<T> {
        do {
            return .available(try await read())
        } catch {
            try Task.checkCancellation()
            if case .httpError(statusCode: 403, body: _)? = error as? APIError { return .forbidden }
            return .failed
        }
    }
}

/// Client for the official Audiobookshelf REST API.
actor AudiobookshelfAPIClient {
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

    func getSummary() async throws -> AudiobookshelfSummary {
        try await withServer { server, username in
            let libraries = try await server.libraries()
            var total: Int?
            if libraries.count <= AudiobookshelfDashboardSnapshot.libraryLimit {
                total = AudiobookshelfSummary.totalCount(try await server.pages(libraries, limit: 1))
            }
            return AudiobookshelfSummary(username: username, libraries: libraries.count, total: total)
        }
    }

    func getDashboardSnapshot() async throws -> AudiobookshelfDashboardSnapshot {
        try await withServer { server, _ in
            async let progress = server.panel {
                try await server.request(ShelfProgress.self, path: "me").inProgress
            }
            let libraries = try await server.panel { try await server.libraries() }
            let recent: AudiobookshelfPanel<[ShelfRecent]>
            switch libraries {
            case .available(var list):
                let pages = try await server.pages(list, limit: 10)
                for index in pages.indices { list[index].count = pages[index]?.total }
                recent = ShelfRecent.merge(list, pages: pages).map { .available($0) } ?? .failed
                return try await AudiobookshelfDashboardSnapshot(
                    libraries: .available(list), recent: recent, progress: progress
                )
            case .forbidden: recent = .forbidden
            case .failed: recent = .failed
            }
            return try await AudiobookshelfDashboardSnapshot(
                libraries: libraries, recent: recent, progress: progress
            )
        }
    }

    private func withServer<T: Sendable>(
        _ read: @Sendable (AudiobookshelfServer, String) async throws -> T
    ) async throws -> T {
        guard !token.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        guard token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw APIError.unauthorized }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = AudiobookshelfServer(base: base, token: token, session: session)
            let username: String
            do {
                username = try await server.request(ShelfAuthorization.self, path: "authorize", method: "POST").user.username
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
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              let host = parts.host, !host.isEmpty else { throw APIError.invalidURL }
        var prefix = parts.percentEncodedPath
        while prefix.hasSuffix("/") { prefix.removeLast() }
        parts.percentEncodedPath = prefix + "/api/" + path
        parts.queryItems = query.isEmpty ? nil : query
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        return url
    }
}
