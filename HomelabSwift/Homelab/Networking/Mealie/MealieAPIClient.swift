import Foundation

/// Redirects are refused so the token never reaches another host.
private final class MealieResponsePolicy: NSObject, URLSessionDataDelegate {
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

/// One Mealie base URL together with the credentials used to access it.
private struct MealieServer: Sendable {
    let base: String
    let token: String
    let session: URLSession

    func request<T: Decodable & Sendable>(
        _ type: T.Type, path: String, query: [URLQueryItem] = []
    ) async throws -> T {
        var request = URLRequest(url: try MealieAPIClient.endpoint(base: base, path: path, query: query))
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
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request, delegate: MealieResponsePolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard http.statusCode == 200 else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        return body
    }

    func panel<T: Sendable>(_ read: @Sendable () async throws -> T) async throws -> MealiePanel<T> {
        do {
            return .available(try await read())
        } catch {
            try Task.checkCancellation()
            if case .httpError(statusCode: 403, body: _)? = error as? APIError { return .forbidden }
            return .failed
        }
    }
}

/// Client for the official Mealie REST API.
actor MealieAPIClient {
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
        try await withServer { _ in () }
    }

    func ping() async -> Bool {
        (try? await authenticate()) != nil
    }

    func getSummary() async throws -> MealieSummary {
        try await withServer { server in
            async let about = try? server.request(MealieAbout.self, path: "app/about")
            let statistics = try await server.request(MealieStatistics.self, path: "households/statistics")
            return await MealieSummary(about: about, statistics: statistics)
        }
    }

    static let recipeQuery = [
        URLQueryItem(name: "page", value: "1"),
        URLQueryItem(name: "perPage", value: "10"),
        URLQueryItem(name: "orderBy", value: "created_at"),
        URLQueryItem(name: "orderDirection", value: "desc")
    ]

    func getDashboardSnapshot() async throws -> MealieDashboardSnapshot {
        try await withServer { server in
            async let statistics = server.panel {
                try await server.request(MealieStatistics.self, path: "households/statistics")
            }
            async let recent = server.panel {
                try await server.request(MealiePage.self, path: "recipes", query: Self.recipeQuery).recent
            }
            async let today = server.panel {
                let meals = try await server.request([MealieMeal].self, path: "households/mealplans/today")
                return meals.compactMap(\.label)
            }
            return try await MealieDashboardSnapshot(statistics: statistics, recent: recent, today: today)
        }
    }

    private func withServer<T: Sendable>(
        _ read: @Sendable (MealieServer) async throws -> T
    ) async throws -> T {
        guard !token.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        guard token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw APIError.unauthorized }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = MealieServer(base: base, token: token, session: session)
            do {
                let user = try await server.request(MealieUser.self, path: "users/self")
                guard user.identity != nil else {
                    throw APIError.unauthorized
                }
            } catch APIError.httpError(statusCode: 403, body: _) {
                failure = APIError.unauthorized
                continue
            } catch {
                failure = error
                continue
            }
            return try await read(server)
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
        parts.percentEncodedPath = prefix + "/api/" + path
        parts.queryItems = query.isEmpty ? nil : query
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        return url
    }
}
