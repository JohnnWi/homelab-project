import Foundation

/// Redirects are refused so the token never reaches another host.
private final class VikunjaRedirectPolicy: NSObject, URLSessionDataDelegate {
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

/// One Vikunja base URL together with the credentials used to access it.
private struct VikunjaServer: Sendable {
    let base: String
    let token: String
    let session: URLSession
    let instanceId: UUID

    func send(_ path: String, query: [URLQueryItem] = [], method: String = "GET",
              payload: Data? = nil) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: try VikunjaAPIClient.endpoint(base: base, path: path, query: query))
        request.httpMethod = method
        request.httpBody = payload
        if payload != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request, delegate: VikunjaRedirectPolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if http.statusCode == 401 {
            await MainActor.run {
                NotificationCenter.default.post(name: .serviceUnauthorized, object: nil,
                    userInfo: ["serviceType": ServiceType.vikunja, "instanceId": instanceId])
            }
            throw APIError.unauthorized
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        return (body, http)
    }

    func pages<T: Decodable>(_ type: T.Type, path: String, query: [URLQueryItem] = []) async throws -> [T] {
        var items: [T] = []
        for page in 1...20 {
            let (body, response) = try await send(path, query: query + [
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "per_page", value: "50")
            ])
            do { items += try JSONDecoder().decode([T].self, from: body) }
            catch { throw APIError.decodingError(error) }
            let total = Int(response.value(forHTTPHeaderField: "x-pagination-total-pages") ?? "") ?? 1
            if page >= total { break }
        }
        return items
    }

    func snapshot() async throws -> VikunjaDashboardSnapshot {
        struct Info: Decodable { let version: String }
        var projects: [VikunjaProject] = []
        var version = "—"
        do {
            let (body, _) = try await send("info")
            version = try JSONDecoder().decode(Info.self, from: body).version
        } catch APIError.unauthorized { throw APIError.unauthorized }
        catch { try Task.checkCancellation() }
        var tasks: [Int: [VikunjaTask]] = [:]
        do {
            projects = try await pages(VikunjaProject.self, path: "projects")
            for project in projects {
                let rows = try await pages(VikunjaTask.self, path: "projects/\(project.id)/tasks", query: [
                    URLQueryItem(name: "filter", value: "done = false"),
                    URLQueryItem(name: "sort_by", value: "due_date"),
                    URLQueryItem(name: "order_by", value: "asc")
                ])
                tasks[project.id] = rows.filter { !$0.done }
            }
        } catch APIError.httpError(statusCode: 403, body: _) {
            return .init(base: base, version: version, projects: projects, tasks: [:], forbidden: true)
        }
        return .init(base: base, version: version, projects: projects, tasks: tasks, forbidden: false)
    }
}

/// Client for the official Vikunja REST API.
actor VikunjaAPIClient {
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
        try await withServer { server in
            do {
                let (_, response) = try await server.send("projects")
                guard response.statusCode == 200 else {
                    throw APIError.httpError(statusCode: response.statusCode, body: "")
                }
            }
            catch APIError.httpError(statusCode: 403, body: _) { return }
        }
    }

    func ping() async -> Bool { (try? await authenticate()) != nil }

    func getSummary() async throws -> VikunjaDashboardSnapshot {
        try await withServer { try await $0.snapshot() }
    }

    func addTask(base: String, projectId: Int, title: String) async throws {
        try await write(base, path: "projects/\(projectId)/tasks", method: "PUT",
                        payload: JSONEncoder().encode(["title": title]))
    }

    func setDone(base: String, task: VikunjaTask, done: Bool) async throws {
        try await write(base, path: "tasks/\(task.id)", method: "POST",
                        payload: JSONEncoder().encode(task.settingDone(done)))
    }

    // Only the server that supplied the snapshot may receive this mutation.
    private func write(_ base: String, path: String, method: String, payload: Data) async throws {
        guard bases.contains(base), !token.isEmpty else { throw APIError.notConfigured }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        let server = VikunjaServer(base: base, token: token, session: session, instanceId: instanceId)
        _ = try await server.send(path, method: method, payload: payload)
    }

    private func withServer<T: Sendable>(
        _ read: @Sendable (VikunjaServer) async throws -> T
    ) async throws -> T {
        guard !token.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        guard token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw APIError.unauthorized }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = VikunjaServer(base: base, token: token, session: session, instanceId: instanceId)
            do { return try await read(server) }
            catch APIError.unauthorized { throw APIError.unauthorized }
            catch { failure = error }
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
        parts.percentEncodedPath = prefix + "/api/v1/" + path
        parts.queryItems = query.isEmpty ? nil : query
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        return url
    }
}
