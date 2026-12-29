import Foundation

private final class UnraidRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor UnraidAPIClient {
    private struct Envelope: Decodable {
        struct GraphError: Decodable {
            let message: String
            let path: [UnraidScalar]?
        }
        let data: UnraidSnapshot?
        let errors: [GraphError]?
    }

    private enum Query: String {
        case login = "{ info { os { hostname } } }"
        case info = "{ info { os { hostname platform distro release } cpu { brand cores } memory { layout { size } } } }"
        case array = "{ array { state capacity { kilobytes { free used total } } } }"
        case storage = """
            { array {
                state capacity { kilobytes { free used total } }
                parities { ...disk } disks { ...disk } caches { ...disk }
            } }
            fragment disk on ArrayDisk { name device size status temp numErrors type }
            """
        case docker = "{ docker { containers { names image state status } } }"
        case counts = "{ docker { containers { state } } }"
        case vms = "{ vms { domains { name state } } }"
    }

    let instanceId: UUID
    private var bases: [String] = []
    private var key = ""
    private var insecure = true

    init(instanceId: UUID) { self.instanceId = instanceId }

    func configure(url: String, apiKey: String, fallbackUrl: String?, allowSelfSigned: Bool?) {
        bases = [url, fallbackUrl ?? ""].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        insecure = allowSelfSigned ?? true
    }

    func authenticate() async throws {
        _ = try await query(.login)
    }

    func ping() async -> Bool { (try? await query(.login)) != nil }

    private func query(_ document: Query) async throws -> UnraidSnapshot {
        guard !key.isEmpty, !bases.isEmpty else { throw APIError.notConfigured }
        let session = BaseNetworkEngine.authSession(allowSelfSigned: insecure, timeout: 20)
        defer { session.finishTasksAndInvalidate() }
        var failure: Error = APIError.invalidURL
        let apiKey = key
        for base in bases {
            try Task.checkCancellation()
            do {
                let raw = base.contains("://") ? base : "https://" + base
                guard var parts = URLComponents(string: raw), parts.scheme?.lowercased() == "https",
                      let host = parts.host, !host.isEmpty else { throw APIError.invalidURL }
                parts.query = nil
                parts.fragment = nil
                guard let url = parts.url else { throw APIError.invalidURL }
                var request = URLRequest(url: url.appendingPathComponent("graphql"))
                request.httpMethod = "POST"
                request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONSerialization.data(withJSONObject: [
                    "query": document.rawValue, "variables": [String: String]()
                ])
                let (body, response) = try await session.data(for: request, delegate: UnraidRedirectPolicy())
                guard let http = response as? HTTPURLResponse else { throw APIError.invalidURL }
                if [401, 403].contains(http.statusCode) { throw APIError.unauthorized }
                guard (200..<300).contains(http.statusCode) else {
                    throw APIError.httpError(statusCode: http.statusCode, body: "")
                }
                let result = try JSONDecoder().decode(Envelope.self, from: body)
                if document == .login {
                    guard result.errors?.isEmpty != false, result.data?.info?.os?.hostname != nil else {
                        throw APIError.unauthorized
                    }
                }
                guard let data = result.data,
                      data.array != nil || data.docker != nil || data.vms != nil || data.info != nil else {
                    throw APIError.custom(Translations.current().unraidUnavailable)
                }
                return data
            } catch {
                failure = error
            }
        }
        throw failure
    }

    func getDashboardSnapshot(full: Bool = true) async throws -> UnraidSnapshot {
        async let storage = try? query(full ? .storage : .array)
        async let docker = try? query(full ? .docker : .counts)
        async let vms: UnraidSnapshot? = full ? (try? query(.vms)) : nil
        async let info: UnraidSnapshot? = full ? (try? query(.info)) : nil
        let snapshot = await UnraidSnapshot(array: storage?.array, docker: docker?.docker,
                                            vms: vms?.vms, info: info?.info)
        try Task.checkCancellation()
        guard snapshot.array != nil || snapshot.docker?.containers != nil ||
                snapshot.vms?.domains != nil || snapshot.info != nil else {
            throw APIError.custom(Translations.current().unraidUnavailable)
        }
        return snapshot
    }
}
