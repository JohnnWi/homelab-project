import Foundation

/// Redirects are refused so the API key never reaches another host.
private final class ImmichRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// One Immich base URL together with the credentials used to read it.
private struct ImmichServer: Sendable {
    let base: String
    let apiKey: String
    let session: URLSession

    func get<T: Decodable & Sendable>(
        _ type: T.Type, path: String, timeout: TimeInterval? = nil
    ) async throws -> T {
        var request = URLRequest(url: try ImmichAPIClient.endpoint(base: base, path: path))
        if let timeout { request.timeoutInterval = timeout }
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request, delegate: ImmichRedirectPolicy())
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

    /// Immich answers 401 when the key itself is invalid and 403 when it only lacks a permission,
    /// so `failOnInvalidKey` lets a revoked key surface as an error while a scoped one hides a panel.
    func panel<T: Decodable & Sendable>(
        _ type: T.Type, path: String, failOnInvalidKey: Bool = false
    ) async throws -> ImmichPanel<T> {
        do {
            return .available(try await get(type, path: path))
        } catch {
            try Task.checkCancellation()
            switch error as? APIError {
            case .unauthorized?:
                if failOnInvalidKey { throw error }
                return .forbidden
            case .httpError(statusCode: 403, body: _)?:
                return .forbidden
            default:
                return .failed
            }
        }
    }
}

/// Read-only client for the official Immich REST API.
actor ImmichAPIClient {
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

    func authenticate() async throws {
        // The version endpoint is public: only users/me proves that the server accepts the key.
        try await withServer(timeout: 20) { server, _ in
            do {
                _ = try await server.get(ImmichUser.self, path: "users/me")
            } catch APIError.httpError(statusCode: 403, body: _) {
                // 403 means a valid key without the user.read permission.
            }
        }
    }

    func ping() async -> Bool {
        (try? await withServer(timeout: 20) { _, version in version }) != nil
    }

    func getDashboardSnapshot() async throws -> ImmichDashboardSnapshot {
        // Server statistics can be slow on large libraries.
        try await withServer(timeout: 30) { server, version in
            async let about = server.panel(ImmichAbout.self, path: "server/about")
            async let user = server.panel(ImmichUser.self, path: "users/me", failOnInvalidKey: true)
            async let assets = server.panel(ImmichAssetStats.self, path: "assets/statistics")
            async let stats = server.panel(ImmichServerStats.self, path: "server/statistics")
            async let albums = server.panel(ImmichAlbums.self, path: "albums")
            return try await ImmichDashboardSnapshot(
                version: version,
                about: about,
                user: user,
                assets: assets,
                server: stats,
                albums: albums
            )
        }
    }

    func getSummary() async throws -> ImmichSummary {
        try await withServer(timeout: 30) { server, version in
            async let assets = server.panel(
                ImmichAssetStats.self, path: "assets/statistics", failOnInvalidKey: true
            )
            async let stats = server.panel(ImmichServerStats.self, path: "server/statistics")
            return try await ImmichSummary(
                version: version,
                assets: assets.value,
                serverUsage: stats.value?.usage
            )
        }
    }

    /// Runs `read` on the first URL whose version endpoint answers like an Immich server.
    private func withServer<T: Sendable>(
        timeout: TimeInterval,
        _ read: @Sendable (ImmichServer, String) async throws -> T
    ) async throws -> T {
        guard !apiKey.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: timeout)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = ImmichServer(base: base, apiKey: apiKey, session: session)
            let version: String
            do {
                // Short timeout: an unreachable primary must not delay the fallback URL.
                version = try await server.get(ImmichVersion.self, path: "server/version", timeout: 20).displayName
            } catch {
                failure = error
                continue
            }
            return try await read(server, version)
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
        parts.percentEncodedPath = prefix + "/api/" + path
        parts.query = nil
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        return url
    }
}
