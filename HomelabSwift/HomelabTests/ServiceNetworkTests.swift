import ObjectiveC
import XCTest
@testable import Homelab

// The clients create their own sessions. Install the protocol on new default
// configurations only while this suite runs, scoped to reserved fixture hosts.
private extension URLSessionConfiguration {
    @objc dynamic class func homelabFixtureConfiguration() -> URLSessionConfiguration {
        // After the exchange this calls the original default configuration factory.
        let configuration = homelabFixtureConfiguration()
        configuration.protocolClasses = [FixtureProtocol.self] + (configuration.protocolClasses ?? [])
        return configuration
    }
}

private final class FixtureProtocol: URLProtocol, @unchecked Sendable {
    override static func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix(".fixture.invalid") == true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let codes = ["busy.fixture.invalid": 503, "auth.fixture.invalid": 401]
        let status = codes[url.host ?? ""] ?? 200
        let body = payload(url)
        let mime = url.path == "/login" ? "text/html" : "application/json"
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                             headerFields: ["Content-Type": mime]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private func payload(_ url: URL) -> String {
        switch url.path {
        case "/prefix/control/status":
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Basic dTpw")
            return #"{"running":true,"protection_enabled":true,"dns_port":5353}"#
        case "/read/GetVersion":
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Api-Key"), "key")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Api-Secret"), "secret")
            return #"{"version":"1.17.0"}"#
        case "/counts":
            return #"{"1700000000":4,"1700086400":7,"bad":11}"#
        case "/api/dashboard/stats/get":
            XCTAssertTrue(url.query?.contains("token=fixture") == true)
            return #"{"status":"ok","response":{"stats":{"totalQueries":103,"totalBlocked":12}}}"#
        case "/" where url.host == "plex.fixture.invalid":
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Plex-Token"), "local")
            return #"{"MediaContainer":{"friendlyName":"Media","machineIdentifier":"abc"}}"#
        case "/login":
            return "<html>Sign in</html>"
        case "/invalid":
            return #"{"count":"bad"}"#
        case "/value":
            return #"{"count":17}"#
        default:
            return genericPayload(url.path)
        }
    }

    private func genericPayload(_ path: String) -> String {
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Api-Key"), "fixture")
        switch path {
        case "/api/v1/status":
            return #"{"version":"2.0.0"}"#
        case "/api/v1/request":
            return #"{"results":[{"id":12,"status":1,"media":{"mediaType":"movie","tmdbId":7}}]}"#
        case "/api/v1/system/status":
            return #"{"version":"1.3.0"}"#
        case "/api/v1/applications":
            return #"[{"id":1,"name":"Sonarr"}]"#
        case "/api/system/status":
            return #"{"data":{"bazarr_version":"1.5.0"}}"#
        default:
            return infrastructurePayload(path)
        }
    }

    private func infrastructurePayload(_ path: String) -> String {
        switch path {
        case "/v1/vpn/status":
            return #"{"status":"running"}"#
        case "/v1/publicip/ip":
            return #"{"public_ip":"192.0.2.1","country":"Italy"}"#
        case "/v1/portforward":
            return #"{"port":51337}"#
        case "/v1":
            XCTAssertEqual(request.httpMethod, "POST")
            return #"{"status":"ok","sessions":["one","two"]}"#
        case "/health", "/":
            return #"{"status":"ok","version":"3.3.0"}"#
        case "/api/v1/health", "/api/v1/indexer", "/api/system/health", "/api/system/tasks":
            return "[]"
        case "/api/v1/history":
            return #"{"records":[]}"#
        case "/api/badges":
            return "{}"
        default:
            XCTFail("Unexpected route \(path)")
            return "{}"
        }
    }
}

final class ServiceNetworkTests: XCTestCase {
    private let base = "https://server.fixture.invalid"
    private let engine = BaseNetworkEngine(serviceType: .radarr, instanceId: UUID(), allowSelfSigned: false)

