import XCTest
@testable import Homelab

final class ServicePayloadTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testHealthchecksChannel() throws {
        let channel = try decode(HealthchecksChannel.self, """
        {"id":"2199a93a-237e-4e31-b6c9-598d034b10d4","name":"Ops","kind":"email"}
        """)
        XCTAssertEqual(channel.kind, "email")
        XCTAssertEqual(channel.name, "Ops")
    }

    func testLinuxUpdateCountersStayDistinct() throws {
        let stats = try decode(LinuxUpdateDashboardStats.self, """
        {"total":10,"upToDate":6,"needsUpdates":3,"unreachable":1,
         "checkIssues":0,"totalUpdates":19,"needsReboot":2}
        """)
        XCTAssertEqual(stats.needsUpdates, 3)
        XCTAssertEqual(stats.totalUpdates, 19)
        XCTAssertEqual(stats.needsReboot, 2)
    }

    func testDockmonHostAliases() throws {
        let host = try decode(DockmonHost.self, #"{"host_id":42,"hostname":"edge","state":"online"}"#)
        XCTAssertEqual(host.id, "42")
        XCTAssertEqual(host.name, "edge")
        XCTAssertEqual(host.status, "online")
    }

    func testDockhandContainerEnvelope() throws {
        let data = Data(#"{"containers":[{"id":"abc","name":"dns","ports":[]}],"total":1}"#.utf8)
        let rows = DockhandJSON.array(from: data, keys: ["containers"])
        XCTAssertEqual(rows.compactMap { $0["name"] as? String }, ["dns"])
    }

    func testCraftyServerKeys() throws {
        let server = try decode(CraftyServer.self, """
        {"server_id":"3f5e1c54-21e9-4cca-9e83-a575bf5826a4","server_name":"Survival","server_port":25565}
        """)
        XCTAssertEqual(server.serverName, "Survival")
        XCTAssertEqual(server.serverPort, 25565)
    }

    func testUniFiSiteDescription() throws {
        let site = try decode(UniFiSiteMeta.self, #"{"name":"default","desc":"Home","timezone":"Europe/Rome"}"#)
        XCTAssertEqual(site.descriptionText, "Home")
        XCTAssertEqual(site.timezone, "Europe/Rome")
    }

    func testProxyManagerHostTotalsIncludeDeadHosts() throws {
        let hosts = try decode(NpmHostReport.self, #"{"proxy":9,"redirection":2,"stream":1,"dead":3}"#)
        XCTAssertEqual(hosts.total, 15)
        XCTAssertEqual(hosts.dead, 3)
    }

    func testPangolinOrganizationIdentity() throws {
        let org = try decode(PangolinOrg.self, #"{"orgId":"ops","name":"Operations","subnet":"100.89.0.0/24"}"#)
        XCTAssertEqual(org.id, "ops")
        XCTAssertEqual(org.subnet, "100.89.0.0/24")
    }

    func testPatchmonGroupIdentity() throws {
        let group = try decode(PatchmonHostGroup.self, #"{"id":"group-42","name":"Production"}"#)
        XCTAssertEqual(group.id, "group-42")
        XCTAssertEqual(group.name, "Production")
    }

    func testJellystatLibraryCapitalization() throws {
        let views = try decode(JellystatLibraryTypeViews.self, #"{"Audio":1,"Movie":5,"Series":7,"Other":2}"#)
        XCTAssertEqual(views.series, 7)
        XCTAssertEqual(views.totalViews, 15)
    }

    func testRadarrRemotePosterWins() throws {
        let image = try decode(RadarrImage.self, """
        {"coverType":"poster","url":"/MediaCover/1/poster.jpg","remoteUrl":"https://cdn.invalid/poster.jpg"}
        """)
        XCTAssertEqual(image.resolvedURL, "https://cdn.invalid/poster.jpg")
    }

    func testLidarrBlankRemoteFallsBackToLocal() throws {
        let image = try decode(LidarrImage.self, #"{"coverType":"fanart","url":"/cover.jpg","remoteUrl":" "}"#)
        XCTAssertEqual(image.resolvedURL, "/cover.jpg")
    }

    func testTorrentCountersExceed32Bits() throws {
        let info = try decode(QbittorrentTransferInfo.self, """
        {"connection_status":"connected","dl_info_speed":512,"up_info_speed":64,
         "dl_info_data":8589934592,"up_info_data":1024,"use_alt_speed_limits":false}
        """)
        XCTAssertEqual(info.dl_info_data, 8_589_934_592)
        XCTAssertEqual(info.use_alt_speed_limits, false)
        XCTAssertNil(info.free_space_on_disk)
    }

    func testUnraidParityWhilePaused() throws {
        let check = try decode(UnraidSnapshot.Storage.ParityCheck.self, #"{"status":"PAUSED","progress":47}"#)
        XCTAssertTrue(check.isPaused)
        XCTAssertFalse(check.isRunning)
        XCTAssertEqual(try decode(UnraidScalar.self, "8589934592").text, "8589934592")
    }

    func testPterodactylUnlimitedCPU() throws {
        let limits = try decode(PterodactylLimits.self, #"{"cpu":0,"memory":2048,"disk":8192,"io":500}"#)
        XCTAssertEqual(limits.memory, 2048)
        XCTAssertEqual(limits.cpu, 0)
    }

    func testCalagopusSwapLimit() throws {
        let limits = try decode(CalagopusLimits.self, #"{"cpu":150,"memory":4096,"disk":8192,"swap":512}"#)
        XCTAssertEqual(limits.swap, 512)
        XCTAssertEqual(limits.cpu, 150)
    }

    func testKumaMetricsGroupSamplesByMonitor() {
        let dashboard = UptimeKumaMetricsParser.parse("""
        monitor_status{monitor_name="DNS",monitor_id="1"} 1
        monitor_response_time{monitor_name="DNS",monitor_id="1"} 24
        monitor_status{monitor_name="Web",monitor_id="2"} 0
        process_cpu_seconds_total 12
        """)
        XCTAssertEqual(dashboard.total, 2)
        XCTAssertEqual(dashboard.up, 1)
        XCTAssertEqual(dashboard.down, 1)
    }
}
