import Foundation

/// Redirects are refused so the API key never reaches another host.
private final class JellyfinRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// One Jellyfin base URL together with the credentials used to read it.
private struct JellyfinServer: Sendable {
    let base: String
    let apiKey: String
    let session: URLSession

    func get<T: Decodable & Sendable>(
        _ type: T.Type, path: String, timeout: TimeInterval? = nil
    ) async throws -> T {
        var request = URLRequest(url: try JellyfinAPIClient.endpoint(base: base, path: path))
        if let timeout { request.timeoutInterval = timeout }
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(apiKey, forHTTPHeaderField: "X-Emby-Token")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request, delegate: JellyfinRedirectPolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            throw APIError.decodingError(error)
        }
    }

    func panel<T: Decodable & Sendable>(_ type: T.Type, path: String) async throws -> JellyfinPanel<T> {
        do {
            return .available(try await get(type, path: path))
        } catch {
            try Task.checkCancellation()
            switch error as? APIError {
            case .unauthorized?, .httpError(statusCode: 403, body: _)?:
                return .forbidden
            default:
                return .failed
            }
        }
    }
}

/// Read-only client for the official Jellyfin REST API.
actor JellyfinAPIClient {
    let instanceId: UUID
    private var bases: [String] = []
    private var apiKey = ""
    private var insecure = true

    init(instanceId: UUID) { self.instanceId = instanceId }

    func configure(url: String, apiKey: String, fallbackUrl: String?, allowSelfSigned: Bool?) {
        bases = [url, fallbackUrl ?? ""].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        insecure = allowSelfSigned ?? true
    }

    /// The system information endpoint requires a valid key, so reaching it proves the credentials.
    func authenticate() async throws {
        _ = try await withServer { _, info in info }
    }

    func ping() async -> Bool {
        (try? await withServer { _, info in info }) != nil
    }

    func getDashboardSnapshot() async throws -> JellyfinDashboardSnapshot {
        try await withServer { server, info in
            async let counts = server.panel(JellyfinCounts.self, path: "Items/Counts")
            async let libraries = server.panel(JellyfinLibraries.self, path: "Library/MediaFolders")
            async let sessions = server.panel(JellyfinSessions.self, path: "Sessions")
            return try await JellyfinDashboardSnapshot(
                info: info,
                counts: counts,
                libraries: libraries,
                sessions: sessions
            )
        }
    }

    func getSummary() async throws -> JellyfinSummary {
        try await withServer { server, info in
            let counts = try await server.panel(JellyfinCounts.self, path: "Items/Counts")
            return JellyfinSummary(info: info, counts: counts.value)
        }
    }

    /// Runs `read` on the first URL whose system information endpoint answers like a Jellyfin server.
    private func withServer<T: Sendable>(
        _ read: @Sendable (JellyfinServer, JellyfinServerInfo) async throws -> T
    ) async throws -> T {
        guard !apiKey.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        // Counting the items can be slow on large libraries.
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 30)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = JellyfinServer(base: base, apiKey: apiKey, session: session)
            let info: JellyfinServerInfo
            do {
                // Short timeout: an unreachable primary must not delay the fallback URL.
                info = try await server.get(JellyfinServerInfo.self, path: "System/Info", timeout: 20)
            } catch {
                failure = error
                continue
            }
            return try await read(server, info)
        }
        throw failure
    }

    static func endpoint(base: String, path: String) throws -> URL {
        let raw = base.contains("://") ? base : "https://" + base
        guard var parts = URLComponents(string: raw),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              let host = parts.host, !host.isEmpty else { throw APIError.invalidURL }
        var prefix = parts.percentEncodedPath
        while prefix.hasSuffix("/") { prefix.removeLast() }
        parts.percentEncodedPath = prefix + "/" + path
        parts.query = nil
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        return url
    }
}
