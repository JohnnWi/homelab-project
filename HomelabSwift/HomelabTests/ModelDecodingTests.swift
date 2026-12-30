import XCTest
@testable import Homelab

final class ModelDecodingTests: XCTestCase {
    func testChangeDetectionWatchList() throws {
        let data = Data("""
        {
          "00000000-0000-4000-8000-000000000001": {"url":"https://a.invalid","title":"","last_error":false,"paused":true,"last_checked":1700000000,"last_changed":null},
          "00000000-0000-4000-8000-000000000002": {"url":"https://b.invalid","title":"B","last_error":"Timeout","paused":false,"muted":true,"last_changed":1700000001},
          "00000000-0000-4000-8000-000000000003": {"url":"https://c.invalid","paused":false,"unknown":1},
          "00000000-0000-4000-8000-000000000004": {"url":"https://d.invalid","paused":false,"last_error":null},
          "00000000-0000-4000-8000-000000000005": {"url":42,"paused":false},
          "00000000-0000-4000-8000-000000000006": null
        }
        """.utf8)
        let watches = try JSONDecoder().decode(ChangeDetectionWatchList.self, from: data).watches
        XCTAssertEqual(watches.count, 4)
        XCTAssertEqual(watches.compactMap(\.lastError), ["Timeout"])
        XCTAssertEqual(watches.first?.title, "B")
        XCTAssertEqual(watches.first?.lastChanged?.timeIntervalSince1970, 1700000001)
        let paused = try XCTUnwrap(watches.first(where: { $0.paused }))
        XCTAssertEqual(paused.title, "https://a.invalid")
        XCTAssertEqual(paused.lastChecked?.timeIntervalSince1970, 1700000000)
        XCTAssertNil(paused.lastChanged)
        XCTAssertFalse(paused.muted)
        XCTAssertTrue(paused.tags.isEmpty)
        let info = try JSONDecoder().decode(ChangeDetectionSystemInfo.self,
            from: Data(#"{"version":"1.0","watch_count":4,"queue_size":0}"#.utf8))
        XCTAssertEqual(info.queueSize, 0)
        XCTAssertEqual(info.watchCount, 4)
        XCTAssertEqual(try ChangeDetectionAPIClient.endpoint(base: "https://example.invalid/sub/", path: "watch").path,
                       "/sub/api/v1/watch")
    }

    func testChangeDetectionBackupRoundTrip() throws {
        let instance = ServiceInstance(id: UUID(), type: .changedetection, label: "Test",
            url: "https://example.invalid", token: "", apiKey: "fake-key", fallbackUrl: "https://backup.invalid")
        let data = try JSONEncoder().encode(instance.toBackupEntry(isPreferred: true))
        let entry = try JSONDecoder().decode(BackupServiceEntry.self, from: data)
        XCTAssertEqual(entry.type, "changedetection")
        let restored = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(restored.type, .changedetection)
        XCTAssertEqual(restored.apiKey, instance.apiKey)
        XCTAssertEqual(restored.url, instance.url)
        XCTAssertEqual(restored.fallbackUrl, instance.fallbackUrl)
    }


    // MARK: - Portainer

    func testPortainerEndpointDecoding() throws {
        let json = """
        {
            "Id": 1,
            "Name": "local",
            "Type": 1,
            "URL": "unix:///var/run/docker.sock",
            "Status": 1,
            "PublicURL": "https://portainer.local",
            "GroupId": 1,
            "TagIds": [1, 2],
            "Snapshots": [{
                "DockerVersion": "24.0.7",
                "TotalCPU": 4,
                "TotalMemory": 8589934592,
                "RunningContainerCount": 12,
                "StoppedContainerCount": 3,
                "HealthyContainerCount": 10,
                "UnhealthyContainerCount": 0,
                "VolumeCount": 8,
                "ImageCount": 25,
                "ServiceCount": 0,
                "StackCount": 5,
                "Time": 1700000000
            }]
        }
        """.data(using: .utf8)!

        let endpoint = try JSONDecoder().decode(PortainerEndpoint.self, from: json)
        XCTAssertEqual(endpoint.Id, 1)
        XCTAssertEqual(endpoint.Name, "local")
        XCTAssertTrue(endpoint.isOnline)
        XCTAssertEqual(endpoint.Snapshots?.count, 1)
        XCTAssertEqual(endpoint.Snapshots?.first?.RunningContainerCount, 12)
        XCTAssertEqual(endpoint.Snapshots?.first?.TotalCPU, 4)
    }

    func testPortainerContainerDecoding() throws {
        let json = """
        {
            "Id": "abc123def456",
            "Names": ["/my-container"],
            "Image": "nginx:latest",
            "ImageID": "sha256:abc123",
            "Command": "nginx -g 'daemon off;'",
            "Created": 1700000000,
            "State": "running",
            "Status": "Up 3 hours",
            "Ports": [{"IP": "0.0.0.0", "PrivatePort": 80, "PublicPort": 8080, "Type": "tcp"}],
            "Labels": {"com.docker.compose.project": "homelab"},
            "HostConfig": {"NetworkMode": "bridge"},
            "NetworkSettings": {"Networks": {"bridge": {"IPAddress": "172.17.0.2", "Gateway": "172.17.0.1", "MacAddress": "02:42:ac:11:00:02", "NetworkID": "net123"}}},
            "Mounts": [{"Type": "bind", "Source": "/data", "Destination": "/var/data", "Mode": "rw", "RW": true}]
        }
        """.data(using: .utf8)!

        let container = try JSONDecoder().decode(PortainerContainer.self, from: json)
        XCTAssertEqual(container.Id, "abc123def456")
        XCTAssertEqual(container.displayName, "my-container")
        XCTAssertEqual(container.State, "running")
        let ports = try XCTUnwrap(container.Ports)
        XCTAssertEqual(ports.first?.PublicPort, 8080)
        let mounts = try XCTUnwrap(container.Mounts)
        XCTAssertEqual(mounts.count, 1)
    }

    func testContainerStatsDecoding() throws {
        let json = """
        {
            "cpu_stats": {
                "cpu_usage": {"total_usage": 5000000000, "percpu_usage": [2500000000, 2500000000]},
                "system_cpu_usage": 100000000000,
                "online_cpus": 4
            },
            "precpu_stats": {
                "cpu_usage": {"total_usage": 4000000000},
                "system_cpu_usage": 99000000000,
                "online_cpus": 4
            },
            "memory_stats": {
                "usage": 104857600,
                "limit": 2147483648,
                "stats": {"cache": 52428800}
            },
            "networks": {
                "eth0": {"rx_bytes": 1024000, "tx_bytes": 512000}
            }
        }
        """.data(using: .utf8)!

        let stats = try JSONDecoder().decode(ContainerStats.self, from: json)
        let cpuStats = try XCTUnwrap(stats.cpu_stats)
        XCTAssertEqual(cpuStats.online_cpus, 4)
        let memoryStats = try XCTUnwrap(stats.memory_stats)
        XCTAssertEqual(memoryStats.usage, 104857600)
        XCTAssertEqual(memoryStats.limit, 2147483648)
        XCTAssertEqual(stats.networks?["eth0"]?.rx_bytes, 1024000)
    }

    func testPortainerStackDecoding() throws {
        let json = """
        {"Id": 5, "Name": "homelab", "Type": 2, "EndpointId": 1, "Status": 1, "CreationDate": 1700000000}
        """.data(using: .utf8)!

        let stack = try JSONDecoder().decode(PortainerStack.self, from: json)
        XCTAssertEqual(stack.Id, 5)
        XCTAssertEqual(stack.Name, "homelab")
        XCTAssertTrue(stack.isActive)
    }

    // MARK: - Pi-hole

    func testPiholeStatsDecoding() throws {
        let json = """
        {
            "queries": {
                "total": 15000,
                "blocked": 3000,
                "percent_blocked": 20.0,
                "unique_domains": 5000,
                "forwarded": 9000,
                "cached": 3000
            },
            "gravity": {
                "domains_being_blocked": 120000,
                "last_update": 1700000000
            }
        }
        """.data(using: .utf8)!

        let stats = try JSONDecoder().decode(PiholeStats.self, from: json)
        XCTAssertEqual(stats.queries.total, 15000)
        XCTAssertEqual(stats.queries.blocked, 3000)
        XCTAssertEqual(stats.queries.percent_blocked, 20.0, accuracy: 0.01)
        XCTAssertEqual(stats.gravity.domains_being_blocked, 120000)
    }

    func testPiholeBlockingStatusDecoding() throws {
        let json = """
        {"blocking": "enabled"}
        """.data(using: .utf8)!

        let status = try JSONDecoder().decode(PiholeBlockingStatus.self, from: json)
        XCTAssertTrue(status.isEnabled)

        let json2 = """
        {"blocking": "disabled"}
        """.data(using: .utf8)!
        let status2 = try JSONDecoder().decode(PiholeBlockingStatus.self, from: json2)
        XCTAssertFalse(status2.isEnabled)
    }

    func testPiholeHistoryDecoding() throws {
        let json = """
        {
            "history": [
                {"timestamp": 1700000000, "total": 100, "blocked": 20},
                {"timestamp": 1700000600, "total": 150, "blocked": 30}
            ]
        }
        """.data(using: .utf8)!

        let history = try JSONDecoder().decode(PiholeQueryHistory.self, from: json)
        XCTAssertEqual(history.history.count, 2)
        XCTAssertEqual(history.history[0].total, 100)
        XCTAssertEqual(history.history[1].blocked, 30)
    }

    func testPiholeAuthDecoding() throws {
        let json = """
        {"session": {"sid": "abc123xyz", "valid": true, "totp": false}}
        """.data(using: .utf8)!

        let auth = try JSONDecoder().decode(PiholeAuthResponse.self, from: json)
        XCTAssertEqual(auth.session.sid, "abc123xyz")
        XCTAssertTrue(auth.session.valid)
    }

    func testPiholeDomainListResponseV6Decoding() throws {
        let json = """
        {
            "domains": [
                {"id": 11, "domain": "good.example", "kind": "exact", "list": "allow"},
                {"id": 12, "domain": "ads.example", "kind": "exact", "list": "deny"}
            ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(PiholeDomainListResponse.self, from: json)
        XCTAssertEqual(decoded.domains.count, 2)
        XCTAssertEqual(decoded.domains[0].id, 11)
        XCTAssertEqual(decoded.domains[0].type, .allow)
        XCTAssertEqual(decoded.domains[1].type, .deny)
    }

    func testPiholeDomainListResponseLegacyDecoding() throws {
        let json = """
        {
            "whitelist": ["allowed.example"],
            "blacklist": ["blocked.example"],
            "regex_whitelist": ["^safe\\\\.example$"],
            "regex_blacklist": ["^ads\\\\.example$"]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(PiholeDomainListResponse.self, from: json)

        XCTAssertEqual(decoded.domains.count, 4)
        XCTAssertEqual(decoded.domains.filter { $0.type == .allow }.count, 2)
        XCTAssertEqual(decoded.domains.filter { $0.type == .deny }.count, 2)
        XCTAssertEqual(decoded.domains.filter { $0.kind == "regex" }.count, 2)
    }

    // MARK: - Sonarr

    func testSonarrSeriesDecodingUsesStatisticsFallbacks() throws {
        let json = """
        {
            "id": 42,
            "title": "Severance",
            "statistics": {
                "episodeFileCount": 8,
                "episodeCount": 10,
                "sizeOnDisk": 1234567890
            },
            "images": [
                {"coverType": "poster", "remoteUrl": "/MediaCover/42/poster.jpg"}
            ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(SonarrSeries.self, from: json)
        XCTAssertEqual(decoded.id, 42)
        XCTAssertEqual(decoded.title, "Severance")
        XCTAssertEqual(decoded.episodeFileCount, 8)
        XCTAssertEqual(decoded.episodeCount, 10)
        XCTAssertEqual(decoded.sizeOnDisk, 1234567890)
        XCTAssertEqual(decoded.posterUrl, "/MediaCover/42/poster.jpg")
    }

    func testSonarrQueueRecordDecodingHandlesCamelCaseFallbacks() throws {
        let json = """
        {
            "page": 1,
            "records": [
                {
                    "id": 7,
                    "title": "Episode 1",
                    "size": 5000,
                    "sizeLeft": 1250,
                    "timeLeft": "00:05:00"
                }
            ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(SonarrQueueResponse.self, from: json)
        XCTAssertEqual(decoded.page, 1)
        XCTAssertEqual(decoded.pageSize, 0)
        XCTAssertEqual(decoded.records.count, 1)
        XCTAssertEqual(decoded.records[0].sizeleft, 1250)
        XCTAssertEqual(decoded.records[0].timeleft, "00:05:00")
        XCTAssertEqual(decoded.records[0].status, "unknown")
    }

    func testSonarrSystemStatusDecodingSupportsAppVersionFallback() throws {
        let json = """
        {
            "appVersion": "4.0.15.2941",
            "releaseBranch": "main"
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(SonarrSystemStatus.self, from: json)
        XCTAssertEqual(decoded.version, "4.0.15.2941")
        XCTAssertEqual(decoded.displayBranch, "Main")
    }

    // MARK: - Beszel

    func testBeszelSystemDecoding() throws {
        let json = """
        {
            "id": "sys001",
            "collectionId": "col001",
            "collectionName": "systems",
            "name": "homeserver",
            "host": "192.168.1.100",
            "port": 45876,
            "status": "up",
            "info": {
                "cpu": 23.5,
                "mp": 45.2,
                "m": 3.6,
                "mt": 7.8,
                "dp": 62.1,
                "d": 120.5,
                "dt": 194.0,
                "ns": 0.5,
                "nr": 1.2,
                "u": 864000,
                "cm": "Intel i7-12700",
                "os": "Ubuntu 24.04",
                "k": "6.5.0-35-generic",
                "h": "homeserver",
                "t": 52.0,
                "c": 12
            },
            "created": "2024-01-01T00:00:00Z",
            "updated": "2024-11-01T00:00:00Z"
        }
        """.data(using: .utf8)!

        let system = try JSONDecoder().decode(BeszelSystem.self, from: json)
        XCTAssertEqual(system.id, "sys001")
        XCTAssertEqual(system.name, "homeserver")
        XCTAssertTrue(system.isOnline)
        XCTAssertNotNil(system.info)
        let info = try XCTUnwrap(system.info)
        XCTAssertEqual(try XCTUnwrap(info.cpu), 23.5, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(info.mp), 45.2, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(info.m), 3.6, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(info.mt), 7.8, accuracy: 0.01)
        XCTAssertEqual(info.c, 12)
        XCTAssertEqual(info.os, "Ubuntu 24.04")
        XCTAssertEqual(info.cm, "Intel i7-12700")
    }

    func testBeszelSystemOffline() throws {
        let json = """
        {
            "id": "sys002", "collectionId": "col001", "collectionName": "systems",
            "name": "backup-server", "host": "192.168.1.101", "port": 45876,
            "status": "down",
            "info": {"cpu": 0, "mp": 0, "m": 0, "mt": 0, "dp": 0, "d": 0, "dt": 0, "ns": 0, "nr": 0, "u": 0},
            "created": "2024-01-01T00:00:00Z", "updated": "2024-11-01T00:00:00Z"
        }
        """.data(using: .utf8)!

        let system = try JSONDecoder().decode(BeszelSystem.self, from: json)
        XCTAssertFalse(system.isOnline)
    }

    func testBeszelRecordDecoding() throws {
        let json = """
        {
            "id": "rec001", "system": "sys001",
            "stats": {
                "cpu": 35.2, "mp": 50.1, "m": 4.0, "mt": 8.0,
                "dp": 65.0, "d": 125.0, "dt": 192.0,
                "ns": 1.0, "nr": 2.0,
                "dc": [
                    {"n": "nginx", "cpu": 1.2, "m": 50.5},
                    {"n": "postgres", "cpu": 5.0, "m": 200.3}
                ]
            },
            "created": "2024-11-01T12:00:00Z", "updated": "2024-11-01T12:00:00Z"
        }
        """.data(using: .utf8)!

        let record = try JSONDecoder().decode(BeszelSystemRecord.self, from: json)
        XCTAssertEqual(try XCTUnwrap(record.stats.cpu), 35.2, accuracy: 0.01)
        XCTAssertEqual(record.stats.dc?.count, 2)
        XCTAssertEqual(record.stats.dc?.first?.name, "nginx")
        XCTAssertEqual(try XCTUnwrap(record.stats.dc?.last?.m), 200.3, accuracy: 0.01)
    }

    // MARK: - Gitea

    func testGiteaUserDecoding() throws {
        let json = """
        {"id": 1, "login": "admin", "full_name": "Admin User", "email": "admin@local.host", "avatar_url": "https://gitea.local/avatar/1", "created": "2024-01-01T00:00:00Z"}
        """.data(using: .utf8)!

        let user = try JSONDecoder().decode(GiteaUser.self, from: json)
        XCTAssertEqual(user.id, 1)
        XCTAssertEqual(user.login, "admin")
        XCTAssertEqual(user.full_name, "Admin User")
    }

    func testGiteaRepoDecoding() throws {
        let json = """
        {
            "id": 10, "name": "homelab", "full_name": "admin/homelab",
            "description": "My homelab config",
            "owner": {"login": "admin", "avatar_url": "https://gitea.local/avatar/1"},
            "private": true, "fork": false,
            "stars_count": 5, "forks_count": 2,
            "open_issues_count": 3, "open_pr_counter": 1,
            "language": "TypeScript", "size": 2048,
            "updated_at": "2024-11-01T00:00:00Z", "created_at": "2024-01-01T00:00:00Z",
            "html_url": "https://gitea.local/admin/homelab",
            "default_branch": "main"
        }
        """.data(using: .utf8)!

        let repo = try JSONDecoder().decode(GiteaRepo.self, from: json)
        XCTAssertEqual(repo.name, "homelab")
        XCTAssertTrue(repo.isPrivate)
        XCTAssertEqual(repo.stars_count, 5)
        XCTAssertEqual(repo.language, "TypeScript")
        XCTAssertEqual(repo.default_branch, "main")
    }

    func testGiteaFileContentDecoding() throws {
        let json = """
        {
            "name": "README.md", "path": "README.md", "sha": "abc123",
            "type": "file", "size": 1234,
            "content": "IyBIZWxsbw==",
            "encoding": "base64",
            "url": "https://gitea.local/api/v1/repos/admin/test/contents/README.md",
            "html_url": "https://gitea.local/admin/test/src/branch/main/README.md",
            "download_url": "https://gitea.local/admin/test/raw/branch/main/README.md"
        }
        """.data(using: .utf8)!

        let file = try JSONDecoder().decode(GiteaFileContent.self, from: json)
        XCTAssertEqual(file.name, "README.md")
        XCTAssertTrue(file.isFile)
        XCTAssertFalse(file.isDirectory)
        XCTAssertTrue(file.isMarkdown)
        XCTAssertEqual(file.decodedContent, "# Hello")
    }

    func testGiteaFileDirectoryDecoding() throws {
        let json = """
        {
            "name": "src", "path": "src", "sha": "def456",
            "type": "dir", "size": 0,
            "url": "https://gitea.local/api/v1/repos/admin/test/contents/src",
            "html_url": "https://gitea.local/admin/test/src/branch/main/src"
        }
        """.data(using: .utf8)!

        let file = try JSONDecoder().decode(GiteaFileContent.self, from: json)
        XCTAssertTrue(file.isDirectory)
        XCTAssertFalse(file.isFile)
    }

    func testGiteaCommitDecoding() throws {
        let json = """
        {
            "sha": "abc123def456789012345678901234567890abcd",
            "url": "https://gitea.local/api/v1/repos/admin/test/git/commits/abc123",
            "html_url": "https://gitea.local/admin/test/commit/abc123",
            "commit": {
                "message": "feat: add new feature\\n\\nDetailed description",
                "author": {"name": "Admin", "email": "admin@local.host", "date": "2024-11-01T12:00:00Z"},
                "committer": {"name": "Admin", "email": "admin@local.host", "date": "2024-11-01T12:00:00Z"}
            },
            "author": {"login": "admin", "avatar_url": "https://gitea.local/avatar/1"}
        }
        """.data(using: .utf8)!

        let commit = try JSONDecoder().decode(GiteaCommit.self, from: json)
        XCTAssertTrue(commit.sha.hasPrefix("abc123"))
        XCTAssertEqual(commit.commit.author.name, "Admin")
        XCTAssertTrue(commit.commit.message.hasPrefix("feat: add new feature"))
    }

    func testGiteaIssueDecoding() throws {
        let json = """
        {
            "id": 1, "number": 42, "title": "Bug: login fails",
            "body": "Description of the bug",
            "state": "open",
            "user": {"login": "admin", "avatar_url": "https://gitea.local/avatar/1"},
            "labels": [{"id": 1, "name": "bug", "color": "FF0000"}],
            "comments": 3,
            "created_at": "2024-11-01T00:00:00Z",
            "updated_at": "2024-11-01T12:00:00Z",
            "closed_at": null,
            "pull_request": null
        }
        """.data(using: .utf8)!

        let issue = try JSONDecoder().decode(GiteaIssue.self, from: json)
        XCTAssertEqual(issue.number, 42)
        XCTAssertTrue(issue.isOpen)
        XCTAssertFalse(issue.isPR)
        XCTAssertEqual(issue.labels.count, 1)
        XCTAssertEqual(issue.labels.first?.name, "bug")
    }

    func testGiteaBranchDecoding() throws {
        let json = """
        {"name": "main", "commit": {"id": "abc123", "message": "Initial commit"}, "protected": true}
        """.data(using: .utf8)!

        let branch = try JSONDecoder().decode(GiteaBranch.self, from: json)
        XCTAssertEqual(branch.name, "main")
        XCTAssertTrue(branch.protected)
        XCTAssertEqual(branch.commit.message, "Initial commit")
    }

    func testGiteaHeatmapItemDecoding() throws {
        let json = """
        {"timestamp": 1700000000, "contributions": 5}
        """.data(using: .utf8)!

        let item = try JSONDecoder().decode(GiteaHeatmapItem.self, from: json)
        XCTAssertEqual(item.contributions, 5)
        XCTAssertEqual(item.timestamp, 1700000000)
    }

    // MARK: - ServiceConnection

    func testServiceConnectionEncoding() throws {
        let conn = ServiceConnection(type: .portainer, url: "https://portainer.local/", token: "jwt123", apiKey: "key456")
        let data = try JSONEncoder().encode(conn)
        let decoded = try JSONDecoder().decode(ServiceConnection.self, from: data)
        XCTAssertEqual(decoded.type, .portainer)
        XCTAssertEqual(decoded.url, "https://portainer.local")  // trailing slash stripped
        XCTAssertEqual(decoded.token, "jwt123")
        XCTAssertEqual(decoded.apiKey, "key456")
    }

    func testPiHoleServiceConnectionEncoding() throws {
        let conn = ServiceConnection(
            type: .pihole,
            url: "https://pihole.local/",
            token: "sid123",
            piholePassword: "secret",
            piholeAuthMode: .session
        )
        let data = try JSONEncoder().encode(conn)
        let decoded = try JSONDecoder().decode(ServiceConnection.self, from: data)
        XCTAssertEqual(decoded.url, "https://pihole.local")
        XCTAssertEqual(decoded.token, "sid123")
        XCTAssertEqual(decoded.piholePassword, "secret")
        XCTAssertEqual(decoded.piholeAuthMode, .session)
        XCTAssertEqual(decoded.piHoleStoredSecret, "secret")
    }

    func testPiHoleLegacyConnectionDecodingFallsBackToApiKey() throws {
        let json = """
        {
            "type": "pihole",
            "url": "https://pihole.local",
            "token": "legacy-token",
            "apiKey": "legacy-secret"
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ServiceConnection.self, from: json)
        XCTAssertEqual(decoded.type, .pihole)
        XCTAssertEqual(decoded.token, "legacy-token")
        XCTAssertEqual(decoded.piHoleStoredSecret, "legacy-secret")
        XCTAssertNil(decoded.piholePassword)
        XCTAssertNil(decoded.piholeAuthMode)
    }

    func testPiHoleUpdatingTokenPreservesSecretAndMode() {
        let conn = ServiceConnection(
            type: .pihole,
            url: "https://pihole.local",
            token: "old",
            piholePassword: "secret",
            piholeAuthMode: .legacy
        )

        let updated = conn.updatingToken("new", piholeAuthMode: .session)
        XCTAssertEqual(updated.token, "new")
        XCTAssertEqual(updated.piholePassword, "secret")
        XCTAssertEqual(updated.piholeAuthMode, .session)
    }

    func testServiceConnectionFallbackUrl() throws {
        let conn1 = ServiceConnection(type: .pihole, url: "https://pihole.local", token: "sid123", fallbackUrl: "")
        XCTAssertNil(conn1.fallbackUrl) // empty string should be nil

        let conn2 = ServiceConnection(type: .pihole, url: "https://pihole.local", token: "sid123", fallbackUrl: "https://pihole.backup")
        XCTAssertEqual(conn2.fallbackUrl, "https://pihole.backup")
    }

    func testServiceInstanceEncoding() throws {
        let instance = ServiceInstance(
            id: UUID(uuidString: "30000000-0000-0000-0000-000000000001")!,
            type: .proxmox,
            label: "Proxmox Lab",
            url: "https://proxmox.lab/",
            token: "ticket123",
            username: "root",
            apiKey: "csrf456",
            proxmoxAuthMode: .credentials,
            proxmoxRealm: "pve",
            proxmoxOTP: "123456",
            fallbackUrl: "https://portainer.example.com/",
            allowSelfSigned: true
        )

        let data = try JSONEncoder().encode(instance)
        let decoded = try JSONDecoder().decode(ServiceInstance.self, from: data)

        XCTAssertEqual(decoded.id, instance.id)
        XCTAssertEqual(decoded.type, ServiceType.proxmox)
        XCTAssertEqual(decoded.label, "Proxmox Lab")
        XCTAssertEqual(decoded.url, "https://proxmox.lab")
        XCTAssertEqual(decoded.apiKey, "csrf456")
        XCTAssertEqual(decoded.username, "root")
        XCTAssertEqual(decoded.proxmoxAuthMode, ProxmoxAuthMode.credentials)
        XCTAssertEqual(decoded.proxmoxRealm, "pve")
        XCTAssertEqual(decoded.proxmoxOTP, "123456")
        XCTAssertEqual(decoded.fallbackUrl, "https://portainer.example.com")
        XCTAssertTrue(decoded.allowSelfSigned)
    }

    func testLegacyServiceConnectionMigrationUsesDisplayNameLabel() {
        let connection = ServiceConnection(
            type: .beszel,
            url: "https://beszel.local",
            token: "token-1",
            username: "ops@example.com"
        )

        let migrated = connection.migratedInstance(id: UUID(uuidString: "30000000-0000-0000-0000-000000000002")!)

        XCTAssertEqual(migrated.id.uuidString, "30000000-0000-0000-0000-000000000002")
        XCTAssertEqual(migrated.type, .beszel)
        XCTAssertEqual(migrated.label, ServiceType.beszel.displayName)
        XCTAssertEqual(migrated.url, "https://beszel.local")
        XCTAssertEqual(migrated.token, "token-1")
        XCTAssertEqual(migrated.username, "ops@example.com")
    }

    func testProxmoxTaskLogDecoding() throws {
        let json = """
        {
            "data": [
                { "n": 2, "t": "second line" },
                { "n": 1, "t": "first line" }
            ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProxmoxAPIResponse<[ProxmoxTaskLogEntry]>.self, from: json)

        XCTAssertEqual(decoded.data.count, 2)
        XCTAssertEqual(decoded.data[0].n, 2)
        XCTAssertEqual(decoded.data[1].t, "first line")
    }

    func testProxmoxRRDDataDecodingProvidesComputedMetrics() throws {
        let json = """
        {
            "time": 1710000000,
            "cpu": 0.42,
            "maxcpu": 4,
            "mem": 2147483648,
            "maxmem": 4294967296,
            "netin": 1048576,
            "netout": 524288,
            "diskread": 4096,
            "diskwrite": 2048
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProxmoxRRDData.self, from: json)

        XCTAssertEqual(decoded.cpuPercent, 42, accuracy: 0.01)
        XCTAssertEqual(decoded.memoryPercent, 50, accuracy: 0.01)
        XCTAssertEqual(decoded.networkRate, 1572864, accuracy: 0.01)
        XCTAssertEqual(decoded.diskRate, 6144, accuracy: 0.01)
        XCTAssertNotNil(decoded.date)
        XCTAssertTrue(decoded.hasData)
    }

    func testProxmoxApiTokenPartsParseRawToken() {
        let parsed = ProxmoxAPITokenParts(rawValue: "root@pam!homelab=super-secret-token")

        XCTAssertEqual(parsed?.user, "root")
        XCTAssertEqual(parsed?.realm, "pam")
        XCTAssertEqual(parsed?.tokenID, "homelab")
        XCTAssertEqual(parsed?.secret, "super-secret-token")
        XCTAssertEqual(parsed?.rawValue, "root@pam!homelab=super-secret-token")
    }

    func testProxmoxApiTokenPartsRejectInvalidToken() {
        XCTAssertNil(ProxmoxAPITokenParts(rawValue: "root@pam"))
        XCTAssertNil(ProxmoxAPITokenParts(user: "root", realm: "pam", tokenID: "", secret: "secret"))
    }

    func testProxmoxGuestConfigParsesDynamicInterfacesAndDisks() throws {
        let json = """
        {
            "name": "ubuntu-vm",
            "memory": 4096,
            "cores": 4,
            "cpu": "x86-64-v2-AES",
            "net0": "virtio=BC:24:11:22:33:44,bridge=vmbr0,firewall=1,tag=20,rate=50",
            "ipconfig0": "ip=192.168.10.20/24,gw=192.168.10.1",
            "scsi0": "local-lvm:vm-101-disk-0,size=64G,backup=1,replicate=0,ssd=1",
            "rootfs": "local-zfs:subvol-101-disk-0,size=8G"
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProxmoxGuestConfig.self, from: json)

        XCTAssertEqual(decoded.networkInterfaces.count, 1)
        XCTAssertEqual(decoded.displayName, "ubuntu-vm")
        XCTAssertEqual(decoded.networkInterfaces.first?.model, "virtio")
        XCTAssertEqual(decoded.networkInterfaces.first?.bridge, "vmbr0")
        XCTAssertEqual(decoded.networkInterfaces.first?.ipAddress, "192.168.10.20/24")
        XCTAssertEqual(decoded.networkInterfaces.first?.gateway, "192.168.10.1")
        XCTAssertEqual(decoded.diskDevices.count, 2)
        XCTAssertEqual(decoded.diskDevices.first(where: { $0.key == "scsi0" })?.storage, "local-lvm")
        XCTAssertEqual(decoded.diskDevices.first(where: { $0.key == "scsi0" })?.size, "64G")
        XCTAssertEqual(decoded.diskDevices.first(where: { $0.key == "rootfs" })?.mountPoint, "/")
    }

    func testProxmoxGuestConfigParsesAgentFlags() throws {
        let json = """
        {
            "name": "debian-ct",
            "agent": "enabled=1,fstrim_cloned_disks=1"
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProxmoxGuestConfig.self, from: json)

        XCTAssertEqual(decoded.guestAgentEnabled, true)
    }

    func testProxmoxGuestConfigUsesHostnameForLXCDisplayName() throws {
        let json = """
        {
            "hostname": "debian-ct",
            "memory": 2048,
            "cores": 2
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProxmoxGuestConfig.self, from: json)

        XCTAssertEqual(decoded.hostname, "debian-ct")
        XCTAssertEqual(decoded.displayName, "debian-ct")
    }

    func testProxmoxGuestAgentUsersAndTimezoneDecode() throws {
        let usersJSON = """
        {
            "data": [
                { "user": "root", "login-time": 1712731092.25 },
                { "user": "ops", "domain": "LAB", "login-time": 1712732092.5 }
            ]
        }
        """.data(using: .utf8)!

        let timezoneJSON = """
        {
            "data": {
                "zone": "Europe/Rome",
                "offset": 7200
            }
        }
        """.data(using: .utf8)!

        let users = try JSONDecoder().decode(ProxmoxAPIResponse<[ProxmoxGuestAgentUser]>.self, from: usersJSON).data
        let timezone = try JSONDecoder().decode(ProxmoxAPIResponse<ProxmoxGuestAgentTimezone>.self, from: timezoneJSON).data

        XCTAssertEqual(users.count, 2)
        XCTAssertEqual(users[0].displayName, "root")
        XCTAssertEqual(users[1].displayName, "LAB\\ops")
        XCTAssertNotNil(users[0].loginDate)
        XCTAssertEqual(timezone.displayName, "Europe/Rome (UTC+02:00)")
    }

    func testProxmoxGuestAgentFilesystemDecodingProvidesUsageAndDiskSummary() throws {
        let json = """
        {
            "data": [
                {
                    "name": "/dev/sda2",
                    "mountpoint": "/",
                    "type": "ext4",
                    "used-bytes": 32212254720,
                    "total-bytes": 64424509440,
                    "disk": [
                        { "bus-type": "scsi", "dev": "/dev/sda" }
                    ]
                }
            ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProxmoxAPIResponse<[ProxmoxGuestAgentFilesystem]>.self, from: json)
        let filesystem = try XCTUnwrap(decoded.data.first)

        XCTAssertEqual(filesystem.mountpoint, "/")
        XCTAssertEqual(filesystem.capacityBytes, 64_424_509_440)
        XCTAssertEqual(filesystem.usagePercent, 0.5, accuracy: 0.0001)
        XCTAssertEqual(filesystem.diskSummary, "scsi • /dev/sda")
    }

    func testProxmoxBackupJobFallbackIdIsStable() throws {
        let json = """
        {
            "enabled": 1,
            "storage": "pbs-store",
            "schedule": "daily",
            "vmid": "100,101",
            "mode": "snapshot"
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProxmoxBackupJob.self, from: json)

        XCTAssertEqual(decoded.id, decoded.id)
        XCTAssertFalse(decoded.id.isEmpty)
        XCTAssertEqual(decoded.id, "pbs-store|daily|100,101|snapshot")
    }

    func testProxmoxSnapshotDecodingKeepsCurrentMarker() throws {
        let json = """
        {
            "name": "current",
            "description": "Current running state",
            "snaptime": 1700000000,
            "vmstate": 1
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProxmoxSnapshot.self, from: json)

        XCTAssertTrue(decoded.isCurrent)
        XCTAssertTrue(decoded.hasVMState)
        XCTAssertEqual(decoded.name, "current")
    }

    func testProxmoxReplicationJobFallbackIdIsStable() throws {
        let json = """
        {
            "source": "pve-1",
            "target": "pve-2",
            "guest": 100,
            "schedule": "*/15",
            "type": "local"
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProxmoxReplicationJob.self, from: json)

        XCTAssertEqual(decoded.id, decoded.id)
        XCTAssertFalse(decoded.id.isEmpty)
        XCTAssertEqual(decoded.id, "pve-1|pve-2|100|*/15|local")
    }

    func testProxmoxConsoleSessionUsesTicketCookie() async throws {
        let client = ProxmoxAPIClient(instanceId: UUID())
        await client.configure(
            url: "https://proxmox.lab",
            ticket: "ticket123",
            csrfToken: "csrf456",
            username: "root",
            password: "secret",
            realm: "pam"
        )

        let session = try await client.consoleSession(node: "pve-1", vmid: 101, type: "kvm")

        XCTAssertEqual(session.cookieName, "PVEAuthCookie")
        XCTAssertEqual(session.cookieValue, "ticket123")
        XCTAssertEqual(session.cookieDomain, "proxmox.lab")
        XCTAssertTrue(session.isSecure)
        XCTAssertEqual(
            session.url.absoluteString,
            "https://proxmox.lab/?console=kvm&vmid=101&node=pve-1&resize=off"
        )
    }

    func testProxmoxConsoleSessionTracksHttpScheme() async throws {
        let client = ProxmoxAPIClient(instanceId: UUID())
        await client.configure(
            url: "http://proxmox.lab:8006",
            ticket: "ticket123",
            csrfToken: "csrf456",
            username: "root",
            password: "secret",
            realm: "pam"
        )

        let session = try await client.consoleSession(node: "pve-1", vmid: 101, type: "lxc")

        XCTAssertFalse(session.isSecure)
        XCTAssertEqual(
            session.url.absoluteString,
            "http://proxmox.lab:8006/?console=lxc&vmid=101&node=pve-1&resize=off"
        )
    }

    func testProxmoxTaskRunningStateStopsAfterEndOrExitStatus() {
        let finished = ProxmoxTask(
            upid: "UPID:test",
            type: "qmstart",
            status: "stopped",
            starttime: 1_700_000_000,
            endtime: 1_700_000_060,
            exitstatus: "OK"
        )

        let failed = ProxmoxTask(
            upid: "UPID:failed",
            type: "qmstart",
            status: nil,
            starttime: 1_700_000_000,
            endtime: nil,
            exitstatus: "TASK ERROR: failed"
        )

        XCTAssertFalse(finished.isRunning)
        XCTAssertFalse(failed.isRunning)
        XCTAssertTrue(finished.isOk)
    }

    func testServiceTypeDecodesLinuxUpdateRawValue() throws {
        let data = Data("\"linux_update\"".utf8)
        let decoded = try JSONDecoder().decode(ServiceType.self, from: data)
        XCTAssertEqual(decoded, .linuxUpdate)
    }

    func testServiceTypeEncodesLinuxUpdateWithCanonicalRawValue() throws {
        let data = try JSONEncoder().encode(ServiceType.linuxUpdate)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\"linux_update\"")
    }

    func testServiceTypeDecodesTrueNASAliases() throws {
        let aliases = ["truenas", "truenas_scale", "truenasscale", "truenas_core", "truenascore"]
        for alias in aliases {
            let data = Data("\"\(alias)\"".utf8)
            let decoded = try JSONDecoder().decode(ServiceType.self, from: data)
            XCTAssertEqual(decoded, .truenas, "Alias \(alias) should decode as TrueNAS")
        }
    }

    func testServiceTypeEncodesTrueNASWithCanonicalRawValue() throws {
        let data = try JSONEncoder().encode(ServiceType.truenas)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\"truenas\"")
    }

    func testTrueNASAPIKeyTransportRequiresSecureWebSocket() {
        XCTAssertTrue(TrueNASAPIClient.usesSecureAPITransport("truenas.local"))
        XCTAssertTrue(TrueNASAPIClient.usesSecureAPITransport("https://truenas.local"))
        XCTAssertTrue(TrueNASAPIClient.usesSecureAPITransport("wss://truenas.local/api/current"))
        XCTAssertFalse(TrueNASAPIClient.usesSecureAPITransport("http://truenas.local"))
        XCTAssertFalse(TrueNASAPIClient.usesSecureAPITransport("ws://truenas.local/websocket"))
    }

    func testHomeAssistantStatesAreGroupedAndMalformedRowsSkipped() throws {
        let json = """
        [null, 1, {}, {"entity_id":"invalid"}, {"entity_id":".x"}, {"entity_id":"x."},
         {"entity_id":"sensor.test","state":"21.5","last_changed":"2026-01-01T10:00:00.123456+00:00",
          "attributes":{"friendly_name":"Test","unit_of_measurement":"°C"}},
         {"entity_id":"light.test","state":"on"},
         {"entity_id":"sensor.offline","state":"unavailable","attributes":{"unit_of_measurement":"W"}}]
        """
        let states = try JSONDecoder().decode(HomeAssistantStates.self, from: Data(json.utf8))
        XCTAssertEqual(states.entities.map(\.id), ["sensor.test", "light.test", "sensor.offline"])
        XCTAssertEqual(states.entities[0].displayState, "21.5 °C")
        XCTAssertEqual(states.entities[0].lastChanged, "2026-01-01T10:00:00+00:00")
        XCTAssertEqual(states.entities[1].name, "light.test")
        XCTAssertNil(states.entities[1].lastChanged)
        XCTAssertEqual(states.entities[2].displayState, "unavailable")

        let snapshot = HomeAssistantDashboardSnapshot(
            config: try JSONDecoder().decode(HomeAssistantConfig.self, from: Data("{}".utf8)),
            entities: states.entities
        )
        XCTAssertEqual(snapshot.groups(matching: "").map(\.domain), ["light", "sensor"])
        XCTAssertEqual(snapshot.groups(matching: " TEST ").map(\.entities.count), [1, 1])
        XCTAssertEqual(snapshot.version, "—")
    }

    func testHomeAssistantConfigDecoding() throws {
        let json = """
        {"version":"2026.1.0","location_name":"Test Home","time_zone":"UTC",
         "unit_system":{"length":"km","temperature":"°C","mass":"g","volume":"L"},
         "components":["api","sensor"]}
        """
        let config = try JSONDecoder().decode(HomeAssistantConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.version, "2026.1.0")
        XCTAssertEqual(config.locationName, "Test Home")
        XCTAssertEqual(config.timeZone, "UTC")
        XCTAssertEqual(config.units, ["°C", "km", "g", "L"])
        XCTAssertEqual(config.componentCount, 2)
    }

    func testHomeAssistantEndpointKeepsPrefixAndTrailingSlash() throws {
        XCTAssertEqual(
            try HomeAssistantAPIClient.endpoint(base: "https://ha.invalid/prefix/?x=1#y", path: "").absoluteString,
            "https://ha.invalid/prefix/api/"
        )
        XCTAssertEqual(
            try HomeAssistantAPIClient.endpoint(base: "http://ha.invalid:8123", path: "states").absoluteString,
            "http://ha.invalid:8123/api/states"
        )
        XCTAssertThrowsError(try HomeAssistantAPIClient.endpoint(base: "ftp://ha.invalid", path: ""))
    }

    private func decodeImmich<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testImmichVersionSupportsPrereleasesAndRejectsOtherServers() throws {
        XCTAssertEqual(
            try decodeImmich(ImmichVersion.self, #"{"major":4,"minor":0,"patch":1,"prerelease":null}"#).displayName,
            "v4.0.1"
        )
        XCTAssertEqual(
            try decodeImmich(ImmichVersion.self, #"{"major":4,"minor":0,"patch":0,"prerelease":0}"#).displayName,
            "v4.0.0-rc.0"
        )
        XCTAssertThrowsError(try decodeImmich(ImmichVersion.self, #"{"version":"1.0"}"#))
    }

    func testImmichUserQuotaIsOptional() throws {
        let user = try decodeImmich(
            ImmichUser.self,
            #"{"id":"u1","name":null,"email":"user@example.invalid","quotaSizeInBytes":null,"quotaUsageInBytes":5000000000}"#
        )
        XCTAssertEqual(user.name, "user@example.invalid")
        XCTAssertNil(user.quotaSize)
        XCTAssertEqual(user.quotaUsage, 5_000_000_000)
        XCTAssertThrowsError(try decodeImmich(ImmichUser.self, "{}"))
    }

    func testImmichStatisticsTolerateMissingFieldsAndMalformedRows() throws {
        let assets = try decodeImmich(ImmichAssetStats.self, #"{"images":10,"videos":"2"}"#)
        XCTAssertEqual(assets.images, 10)
        XCTAssertEqual(assets.videos, 2)
        XCTAssertNil(assets.total)

        let server = try decodeImmich(ImmichServerStats.self, """
        {"photos":3,"videos":1,"usage":300,"usageByUser":[null,{},
         {"userId":"a","userName":"A","photos":1,"videos":0,"usage":100},
         {"userId":"b","userName":"B","photos":2,"videos":1,"usage":200}]}
        """)
        XCTAssertEqual(server.usage, 300)
        XCTAssertEqual(server.users.map(\.name), ["B", "A"])
        XCTAssertTrue(try decodeImmich(ImmichServerStats.self, "{}").users.isEmpty)
    }

    func testImmichAlbumsAreSortedDeduplicatedAndMalformedRowsSkipped() throws {
        let albums = try decodeImmich(ImmichAlbums.self, """
        [1,{"albumName":"No id"},{"id":"a","albumName":"Small","assetCount":1,"shared":false},
         {"id":"b","albumName":"Big","assetCount":9,"shared":true},{"id":"b","albumName":"Big","assetCount":9}]
        """).albums
        XCTAssertEqual(albums.map(\.name), ["Big", "Small"])
        XCTAssertEqual(albums.map(\.shared), [true, false])
    }

    func testImmichEndpointKeepsPrefix() throws {
        XCTAssertEqual(
            try ImmichAPIClient.endpoint(base: "https://photos.invalid/prefix/?x=1#y", path: "users/me").absoluteString,
            "https://photos.invalid/prefix/api/users/me"
        )
        XCTAssertThrowsError(try ImmichAPIClient.endpoint(base: "ftp://photos.invalid", path: "albums"))
    }

    private func decodePaperless<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testPaperlessStatisticsAcceptBothFileTypeCountersAndSkipMalformedRows() throws {
        let stats = try decodePaperless(PaperlessStatistics.self, """
        {"documents_total":12,"documents_inbox":3,"inbox_tag":1,"character_count":5000000000,
         "document_file_type_counts":[null,{"mime_type":"no/count"},
         {"mime_type":"image/png","document_count":2},
         {"mime_type":"application/pdf","mime_type_count":10}]}
        """)
        XCTAssertEqual(stats.total, 12)
        XCTAssertEqual(stats.inbox, 3)
        XCTAssertEqual(stats.characters, 5_000_000_000)
        XCTAssertEqual(stats.fileTypes.map(\.mimeType), ["application/pdf", "image/png"])
        XCTAssertEqual(stats.fileTypes.map(\.count), [10, 2])
    }

    func testPaperlessStatisticsAllowMissingInboxTagAndRejectOtherServers() throws {
        let stats = try decodePaperless(
            PaperlessStatistics.self,
            #"{"documents_total":0,"documents_inbox":null,"inbox_tag":null}"#
        )
        XCTAssertNil(stats.inbox)
        XCTAssertNil(stats.characters)
        XCTAssertTrue(stats.fileTypes.isEmpty)
        XCTAssertThrowsError(try decodePaperless(PaperlessStatistics.self, #"{"status":"ok"}"#))
    }

    func testPaperlessDocumentsAcceptDatesDateTimesAndOptionalRelations() throws {
        let documents = try decodePaperless(PaperlessDocuments.self, """
        {"count":3,"next":null,"previous":null,"results":[{"title":"No id"},
         {"id":2,"title":"Invoice","created":"2024-05-02","correspondent":7,"document_type":4,"tags":[1,3]},
         {"id":1,"title":"","created":"2024-05-01T00:00:00+02:00","correspondent":null,"document_type":null,"tags":[]}]}
        """).documents
        XCTAssertEqual(documents.map(\.id), [2, 1])
        XCTAssertEqual(documents.map(\.title), ["Invoice", "—"])
        // 2024-05-02 and 2024-05-01 at midnight UTC.
        XCTAssertEqual(documents.map { $0.created?.timeIntervalSince1970 }, [1_714_608_000, 1_714_521_600])
        XCTAssertEqual(documents.map(\.correspondentId), [7, nil])
        XCTAssertEqual(documents.map(\.documentTypeId), [4, nil])
        XCTAssertEqual(documents.map(\.tagIds), [[1, 3], []])
    }

    func testPaperlessNamesExposeTotalCountAndFurtherPages() throws {
        let first = try decodePaperless(PaperlessNamesPage.self, """
        {"count":2,"next":"https://paperless.invalid/api/tags/?page=2","results":[{"id":1,"name":"Inbox"}]}
        """)
        XCTAssertEqual(first.count, 2)
        XCTAssertTrue(first.hasNext)
        XCTAssertEqual(first.names, [1: "Inbox"])
        let empty = try decodePaperless(PaperlessNamesPage.self, #"{"count":0,"next":null,"results":[]}"#)
        XCTAssertFalse(empty.hasNext)
    }

    func testPaperlessEndpointKeepsPrefixAndTrailingSlash() throws {
        XCTAssertEqual(
            try PaperlessAPIClient.endpoint(
                base: "https://docs.invalid/prefix/?x=1#y",
                path: "tags/",
                query: [URLQueryItem(name: "page", value: "1")]
            ).absoluteString,
            "https://docs.invalid/prefix/api/tags/?page=1"
        )
        XCTAssertThrowsError(try PaperlessAPIClient.endpoint(base: "ftp://docs.invalid", path: "statistics/"))
    }

    private func decodeJellyfin<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testJellyfinServerInfoOnlyRequiresId() throws {
        let full = try decodeJellyfin(
            JellyfinServerInfo.self,
            #"{"Id":"s1","ServerName":"Test","Version":"10.8.13","OperatingSystem":"Linux"}"#
        )
        XCTAssertEqual(full.id, "s1")
        XCTAssertEqual(full.name, "Test")
        XCTAssertEqual(full.version, "10.8.13")
        XCTAssertEqual(full.operatingSystem, "Linux")
        // Recent servers report an empty operating system.
        XCTAssertNil(try decodeJellyfin(JellyfinServerInfo.self, #"{"Id":"s1","OperatingSystem":""}"#).operatingSystem)
        XCTAssertThrowsError(try decodeJellyfin(JellyfinServerInfo.self, #"{"version":"1.0"}"#))
    }

    func testJellyfinMissingCountsStayUnknown() throws {
        let counts = try decodeJellyfin(
            JellyfinCounts.self,
            #"{"MovieCount":12,"SeriesCount":0,"EpisodeCount":340}"#
        )
        XCTAssertEqual(counts.movies, 12)
        XCTAssertEqual(counts.series, 0)
        XCTAssertEqual(counts.episodes, 340)
        XCTAssertNil(counts.books)
    }

    func testJellyfinLibrariesSkipMalformedRowsAndAllowMixedContent() throws {
        let libraries = try decodeJellyfin(JellyfinLibraries.self, """
        {"Items":[null,{"Name":"No id"},{"Id":"a","Name":"Films","CollectionType":"movies"},
         {"Id":"a","Name":"Repeated"},{"Id":"b","Name":"Mixed"}],"TotalRecordCount":5}
        """).libraries
        XCTAssertEqual(libraries.map(\.name), ["Films", "Mixed"])
        XCTAssertEqual(libraries.map(\.collectionType), ["movies", nil])
        XCTAssertThrowsError(try decodeJellyfin(JellyfinLibraries.self, "{}"))
    }

    func testJellyfinSessionsListPlaybackFirstThenLatestActivity() throws {
        let sessions = try decodeJellyfin(JellyfinSessions.self, """
        [1,{"UserName":"No id"},
         {"Id":"old","LastActivityDate":"2026-01-01T10:00:00.0000000Z","NowPlayingItem":null},
         {"Id":"new","LastActivityDate":"2026-01-01T12:00:00.0000000Z","PlayState":{"IsPaused":false}},
         {"Id":"play","UserName":"Test","Client":"Web","DeviceName":"Browser",
          "LastActivityDate":"2026-01-01T09:00:00.0000000Z",
          "NowPlayingItem":{"Name":"Pilot","SeriesName":"Show"},"PlayState":{"IsPaused":true}}]
        """).sessions
        XCTAssertEqual(sessions.map(\.id), ["play", "new", "old"])
        XCTAssertEqual(sessions.first?.nowPlaying?.title, "Pilot")
        XCTAssertEqual(sessions.first?.nowPlaying?.seriesName, "Show")
        XCTAssertEqual(sessions.map(\.isPaused), [true, false, false])
        XCTAssertNil(sessions[1].nowPlaying)
    }

    func testJellyfinEndpointKeepsPrefix() throws {
        XCTAssertEqual(
            try JellyfinAPIClient.endpoint(base: "https://media.invalid/prefix/?x=1#y", path: "System/Info").absoluteString,
            "https://media.invalid/prefix/System/Info"
        )
        XCTAssertThrowsError(try JellyfinAPIClient.endpoint(base: "ftp://media.invalid", path: "Sessions"))
    }

    func testWakapiSummaryDecodingSupportsNativeSummaryPayload() throws {
        let json = """
        {
            "user_id": "writeuser",
            "from": "2026-04-07T00:00:00Z",
            "to": "2026-04-07T23:59:59Z",
            "projects": [
                { "key": "Homelab", "total": 5400 }
            ],
            "languages": [
                { "key": "Swift", "total": 3600 },
                { "key": "Kotlin", "total": 1800 }
            ],
            "editors": [
                { "key": "Xcode", "total": 5400 }
            ],
            "operating_systems": [
                { "key": "macOS", "total": 5400 }
            ],
            "machines": [
                { "key": "mbp", "total": 5400 }
            ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(WakapiSummary.self, from: json)

        XCTAssertEqual(decoded.userId, "writeuser")
        XCTAssertEqual(decoded.projects?.first?.displayName, "Homelab")
        XCTAssertEqual(decoded.projects?.first?.effectiveTotalSeconds ?? 0, 5400, accuracy: 0.001)
        XCTAssertEqual(decoded.languages?.first?.displayName, "Swift")
        XCTAssertEqual(decoded.effectiveGrandTotal.hours, 1)
        XCTAssertEqual(decoded.effectiveGrandTotal.minutes, 30)
    }

    func testWakapiSummaryDecodingKeepsLegacyCompatiblePayload() throws {
        let json = """
        {
            "grand_total": {
                "hours": 2,
                "minutes": 15,
                "text": "2 hrs 15 mins",
                "total_seconds": 8100
            },
            "projects": [
                {
                    "name": "Homelab",
                    "hours": 2,
                    "minutes": 15,
                    "text": "2 hrs 15 mins",
                    "total_seconds": 8100,
                    "percent": 100
                }
            ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(WakapiSummary.self, from: json)

        XCTAssertEqual(decoded.effectiveGrandTotal.hours, 2)
        XCTAssertEqual(decoded.effectiveGrandTotal.minutes, 15)
        XCTAssertEqual(decoded.projects?.first?.displayName, "Homelab")
        XCTAssertEqual(decoded.projects?.first?.resolvedPercent(sectionTotalSeconds: 8100) ?? 0, 100, accuracy: 0.001)
    }

    func testWakapiDailySummariesDecodingSupportsCompatPayload() throws {
        let json = """
        {
            "start": "2026-03-01T00:00:00Z",
            "end": "2026-04-07T23:59:59Z",
            "cumulative_total": {
                "decimal": "11.50",
                "digital": "11:30",
                "seconds": 41400,
                "text": "11 hrs 30 mins"
            },
            "daily_average": {
                "days_including_holidays": 30,
                "days_minus_holidays": 30,
                "holidays": 0,
                "seconds": 1380,
                "seconds_including_other_language": 1380,
                "text": "23 mins",
                "text_including_other_language": "23 mins"
            },
            "data": [
                {
                    "grand_total": {
                        "hours": 1,
                        "minutes": 30,
                        "text": "1 hr 30 mins",
                        "total_seconds": 5400
                    },
                    "languages": [
                        { "name": "Swift", "percent": 100, "total_seconds": 5400, "text": "1 hr 30 mins" }
                    ],
                    "range": {
                        "date": "2026-04-06T00:00:00Z",
                        "start": "2026-04-06T00:00:00Z",
                        "end": "2026-04-06T23:59:59Z",
                        "timezone": "UTC"
                    }
                }
            ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(WakapiDailySummariesResponse.self, from: json)

        XCTAssertEqual(decoded.data.count, 1)
        XCTAssertEqual(decoded.cumulativeTotal?.seconds ?? 0, 41400, accuracy: 0.001)
        XCTAssertEqual(decoded.dailyAverage?.seconds, 1380)
        XCTAssertEqual(decoded.data.first?.grandTotal?.totalSeconds ?? 0, 5400, accuracy: 0.001)
        XCTAssertEqual(decoded.data.first?.languages?.first?.displayName, "Swift")
        XCTAssertEqual(decoded.data.first?.range?.timezone, "UTC")
    }

    func testProxmoxVMCreationRequestBuildsExpectedFormParameters() {
        let request = ProxmoxVMCreationRequest(
            vmid: 321,
            name: "ubuntu-prod",
            node: "pve-01",
            diskStorage: "local-lvm",
            diskSizeGiB: 64,
            memoryMB: 8192,
            cores: 4,
            sockets: 1,
            bridge: "vmbr0",
            isoVolumeId: "local:iso/ubuntu-24.04.iso",
            osType: "l26",
            bios: "ovmf",
            machine: "q35",
            pool: "lab",
            tags: "linux,production",
            description: "Primary Ubuntu VM",
            enableGuestAgent: true,
            startAtBoot: true,
            createAsTemplate: true
        )

        let params = request.formParameters()

        XCTAssertEqual(params["vmid"], "321")
        XCTAssertEqual(params["name"], "ubuntu-prod")
        XCTAssertEqual(params["scsi0"], "local-lvm:64")
        XCTAssertEqual(params["ide2"], "local:iso/ubuntu-24.04.iso,media=cdrom")
        XCTAssertEqual(params["boot"], "order=scsi0;ide2;net0")
        XCTAssertEqual(params["net0"], "virtio,bridge=vmbr0")
        XCTAssertEqual(params["agent"], "enabled=1")
        XCTAssertEqual(params["template"], "1")
        XCTAssertEqual(params["pool"], "lab")
    }

    func testProxmoxLXCCreationRequestBuildsStaticNetworkParameters() {
        let request = ProxmoxLXCCreationRequest(
            vmid: 205,
            hostname: "debian-ct",
            node: "pve-02",
            ostemplate: "local:vztmpl/debian-12-standard.tar.zst",
            rootfsStorage: "local-lvm",
            rootfsSizeGiB: 12,
            memoryMB: 2048,
            swapMB: 512,
            cores: 2,
            bridge: "vmbr1",
            addressMode: .staticAddress,
            ipv4Address: "10.0.50.20/24",
            gateway: "10.0.50.1",
            password: "secret",
            pool: "containers",
            tags: "debian,lxc",
            description: "Debian application container",
            unprivileged: true,
            startAtBoot: false
        )

        let params = request.formParameters()

        XCTAssertEqual(params["vmid"], "205")
        XCTAssertEqual(params["hostname"], "debian-ct")
        XCTAssertEqual(params["ostemplate"], "local:vztmpl/debian-12-standard.tar.zst")
        XCTAssertEqual(params["rootfs"], "local-lvm:12")
        XCTAssertEqual(params["net0"], "name=eth0,bridge=vmbr1,ip=10.0.50.20/24,gw=10.0.50.1")
        XCTAssertEqual(params["password"], "secret")
        XCTAssertEqual(params["unprivileged"], "1")
        XCTAssertEqual(params["onboot"], "0")
    }

    func testProxmoxBackupArchiveMetadataParsesFromVolumeIdentifier() {
        let volumeId = "pbs-store:backup/vzdump-qemu-412-2026_04_10-18_20_33.vma.zst"

        let metadata = ProxmoxBackupArchiveMetadata.parse(from: volumeId)

        XCTAssertEqual(metadata?.guestType, .qemu)
        XCTAssertEqual(metadata?.vmid, 412)
        XCTAssertEqual(metadata?.archiveName, "vzdump-qemu-412-2026_04_10-18_20_33.vma.zst")
    }

    func testProxmoxVMRestoreRequestBuildsExpectedFormParameters() {
        let request = ProxmoxVMRestoreRequest(
            vmid: 901,
            archiveVolumeId: "pbs-store:backup/vzdump-qemu-412-2026_04_10-18_20_33.vma.zst",
            storage: "local-lvm",
            unique: true,
            force: false,
            pool: "lab"
        )

        let params = request.formParameters()

        XCTAssertEqual(params["vmid"], "901")
        XCTAssertEqual(params["archive"], "pbs-store:backup/vzdump-qemu-412-2026_04_10-18_20_33.vma.zst")
        XCTAssertEqual(params["storage"], "local-lvm")
        XCTAssertEqual(params["unique"], "1")
        XCTAssertNil(params["force"])
        XCTAssertEqual(params["pool"], "lab")
    }

    func testProxmoxLXCRestoreRequestBuildsExpectedFormParameters() {
        let request = ProxmoxLXCRestoreRequest(
            vmid: 902,
            archiveVolumeId: "pbs-store:backup/vzdump-lxc-221-2026_04_10-18_20_33.tar.zst",
            storage: "local-zfs",
            unique: false,
            force: true,
            pool: nil
        )

        let params = request.formParameters()

        XCTAssertEqual(params["vmid"], "902")
        XCTAssertEqual(params["ostemplate"], "pbs-store:backup/vzdump-lxc-221-2026_04_10-18_20_33.tar.zst")
        XCTAssertEqual(params["storage"], "local-zfs")
        XCTAssertEqual(params["restore"], "1")
        XCTAssertEqual(params["force"], "1")
        XCTAssertNil(params["unique"])
    }
}

extension ModelDecodingTests {
    func testAudiobookshelfAuthorizationLibrariesAndProgress() throws {
        let decoder = JSONDecoder()
        let auth = try decoder.decode(ShelfAuthorization.self, from: Data(#"{"user":{"username":"reader"}}"#.utf8))
        XCTAssertEqual(auth.user.username, "reader")
        let json = #"{"libraries":[{"id":"a","name":"Shelf","mediaType":"book"}]}"#
        let libraries = try decoder.decode(ShelfLibraries.self, from: Data(json.utf8)).libraries
        XCTAssertEqual(libraries.first?.name, "Shelf")
        XCTAssertEqual(libraries.first?.mediaType, "book")
        let me = #"{"mediaProgress":[{"isFinished":true},{"isFinished":false},{"isFinished":false}]}"#
        XCTAssertEqual(try decoder.decode(ShelfProgress.self, from: Data(me.utf8)).inProgress, 2)
        XCTAssertThrowsError(try decoder.decode(ShelfProgress.self, from: Data(#"{"mediaProgress":[{}]}"#.utf8)))
    }

    func testAudiobookshelfCountsAndRecentAreIndependent() throws {
        func page(_ json: String) throws -> ShelfPage {
            try JSONDecoder().decode(ShelfPage.self, from: Data(json.utf8))
        }
        let malformed = try page(#"{"total":42,"results":[{"media":null}]}"#)
        XCTAssertEqual(malformed.total, 42)
        XCTAssertNil(malformed.results)
        let missing = try page(#"{"total":null,"results":[]}"#)
        XCTAssertEqual(missing.results?.count, 0)
        XCTAssertNil(AudiobookshelfSummary.totalCount([malformed, missing]))
        XCTAssertNil(AudiobookshelfSummary.totalCount([nil]))
        XCTAssertEqual(AudiobookshelfSummary.totalCount([malformed, malformed]), 84)
        let libraries = [
            ShelfLibrary(id: "a", name: "Books", mediaType: "book"),
            ShelfLibrary(id: "b", name: "Shows", mediaType: "podcast")
        ]
        let pages = try [0, 1].map { offset in
            let rows = (0..<6).map { index in
                let time = 1700000000000 + index * 2 + offset
                return #"{"addedAt":\#(time),"media":{"metadata":{"title":"Title"}}}"#
            }
            return try page("{\"total\":42,\"results\":[" + rows.joined(separator: ",") + "]}")
        }
        let recent = try XCTUnwrap(ShelfRecent.merge(libraries, pages: pages))
        XCTAssertEqual(recent.count, 10)
        XCTAssertEqual(recent.first?.title, "Title")
        XCTAssertEqual(recent.first?.library, "Shows")
        XCTAssertEqual(recent.first?.addedAt, 1700000000011)
        XCTAssertEqual(recent.last?.addedAt, 1700000000002)
        XCTAssertNil(ShelfRecent.merge(libraries, pages: [pages[0], nil]))
    }
}

extension ModelDecodingTests {
    func testMealieIdentityAndAbout() throws {
        let decoder = JSONDecoder()
        let user = try decoder.decode(MealieUser.self, from: Data(#"{"username":" ","fullName":" Fixture "}"#.utf8))
        XCTAssertEqual(user.identity, "Fixture")
        XCTAssertNil(try decoder.decode(MealieUser.self, from: Data("{}".utf8)).identity)
        for json in ["{}", #"{"version":null}"#] {
            XCTAssertNil(try decoder.decode(MealieAbout.self, from: Data(json.utf8)).version)
        }
    }

    func testMealieHouseholdCounts() throws {
        let json = #"{"totalRecipes":9,"totalUsers":2,"totalCategories":3,"totalTags":4,"totalTools":0}"#
        let stats = try JSONDecoder().decode(MealieStatistics.self, from: Data(json.utf8))
        XCTAssertEqual([stats.totalRecipes, stats.totalUsers, stats.totalCategories, stats.totalTags, stats.totalTools],
                       [9, 2, 3, 4, 0])
        let invalid = json.replacingOccurrences(of: "totalUsers", with: "total_users")
        XCTAssertThrowsError(try JSONDecoder().decode(MealieStatistics.self, from: Data(invalid.utf8)))
    }

    func testMealieRecipeRecency() throws {
        let json = """
        {"page":1,"perPage":10,"total":4,"totalPages":1,"items":[
          {"name":"Unknown","dateAdded":"bad","createdAt":null},
          {"name":"Early","dateAdded":"2026-04-02","createdAt":"2026-04-02T10:00:00+02:00"},
          {"name":"Latest","dateAdded":"bad","createdAt":"2026-04-03 01:00:00.123","rating":4.5,
           "recipeCategory":[{"name":"Soup"}],"tags":[{"name":"Quick"}]},
          {"name":"Late","dateAdded":"2026-04-02T00:00:00Z","createdAt":"2026-04-02T09:00:00"}
        ]}
        """
        let recipes = try JSONDecoder().decode(MealiePage.self, from: Data(json.utf8)).recent
        XCTAssertEqual(recipes.map(\.name), ["Latest", "Late", "Early", "Unknown"])
        XCTAssertNil(recipes.first?.dateAdded)
        XCTAssertEqual(recipes.first?.category, "Soup")
        XCTAssertEqual(recipes.first?.rating, 4.5)
        XCTAssertEqual(recipes.last?.name, "Unknown")
    }

    func testMealieMealLabels() throws {
        let json = """
        [{"id":1,"title":"Title","recipe":{"name":"Ignored"}},
         {"title":" ","recipe":{"name":"Recipe"},"text":"Ignored"},
         {"recipe":null,"text":" Note "},{"title":null}]
        """
        let meals = try JSONDecoder().decode([MealieMeal].self, from: Data(json.utf8))
        XCTAssertEqual(meals.compactMap(\.label), ["Title", "Recipe", "Note"])
    }

    func testMealieEndpoint() throws {
        let url = try MealieAPIClient.endpoint(base: "https://example.invalid/root/?discard=1#fragment",
                                               path: "recipes", query: MealieAPIClient.recipeQuery)
        XCTAssertEqual(url.absoluteString,
                       "https://example.invalid/root/api/recipes?page=1&perPage=10&orderBy=created_at&orderDirection=desc")
    }

    func testGotifyListsDiscardCredentials() throws {
        let data = Data(#"[{"id":7,"name":"Fixture","token":"fake-secret","lastUsed":null,"defaultPriority":4}]"#.utf8)
        let apps = try JSONDecoder().decode([GotifyApplication].self, from: data)
        let clients = try JSONDecoder().decode([GotifyClient].self, from: data)
        XCTAssertEqual(apps.first?.defaultPriority, 4)
        XCTAssertNil(clients.first?.lastUsedDate)
        for model in [apps[0] as Any, clients[0] as Any] {
            XCTAssertFalse(Mirror(reflecting: model).children.contains { $0.label == "token" })
            XCTAssertFalse(String(reflecting: model).contains("fake-secret"))
        }
    }

    func testGotifyMessages() throws {
        let json = """
        {"messages":[
          {"id":1,"appid":7,"message":"One","date":"2026-01-01T12:00:00Z"},
          {"id":2,"appid":8,"message":"Two","date":"2026-01-01T13:00:00.000+01:00"},
          {"id":3,"appid":8,"message":"Three","date":"invalid"}
        ],"paging":{}}
        """
        let items = try JSONDecoder().decode(GotifyPage.self, from: Data(json.utf8)).messages
        let apps = [GotifyApplication(id: 7, name: "Fixture", description: nil, defaultPriority: nil)]
        XCTAssertEqual(items[0].applicationName(in: apps), "Fixture")
        XCTAssertEqual(items[1].applicationName(in: apps), "8")
        XCTAssertNotNil(items[0].sentAt)
        XCTAssertEqual(items[0].sentAt, items[1].sentAt)
        XCTAssertNil(items[2].sentAt)
    }

    func testGotifyEndpoint() throws {
        let url = try GotifyAPIClient.endpoint(base: "https://example.invalid/root/?discard=1#fragment",
                                               path: "message", query: [URLQueryItem(name: "limit", value: "25")])
        XCTAssertEqual(url.absoluteString, "https://example.invalid/root/message?limit=25")
    }
}

extension ModelDecodingTests {
    func testLinkdingReadOnlyRequests() throws {
        let cases: [(String, Int?)] = [
            ("user/profile/", nil), ("bookmarks/", 10), ("bookmarks/archived/", 1), ("tags/", 100)
        ]
        for (path, limit) in cases {
            let request = try LinkdingAPIClient.makeRequest(
                base: "https://demo.invalid/prefix/", path: path, limit: limit, token: "fixture"
            )
            let query = limit.map { "?limit=\($0)&offset=0" } ?? ""
            XCTAssertEqual(request.url?.absoluteString, "https://demo.invalid/prefix/api/" + path + query)
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Token fixture")
        }
    }

    func testLinkdingProfileAndCounts() throws {
        let decoder = JSONDecoder()
        let named = try decoder.decode(LinkdingProfile.self, from: Data(#"{"id":7,"username":"demo"}"#.utf8))
        XCTAssertEqual(named.username, "demo")
        let preferences = try decoder.decode(LinkdingProfile.self, from: Data(#"{"theme":"auto"}"#.utf8))
        XCTAssertNil(preferences.username)
        XCTAssertThrowsError(try decoder.decode(LinkdingProfile.self, from: Data("{}".utf8)))
        XCTAssertEqual(try decoder.decode(LinkdingCount.self, from: Data(#"{"count":21}"#.utf8)).count, 21)
        XCTAssertThrowsError(try decoder.decode(LinkdingCount.self, from: Data(#"{"count":-1}"#.utf8)))
    }

    func testLinkdingPages() throws {
        let json = """
        {"count":42,"next":null,"previous":null,"results":[
          {"id":1,"url":"https://one.invalid","title":" ","website_title":"Example","description":null,
           "is_archived":true,"unread":true,"shared":true,"tag_names":["demo"],
           "date_added":"2025-01-02T03:04:05.123456Z","date_modified":"2025-01-03T03:04:05Z"},
          {"id":2,"url":"https://two.invalid","website_title":null,"date_added":"unknown"}
        ]}
        """
        let page = try JSONDecoder().decode(LinkdingPage<LinkdingBookmark>.self, from: Data(json.utf8))
        XCTAssertEqual(page.count, 42)
        let first = try XCTUnwrap(page.results.first)
        XCTAssertEqual(first.title, "Example")
        XCTAssertTrue(first.archived && first.unread && first.shared)
        XCTAssertEqual(first.tags, ["demo"])
        XCTAssertNotNil(first.added)
        XCTAssertNotNil(first.modified)
        XCTAssertEqual(page.results.last?.title, "https://two.invalid")
        XCTAssertNil(page.results.last?.added)

        let tags = #"{"count":3,"results":[{"id":9,"name":"demo","date_added":null}]}"#
        let list = try JSONDecoder().decode(LinkdingPage<LinkdingTag>.self, from: Data(tags.utf8))
        XCTAssertEqual(list.results.first?.name, "demo")
        XCTAssertNil(list.results.first?.added)
    }
}

extension ModelDecodingTests {
    func testVikunjaProjectsAndDates() throws {
        let decoder = JSONDecoder()
        let projects = try decoder.decode([VikunjaProject].self, from: Data("""
        [{"id":7,"title":"Sample","is_archived":false,"extra":42}]
        """.utf8))
        XCTAssertEqual(projects.first?.isArchived, false)
        XCTAssertNil(projects.first?.description)
        let tasks = try decoder.decode([VikunjaTask].self, from: Data("""
        [{"id":1,"title":"A","due_date":"0001-01-01T00:00:00Z"},
         {"id":2,"title":"B","due_date":"2026-03-01T10:00:00.123Z","priority":5,"project_id":7}]
        """.utf8))
        XCTAssertNil(tasks[0].dueDate)
        XCTAssertEqual(tasks[0].priority, 0)
        XCTAssertNotNil(tasks[1].dueDate)
        XCTAssertEqual(tasks[1].priority, 5)
        XCTAssertEqual(tasks[1].projectId, 7)
        XCTAssertEqual(try VikunjaAPIClient.endpoint(base: "https://example.invalid/sub/", path: "projects").path,
                       "/sub/api/v1/projects")
    }

    func testVikunjaUpdatePreservesUnknownFields() throws {
        let raw = Data("""
        {"id":3,"title":"Example","done":false,"labels":[{"id":2,"color":null}],"weight":1.5,"flag":true}
        """.utf8)
        let task = try JSONDecoder().decode(VikunjaTask.self, from: raw)
        var expected = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        for done in [true, false] {
            expected["done"] = done
            let body = try JSONEncoder().encode(task.settingDone(true).settingDone(done))
            XCTAssertEqual(try JSONSerialization.jsonObject(with: body) as? NSDictionary, expected as NSDictionary)
        }
    }

    func testMinifluxProfileFeedsAndCounters() throws {
        let decoder = MinifluxAPIClient.decoder()
        let profile = try decoder.decode(MinifluxProfile.self, from: Data(#"{"id":4,"username":"reader","is_admin":true}"#.utf8))
        XCTAssertEqual(profile.isAdmin, true)
        XCTAssertEqual(profile.username, "reader")
        let feeds = try decoder.decode([MinifluxFeed].self, from: Data("""
        [{"id":3,"title":"Example","site_url":"https://example.invalid","feed_url":"https://example.invalid/rss",
          "parsing_error_count":2,"disabled":true,"category":{"id":7,"title":"News","hide_globally":true}},
         {"id":5,"title":"Other"},{"id":8,"title":"Third","category":null}]
        """.utf8))
        XCTAssertEqual(feeds.first?.siteUrl, "https://example.invalid")
        XCTAssertEqual(feeds.first?.feedUrl, "https://example.invalid/rss")
        XCTAssertEqual(feeds.first?.parsingErrorCount, 2)
        XCTAssertEqual(feeds.first?.disabled, true)
        XCTAssertEqual(feeds.first?.category?.title, "News")
        XCTAssertEqual(feeds.count, 3)
        XCTAssertTrue(feeds.dropFirst().allSatisfy { $0.category == nil })
        let counters = try decoder.decode(MinifluxCounters.self, from: Data("""
        {"reads":{"3":8,"5":2},"unreads":{"3":2,"8":4}}
        """.utf8))
        XCTAssertEqual(counters.read, 10)
        XCTAssertEqual(counters.unread, 6)
        XCTAssertEqual(counters.unreads["3"], 2)
    }

    func testMinifluxUnreadEntriesTolerateInvalidDates() throws {
        let page = try MinifluxAPIClient.decoder().decode(MinifluxEntries.self, from: Data("""
        {"total":12,"entries":[
          {"id":1,"title":"First","url":"https://example.invalid/1","status":"unread","starred":true,
           "published_at":"2026-01-01T10:00:00Z","created_at":"2026-01-01T11:00:00Z","feed":{"id":3,"title":"News"}},
          {"id":2,"title":"Second","published_at":"2026-01-01T11:00:00.000+01:00"},
          {"id":3,"title":"Broken","published_at":"invalid"},
          {"id":4,"title":"Missing","published_at":null,"feed":null},
          {"id":5,"title":"Malformed","published_at":123}]}
        """.utf8))
        XCTAssertEqual(page.total, 12)
        XCTAssertEqual(page.entries.count, 5)
        let first = try XCTUnwrap(page.entries.first)
        XCTAssertEqual(first.feed?.title, "News")
        XCTAssertEqual(first.createdAt, "2026-01-01T11:00:00Z")
        XCTAssertEqual(first.starred, true)
        XCTAssertNotNil(first.publishedAt)
        XCTAssertEqual(first.publishedAt, page.entries.dropFirst().first?.publishedAt)
        XCTAssertTrue(page.entries.dropFirst(2).allSatisfy { $0.publishedAt == nil })
    }

    func testMinifluxEndpointPreservesBasePath() throws {
        let base = "https://example.invalid/rss/sub/?old=1#fragment"
        let url = try MinifluxAPIClient.endpoint(base: base, path: "entries", query: MinifluxAPIClient.unreadQuery)
        XCTAssertEqual(url.absoluteString, "https://example.invalid/rss/sub/v1/entries?status=unread&limit=10&order=published_at&direction=desc")
        XCTAssertEqual(try MinifluxAPIClient.endpoint(base: base, path: "feeds/counters").path, "/rss/sub/v1/feeds/counters")
    }
}

extension ModelDecodingTests {
    private func navidrome(_ fields: String) throws -> NavidromeResponse {
        try NavidromeResponse(Data(#"{"subsonic-response":{"status":"ok",\#(fields)}}"#.utf8))
    }

    func testNavidromeLibraryAndOptionalSongTotal() throws {
        let response = try navidrome(#""artists":{"index":[{"artist":[{"albumCount":2}]},{"artist":[{"albumCount":"3"}]}]}"#)
        let library = try response.library()
        XCTAssertEqual(library.artists, 2)
        XCTAssertEqual(library.albums, 5)
        XCTAssertNil(response.songs())
        XCTAssertEqual(try navidrome(#""searchResult3":{"totalHits":"0"}"#).songs(), 0)
        XCTAssertNil(try navidrome(#""searchResult3":{"totalHits":-1}"#).songs())
        XCTAssertThrowsError(try navidrome(#""artists":{"index":[{"artist":[{}]}]}"#).library())
    }

    func testNavidromeEnvelopeAndPanels() throws {
        let failed = Data(#"{"subsonic-response":{"status":"failed","error":{"code":40}}}"#.utf8)
        XCTAssertThrowsError(try NavidromeResponse(failed)) { error in
            guard case APIError.unauthorized = error else { return XCTFail("Expected unauthorized") }
        }
        let response = try navidrome(#""version":"1.16.1","serverVersion":"0.55","nowPlaying":{}"#)
        XCTAssertEqual(try response.server().serverVersion, "0.55")
        XCTAssertTrue(try response.playing().isEmpty)
        XCTAssertThrowsError(try response.recent())
        let albums = try navidrome(#""albumList2":{"album":[{"name":"Example","year":2024}]}"#).recent()
        XCTAssertEqual(albums.first?.year, "2024")
    }

    func testNavidromeBackupAndEndpoint() throws {
        let instance = ServiceInstance(type: .navidrome, label: "Music", url: "https://example.org/music/",
                                       username: "listener", allowSelfSigned: false, password: "secret")
        let backup = instance.toBackupEntry(isPreferred: true)
        XCTAssertEqual(backup.type, "navidrome")
        let restored = try XCTUnwrap(backup.toServiceInstance())
        XCTAssertEqual(restored.type, .navidrome)
        XCTAssertEqual(restored.username, instance.username)
        XCTAssertEqual(restored.password, instance.password)
        let url = try NavidromeAPIClient.endpoint(base: instance.url + "?old=1#fragment", path: "ping",
                                                  query: [URLQueryItem(name: "u", value: "a+b")])
        XCTAssertEqual(url.absoluteString, "https://example.org/music/rest/ping.view?u=a%2Bb")
    }
}
