import Foundation

/// Redirects are refused so the token never reaches another host.
private final class ChangeDetectionRedirectPolicy: NSObject, URLSessionDataDelegate {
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

/// One ChangeDetection base URL together with the credentials used to access it.
private struct ChangeDetectionServer: Sendable {
    let base: String
    let token: String
    let session: URLSession
    let instanceId: UUID

    func send(_ path: String, query: [URLQueryItem] = [], method: String = "GET",
              payload: Data? = nil) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: try ChangeDetectionAPIClient.endpoint(base: base, path: path, query: query))
        request.httpMethod = method
        request.httpBody = payload
        if payload != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        request.setValue(token, forHTTPHeaderField: "x-api-key")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request, delegate: ChangeDetectionRedirectPolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if http.statusCode == 401 || http.statusCode == 403 {
            await MainActor.run {
                NotificationCenter.default.post(name: .serviceUnauthorized, object: nil,
                    userInfo: ["serviceType": ServiceType.changedetection, "instanceId": instanceId])
            }
            throw APIError.unauthorized
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        return (body, http)
    }

    func systemInfo() async throws -> ChangeDetectionSystemInfo {
        let (body, response) = try await send("systeminfo")
        guard response.statusCode == 200 else {
            throw APIError.httpError(statusCode: response.statusCode, body: "")
        }
        do { return try JSONDecoder().decode(ChangeDetectionSystemInfo.self, from: body) }
        catch { throw APIError.decodingError(error) }
    }

    func snapshot() async throws -> ChangeDetectionDashboardSnapshot {
        let info = try await systemInfo()
        let (body, _) = try await send("watch")
        do {
            let list = try JSONDecoder().decode(ChangeDetectionWatchList.self, from: body)
            return .init(base: base, info: info, watches: list.watches)
        } catch { throw APIError.decodingError(error) }
    }
}

/// Client for the official ChangeDetection REST API.
actor ChangeDetectionAPIClient {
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
        _ = try await withServer { try await $0.systemInfo() }
    }

    func ping() async -> Bool { (try? await authenticate()) != nil }

    func getSummary() async throws -> ChangeDetectionDashboardSnapshot {
        try await withServer { try await $0.snapshot() }
    }

    enum Action: Sendable {
        case recheck
        case pause(Bool)
    }

    // Even the recheck GET mutates state. Never run either action through read fallback.
    func perform(_ action: Action, watch: ChangeDetectionWatch, base: String) async throws {
        let server = try pinnedServer(base)
        defer { server.session.finishTasksAndInvalidate() }
        let path = "watch/\(watch.id)"
        try Task.checkCancellation()
        switch action {
        case .recheck:
            _ = try await server.send(path, query: [URLQueryItem(name: "recheck", value: "1")])
        case .pause(let paused):
            _ = try await server.send(path, method: "PUT", payload: JSONEncoder().encode(["paused": paused]))
        }
    }

    func reload(base: String) async throws -> ChangeDetectionDashboardSnapshot {
        let server = try pinnedServer(base)
        defer { server.session.finishTasksAndInvalidate() }
        return try await server.snapshot()
    }

    private func pinnedServer(_ base: String) throws -> ChangeDetectionServer {
        guard bases.contains(base), !token.isEmpty else { throw APIError.notConfigured }
        guard token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw APIError.unauthorized }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        return ChangeDetectionServer(base: base, token: token, session: session, instanceId: instanceId)
    }

    private func withServer<T: Sendable>(
        _ read: @Sendable (ChangeDetectionServer) async throws -> T
    ) async throws -> T {
        guard !token.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        guard token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw APIError.unauthorized }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = ChangeDetectionServer(base: base, token: token, session: session, instanceId: instanceId)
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