    private static func exchangeConfigurationFactory() {
        let type = URLSessionConfiguration.self
        guard let original = class_getClassMethod(type, NSSelectorFromString("defaultSessionConfiguration")),
              let fixture = class_getClassMethod(type, #selector(URLSessionConfiguration.homelabFixtureConfiguration))
        else {
            XCTFail("Missing URLSession configuration factory")
            return
        }
        method_exchangeImplementations(original, fixture)
    }

    override static func setUp() {
        super.setUp()
        exchangeConfigurationFactory()
    }

    override static func tearDown() {
        exchangeConfigurationFactory()
        super.tearDown()
    }

    func testAdGuardPrefixAndCredentials() async throws {
        let client = AdGuardHomeAPIClient(instanceId: UUID())
        await client.configure(url: base + "/prefix/", username: "u", password: "p", allowSelfSigned: false)
        let status = try await client.getStatus()
        XCTAssertTrue(status.protection_enabled)
        XCTAssertEqual(status.dns_port, 5353)
    }

    func testKomodoReadHeaders() async throws {
        let client = KomodoAPIClient(instanceId: UUID())
        await client.configure(url: base, apiKey: "key", apiSecret: "secret", allowSelfSigned: false)
        let version = try await client.getVersion()
        XCTAssertEqual(version, "1.17.0")
    }

    func testMaltrailCountsNewestFirst() async throws {
        let client = MaltrailAPIClient(instanceId: UUID())
        await client.configure(url: base, allowSelfSigned: false)
        let counts = try await client.getCounts()
        XCTAssertEqual(counts.map(\.count), [7, 4])
    }

    func testPlexTokenAndIdentity() async throws {
        let client = PlexAPIClient(instanceId: UUID())
        await client.configure(url: "https://plex.fixture.invalid", token: "local", allowSelfSigned: false)
        let info = try await client.getServerInfo()
        XCTAssertEqual(info.name, "Media")
        XCTAssertEqual(info.machineIdentifier, "abc")
    }

    func testTechnitiumTokenAndStatistics() async throws {
        let client = TechnitiumAPIClient(instanceId: UUID())
        await client.configure(url: base, token: "fixture", allowSelfSigned: false)
        let stats = try await client.getOverview()
        XCTAssertEqual(stats.totalQueries, 103)
        XCTAssertEqual(stats.totalBlocked, 12)
    }

    private func snapshot(_ type: ServiceType) async -> GenericServiceSnapshot? {
        let client = GenericAPIClient(serviceType: type, instanceId: UUID())
        await client.configure(url: base, apiKey: "fixture", allowSelfSigned: false)
        return await client.serviceSnapshot()
    }

    func testGenericServiceSnapshots() async {
        guard case let .jellyseerr(media)? = await snapshot(.jellyseerr) else { return XCTFail("Jellyseerr") }
        XCTAssertEqual(media.pendingRequests, 1)
        guard case let .prowlarr(indexers)? = await snapshot(.prowlarr) else { return XCTFail("Prowlarr") }
        XCTAssertEqual(indexers.applications, ["Sonarr"])
        guard case let .bazarr(subtitles)? = await snapshot(.bazarr) else { return XCTFail("Bazarr") }
        XCTAssertEqual(subtitles.version, "1.5.0")
        guard case let .gluetun(vpn)? = await snapshot(.gluetun) else { return XCTFail("Gluetun") }
        XCTAssertEqual(vpn.publicIP, "192.0.2.1")
        XCTAssertEqual(vpn.connectionStatus, "running")
        guard case let .flaresolverr(proxy)? = await snapshot(.flaresolverr) else { return XCTFail("FlareSolverr") }
        XCTAssertEqual(proxy.sessions, ["one", "two"])
    }

    func testGETRetriesButPOSTPreservesFailure() async throws {
        let primary = "https://busy.fixture.invalid"
        let result: [String: Int] = try await engine.request(baseURL: primary, fallbackURL: base, path: "/value")
        XCTAssertEqual(result["count"], 17)
        do {
            try await engine.requestVoid(baseURL: primary, fallbackURL: base, path: "/value", method: "POST")
            XCTFail("A failed mutation must not be replayed")
        } catch let APIError.httpError(status, _) {
            XCTAssertEqual(status, 503)
        }
    }

    func testUnauthorized() async throws {
        do {
            _ = try await engine.requestData(baseURL: "https://auth.fixture.invalid", fallbackURL: "", path: "/value")
            XCTFail("Expected unauthorized")
        } catch APIError.unauthorized {
            return
        }
    }

    func testMalformedFieldRetainsDecodingError() async throws {
        do {
            let _: [String: Int] = try await engine.request(baseURL: base, fallbackURL: "", path: "/invalid")
            XCTFail("Expected decoding failure")
        } catch let APIError.decodingError(error) {
            XCTAssertTrue(error is DecodingError)
        }
    }

    func testProxyLoginPageRejectedBeforeDecoding() async throws {
        do {
            let _: [String: Int] = try await engine.request(baseURL: base, fallbackURL: "", path: "/login")
            XCTFail("Expected proxy error")
        } catch let APIError.custom(message) {
            XCTAssertTrue(message.contains("HTML"))
        }
    }
}
