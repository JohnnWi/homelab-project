import Foundation

private struct GiteaRepoRecord: Decodable {
    let repo: GiteaRepo?

    init(from decoder: Decoder) throws {
        repo = try? GiteaRepo(from: decoder)
    }
}

actor GiteaAPIClient {
    private static let queryValueCharacters = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    private func queryValue(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: Self.queryValueCharacters) ?? ""
    }

    private let instanceId: UUID
    private var engine: BaseNetworkEngine
    private var storedAllowSelfSigned = true
    private var baseURL: String = ""
    private var fallbackURL: String = ""
    private var token: String = ""

    init(instanceId: UUID) {
        self.instanceId = instanceId
        self.engine = BaseNetworkEngine(serviceType: .gitea, instanceId: instanceId)
    }

    // MARK: - Configuration

    func configure(url: String, token: String, fallbackUrl: String? = nil, allowSelfSigned: Bool? = nil) {
        self.baseURL = Self.cleanURL(url)
        self.fallbackURL = Self.cleanURL(fallbackUrl ?? "")
        self.token = token
    
        if let allowSelfSigned {
            storedAllowSelfSigned = allowSelfSigned
        }
        engine = BaseNetworkEngine(serviceType: .gitea, instanceId: self.instanceId, allowSelfSigned: self.storedAllowSelfSigned)
    }

    /// Token can be "basic:base64string" or a plain API token
    private func authHeader() -> String {
        if token.hasPrefix("basic:") {
            return "Basic \(token.dropFirst(6))"
        }
        return "token \(token)"
    }

    private func authHeaders() -> [String: String] {
        ["Content-Type": "application/json", "Authorization": authHeader()]
    }

    // MARK: - Ping

    func ping() async -> Bool {
        if baseURL.isEmpty { return false }
        // /api/v1/version is public — no auth required
        if await engine.pingURL("\(baseURL)/api/v1/version") { return true }
        if !fallbackURL.isEmpty {
            return await engine.pingURL("\(fallbackURL)/api/v1/version")
        }
        return false
    }

    // MARK: - Authentication

    func authenticate(url: String, username: String, password: String, fallbackUrl: String? = nil) async throws -> (token: String, username: String) {
        let cleanURL = Self.cleanURL(url)
        do {
            return try await authenticateAgainst(url: cleanURL, username: username, password: password)
        } catch {
            let cleanFallback = Self.cleanURL(fallbackUrl ?? "")
            guard !cleanFallback.isEmpty, cleanFallback != cleanURL else { throw error }
            return try await authenticateAgainst(url: cleanFallback, username: username, password: password)
        }
    }

    private func authenticateAgainst(url: String, username: String, password: String) async throws -> (token: String, username: String) {
        let basicAuth = "Basic " + Data("\(username):\(password)".utf8).base64EncodedString()
        let session = BaseNetworkEngine.authSession(allowSelfSigned: storedAllowSelfSigned, timeout: 20)

        // Verify credentials via /user
        guard let userURL = URL(string: "\(url)/api/v1/user") else { throw APIError.invalidURL }
        var userReq = URLRequest(url: userURL)
        userReq.setValue(basicAuth, forHTTPHeaderField: "Authorization")
        userReq.timeoutInterval = 20

        let (_, userResp) = try await session.data(for: userReq)
        guard let http = userResp as? HTTPURLResponse, http.statusCode == 200 else {
            throw APIError.custom("Authentication failed. Check your credentials and URL.")
        }

        // Try to create a long-lived API token
        if let tokensURL = URL(string: "\(url)/api/v1/users/\(username)/tokens") {
            struct TokenBody: Encodable {
                let name: String
                let scopes: [String]
            }
            let body = try TokenBody(name: "homelab-\(Int(Date().timeIntervalSince1970))", scopes: ["read:repository", "read:user", "read:issue", "read:notification"]).toJSONData()
            var tokReq = URLRequest(url: tokensURL)
            tokReq.httpMethod = "POST"
            tokReq.setValue(basicAuth, forHTTPHeaderField: "Authorization")
            tokReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            tokReq.httpBody = body
            tokReq.timeoutInterval = 20

            if let (tokData, tokResp) = try? await session.data(for: tokReq),
               let tokHttp = tokResp as? HTTPURLResponse,
               tokHttp.statusCode == 201,
               let decoded = try? JSONDecoder().decode(GiteaTokenResponse.self, from: tokData) {
                return (token: decoded.sha1, username: username)
            }
        }

        // Fallback: store basic auth credentials
        let encoded = Data("\(username):\(password)".utf8).base64EncodedString()
        return (token: "basic:\(encoded)", username: username)
    }

    // MARK: - User

    func getCurrentUser() async throws -> GiteaUser {
        return try await engine.request(baseURL: baseURL, fallbackURL: fallbackURL, path: "/api/v1/user", headers: authHeaders())
    }

    private func fetchAllPages<T: Decodable>(path: (Int, Int) -> String) async throws -> [T] {
        let limit = 50
        var items: [T] = []
        for page in 1...20 {
            let batch: [T] = try await engine.request(
                baseURL: baseURL, fallbackURL: fallbackURL,
                path: path(page, limit), headers: authHeaders()
            )
            items.append(contentsOf: batch)
            if batch.count < limit { break }
        }
        return items
    }

    func getUserRepos() async throws -> [GiteaRepo] {
        let records: [GiteaRepoRecord] = try await fetchAllPages { page, limit in
            "/api/v1/user/repos?page=\(page)&limit=\(limit)&sort=updated"
        }
        let repos = records.compactMap(\.repo)
        #if DEBUG
        if repos.count != records.count {
            debugPrint("Skipped \(records.count - repos.count) malformed Gitea repositories")
        }
        #endif
        return repos
    }

    func getOrgs() async throws -> [GiteaOrg] {
        return try await engine.request(baseURL: baseURL, fallbackURL: fallbackURL, path: "/api/v1/user/orgs", headers: authHeaders())
    }

    func getNotifications() async throws -> [GiteaNotification] {
        return try await fetchAllPages { page, limit in
            "/api/v1/notifications?page=\(page)&limit=\(limit)"
        }
    }

    func getVersion() async throws -> String {
        let v: GiteaServerVersion = try await engine.request(baseURL: baseURL, fallbackURL: fallbackURL, path: "/api/v1/version", headers: authHeaders())
        return v.version
    }

    func getUserHeatmap(username: String) async throws -> [GiteaHeatmapItem] {
        return try await engine.request(baseURL: baseURL, fallbackURL: fallbackURL, path: "/api/v1/users/\(username)/heatmap", headers: authHeaders())
    }

    // MARK: - Repository

    func getRepo(owner: String, repo: String) async throws -> GiteaRepo {
        return try await engine.request(baseURL: baseURL, fallbackURL: fallbackURL, path: "/api/v1/repos/\(owner)/\(repo)", headers: authHeaders())
    }

    func getRepoContents(owner: String, repo: String, path: String = "", ref: String? = nil) async throws -> [GiteaFileContent] {
        let encodedPath = path.isEmpty ? "" : "/\(path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path)"
        let refQuery = ref.map { "?ref=\(queryValue($0))" } ?? ""
        return try await engine.request(
            baseURL: baseURL, fallbackURL: fallbackURL,
            path: "/api/v1/repos/\(owner)/\(repo)/contents\(encodedPath)\(refQuery)",
            headers: authHeaders()
        )
    }

    func getFileContent(owner: String, repo: String, path: String, ref: String? = nil) async throws -> GiteaFileContent {
        let encodedPath = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        let refQuery = ref.map { "?ref=\(queryValue($0))" } ?? ""
        return try await engine.request(
            baseURL: baseURL, fallbackURL: fallbackURL,
            path: "/api/v1/repos/\(owner)/\(repo)/contents/\(encodedPath)\(refQuery)",
            headers: authHeaders()
        )
    }

    func getRepoCommits(owner: String, repo: String, ref: String? = nil) async throws -> [GiteaCommit] {
        let refQuery = ref.map { "&sha=\(queryValue($0))" } ?? ""
        return try await fetchAllPages { page, limit in
            "/api/v1/repos/\(owner)/\(repo)/commits?page=\(page)&limit=\(limit)\(refQuery)"
        }
    }

    func getRepoIssues(owner: String, repo: String, state: String = "open") async throws -> [GiteaIssue] {
        return try await fetchAllPages { page, limit in
            "/api/v1/repos/\(owner)/\(repo)/issues?state=\(queryValue(state))&type=issues&page=\(page)&limit=\(limit)"
        }
    }

    func getRepoBranches(owner: String, repo: String) async throws -> [GiteaBranch] {
        return try await engine.request(baseURL: baseURL, fallbackURL: fallbackURL, path: "/api/v1/repos/\(owner)/\(repo)/branches", headers: authHeaders())
    }

    func getRepoReadme(owner: String, repo: String, ref: String? = nil) async throws -> GiteaFileContent {
        let refQuery = ref.map { "?ref=\(queryValue($0))" } ?? ""
        return try await engine.request(
            baseURL: baseURL, fallbackURL: fallbackURL,
            path: "/api/v1/repos/\(owner)/\(repo)/contents/README.md\(refQuery)",
            headers: authHeaders()
        )
    }

    // MARK: - Helpers

    private static func cleanURL(_ url: String) -> String {
        url.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
    }
}
