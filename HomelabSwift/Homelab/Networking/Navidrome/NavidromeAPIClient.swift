import CryptoKit
import Foundation

/// Redirects are refused so the token never reaches another host.
private final class NavidromeRedirectPolicy: NSObject, URLSessionDataDelegate {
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

/// One Navidrome base URL together with the credentials used to access it.
private struct NavidromeServer: Sendable {
    let base: String
    let username: String
    let password: String
    let session: URLSession

    func request(_ method: String, _ extra: [String: String] = [:]) async throws -> NavidromeResponse {
        let salt = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let token = Insecure.MD5.hash(data: Data((password + salt).utf8))
            .map { String(format: "%02x", $0) }.joined()
        let auth = ["u": username, "t": token, "s": salt, "v": "1.16.1", "c": "HomelabDashboard", "f": "json"]
        let query = (auth.map { URLQueryItem(name: $0.key, value: $0.value) }
                     + extra.map { URLQueryItem(name: $0.key, value: $0.value) })
        let url = try NavidromeAPIClient.endpoint(base: base, path: method, query: query)
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        do {
            let (body, response) = try await session.data(for: request, delegate: NavidromeRedirectPolicy())
            guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
            if http.statusCode == 401 { throw APIError.unauthorized }
            guard (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
            return try NavidromeResponse(body)
        } catch APIError.unauthorized {
            throw APIError.unauthorized
        } catch {
            try Task.checkCancellation()
            // Transport errors may contain the authenticated URL.
            throw APIError.networkError(URLError(.badServerResponse))
        }
    }

    func panel<T: Sendable>(_ read: @Sendable () async throws -> T) async throws -> NavidromePanel<T> {
        do {
            return .available(try await read())
        } catch APIError.unauthorized {
            throw APIError.unauthorized
        } catch {
            try Task.checkCancellation()
            return .failed
        }
    }
}

/// Read-only Subsonic 1.16.1 client.
actor NavidromeAPIClient {
    let instanceId: UUID
    private var bases: [String] = []
    private var username = ""
    private var password = ""
    private var insecure = true

    init(instanceId: UUID) { self.instanceId = instanceId }

    func configure(url: String, username: String, password: String, fallbackUrl: String?, allowSelfSigned: Bool?) {
        bases = [url, fallbackUrl ?? ""].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        self.username = username
        self.password = password
        insecure = allowSelfSigned ?? true
    }

    func authenticate() async throws {
        _ = try await withServer { _, profile in profile }
    }

    func ping() async -> Bool {
        (try? await authenticate()) != nil
    }

    func getSummary() async throws -> (username: String, artists: Int, albums: Int) {
        try await withServer { server, _ in
            let library = try await server.request("getArtists").library()
            return (server.username, library.artists, library.albums)
        }
    }

    func getDashboardSnapshot() async throws -> NavidromeDashboardSnapshot {
        try await withServer { server, info in
            async let library = server.panel { try await server.request("getArtists").library() }
            async let songs = server.panel {
                try await server.request("search3", [
                    "query": "", "artistCount": "0", "albumCount": "0", "songCount": "0"
                ]).songs()
            }
            async let recent = server.panel {
                try await server.request("getAlbumList2", ["type": "newest", "size": "10"]).recent()
            }
            async let playing = server.panel { try await server.request("getNowPlaying").playing() }
            return try await NavidromeDashboardSnapshot(
                server: info, library: library, songs: songs, recent: recent, playing: playing
            )
        }
    }

    private func withServer<T: Sendable>(
        _ read: @Sendable (NavidromeServer, NavidromeServerInfo) async throws -> T
    ) async throws -> T {
        guard !username.isEmpty, !password.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        for base in bases {
            try Task.checkCancellation()
            let server = NavidromeServer(base: base, username: username, password: password, session: session)
            let info: NavidromeServerInfo
            do {
                info = try await server.request("ping").server()
            } catch APIError.unauthorized {
                throw APIError.unauthorized
            } catch {
                try Task.checkCancellation()
                continue
            }
            return try await read(server, info)
        }
        throw APIError.networkError(URLError(.cannotConnectToHost))
    }

    static func endpoint(base: String, path: String, query: [URLQueryItem] = []) throws -> URL {
        let raw = base.contains("://") ? base : "https://" + base
        guard var parts = URLComponents(string: raw),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              let host = parts.host, !host.isEmpty else { throw APIError.invalidURL }
        var prefix = parts.percentEncodedPath
        while prefix.hasSuffix("/") { prefix.removeLast() }
        parts.percentEncodedPath = prefix + "/rest/" + path + ".view"
        parts.queryItems = query.isEmpty ? nil : query
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        parts.fragment = nil
        guard let url = parts.url else { throw APIError.invalidURL }
        return url
    }
}
