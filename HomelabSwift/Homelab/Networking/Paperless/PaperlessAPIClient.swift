import Foundation

/// Redirects are refused so the token never reaches another host.
private final class PaperlessRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// One Paperless-ngx base URL together with the credentials used to access it.
private struct PaperlessServer: Sendable {
    private static let recentDocuments = 10
    private static let namesPageSize = 250
    private static let maxNamePages = 4

    let base: String
    let token: String
    let session: URLSession

    func get<T: Decodable & Sendable>(
        _ type: T.Type, path: String, query: [URLQueryItem] = [], timeout: TimeInterval? = nil
    ) async throws -> T {
        var request = URLRequest(url: try PaperlessAPIClient.endpoint(base: base, path: path, query: query))
        if let timeout { request.timeoutInterval = timeout }
        let body = try await send(request, accepted: 200..<300)
        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            throw APIError.decodingError(error)
        }
    }

    func post(path: String, jsonBody: Data) async throws {
        var request = URLRequest(url: try PaperlessAPIClient.endpoint(base: base, path: path))
        request.httpMethod = "POST"
        request.httpBody = jsonBody
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        _ = try await send(request, accepted: 200..<201)
    }

    private func send(_ original: URLRequest, accepted: Range<Int>) async throws -> Data {
        var request = original
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Token " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request, delegate: PaperlessRedirectPolicy())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard accepted.contains(http.statusCode) else {
            throw APIError.httpError(statusCode: http.statusCode, body: "")
        }
        return body
    }

    func documents() async throws -> [PaperlessDocument] {
        try await get(PaperlessDocuments.self, path: "documents/", query: [
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "page_size", value: String(Self.recentDocuments)),
            URLQueryItem(name: "ordering", value: "-created"),
            // Without an explicit selection the server also returns the full text of every document.
            URLQueryItem(name: "fields", value: "id,title,correspondent,document_type,created,tags")
        ]).documents
    }

    /// Reads at most `maxNamePages` pages; the count always covers the whole list. Page numbers are used
    /// because the "next" links can carry an internal host when the server is behind a proxy.
    func names(_ path: String) async throws -> PaperlessNames {
        var names: [Int: String] = [:]
        var page = 1
        while true {
            let result = try await get(PaperlessNamesPage.self, path: path, query: [
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "page_size", value: String(Self.namesPageSize))
            ])
            names.merge(result.names) { _, last in last }
            if !result.hasNext || page == Self.maxNamePages {
                return PaperlessNames(count: result.count, names: names)
            }
            page += 1
        }
    }

    func panel<T: Sendable>(_ read: @Sendable () async throws -> T) async throws -> PaperlessPanel<T> {
        do {
            return .available(try await read())
        } catch {
            try Task.checkCancellation()
            if case .httpError(statusCode: 403, body: _)? = error as? APIError { return .forbidden }
            return .failed
        }
    }
}

/// Client for the official Paperless-ngx REST API.
actor PaperlessAPIClient {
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

    /// The statistics endpoint requires a valid token, so reaching it proves the credentials.
    func authenticate() async throws {
        _ = try await getStatistics()
    }

    func ping() async -> Bool {
        (try? await getStatistics()) != nil
    }

    func getStatistics() async throws -> PaperlessStatistics {
        try await withServer { _, statistics in statistics }
    }

    enum BulkMethod: String, Encodable, Sendable {
        case setCorrespondent = "set_correspondent"
        case setDocumentType = "set_document_type"
        case reprocess
    }

    private struct BulkRequest: Encodable {
        let documents: [Int]
        let method: BulkMethod
        let parameters: [String: Int]?
    }

    func bulkEdit(documentId: Int, method: BulkMethod, parameters: [String: Int]? = nil) async throws {
        let request = BulkRequest(documents: [documentId], method: method, parameters: parameters)
        let body = try JSONEncoder().encode(request)
        try await withServer { server, _ in
            try await server.post(path: "documents/bulk_edit/", jsonBody: body)
        }
    }

    func getDashboardSnapshot() async throws -> PaperlessDashboardSnapshot {
        try await withServer { server, statistics in
            async let documents = server.panel { try await server.documents() }
            async let tags = server.panel { try await server.names("tags/") }
            async let correspondents = server.panel { try await server.names("correspondents/") }
            async let documentTypes = server.panel { try await server.names("document_types/") }
            return try await PaperlessDashboardSnapshot(
                statistics: statistics,
                documents: documents,
                tags: tags,
                correspondents: correspondents,
                documentTypes: documentTypes
            )
        }
    }

    /// Runs `read` on the first URL whose statistics endpoint answers like a Paperless-ngx server.
    private func withServer<T: Sendable>(
        _ read: @Sendable (PaperlessServer, PaperlessStatistics) async throws -> T
    ) async throws -> T {
        guard !token.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        for base in bases {
            try Task.checkCancellation()
            let server = PaperlessServer(base: base, token: token, session: session)
            let statistics: PaperlessStatistics
            do {
                statistics = try await server.get(PaperlessStatistics.self, path: "statistics/", timeout: 20)
            } catch {
                failure = error
                continue
            }
            return try await read(server, statistics)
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
