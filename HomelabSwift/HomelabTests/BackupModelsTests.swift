import XCTest
@testable import Homelab

final class BackupModelsTests: XCTestCase {
    func testSettingsEnvelopeRoundTripAndOptionality() throws {
        let settings = BackupSettings(
            theme: "dark",
            language: "it",
            hiddenServices: ["plex"],
            serviceOrder: ["gitea", "pihole"]
        )
        let envelope = BackupEnvelope(
            version: BackupEnvelope.currentVersion,
            exportedAt: "2026-01-01T00:00:00Z",
            appVersion: "1.0.0",
            services: [],
            settings: settings
        )
        let decoded = try JSONDecoder().decode(BackupEnvelope.self, from: JSONEncoder().encode(envelope))
        XCTAssertEqual(decoded.version, 1)
        XCTAssertEqual(decoded.settings, settings)

        let legacy = Data(#"{"version":1,"exportedAt":"","appVersion":"1.0.0","services":[]}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(BackupEnvelope.self, from: legacy).settings)

        let future = Data(#"{"version":1,"exportedAt":"","appVersion":"9.0.0","services":[],"settings":{"theme":"dark","accent":"red"}}"#.utf8)
        XCTAssertEqual(
            try JSONDecoder().decode(BackupEnvelope.self, from: future).settings,
            BackupSettings(theme: "dark")
        )
    }

    func testSettingsServiceKeysResolveFromBothPlatforms() {
        for type in ServiceType.allCases {
            XCTAssertEqual(BackupServiceTypeMapper.settingsServiceType(from: type.rawValue), type)
        }
        // Enum names stored by Android that differ from the iOS raw values.
        let androidKeys: [String: ServiceType] = [
            "ADGUARD_HOME": .adguardHome,
            "NGINX_PROXY_MANAGER": .nginxProxyManager,
            "LINUX_UPDATE": .linuxUpdate,
            "UPTIME_KUMA": .uptimeKuma,
            "CRAFTY_CONTROLLER": .craftyController,
            "UNIFI_NETWORK": .unifiNetwork,
            "HOME_ASSISTANT": .homeAssistant,
            "PAPERLESS": .paperless
        ]
        for (key, type) in androidKeys {
            XCTAssertEqual(BackupServiceTypeMapper.settingsServiceType(from: key), type)
        }
        XCTAssertNil(BackupServiceTypeMapper.settingsServiceType(from: "readarr"))
    }

    @MainActor
    func testSettingsStoreAppliesBackupSettings() {
        let store = SettingsStore()
        let original = store.backupSettings
        defer { store.applyBackupSettings(original) }

        store.applyBackupSettings(BackupSettings(
            theme: "dark",
            language: "de",
            hiddenServices: ["PLEX", "readarr"],
            serviceOrder: ["GITEA", "ADGUARD_HOME"]
        ))
        XCTAssertEqual(store.theme, .dark)
        XCTAssertEqual(store.language, .de)
        XCTAssertEqual(store.hiddenServices, ["plex"])
        XCTAssertEqual(Array(store.serviceOrder.prefix(2)), [.gitea, .adguardHome])
        XCTAssertEqual(Set(store.serviceOrder), Set(ServiceType.allCases))

        let applied = store.backupSettings
        store.applyBackupSettings(BackupSettings())
        store.applyBackupSettings(BackupSettings(theme: "sepia", language: "xx"))
        XCTAssertEqual(store.backupSettings, applied)
    }
    func testBackupMapperRoundTripCoversEverySupportedService() {
        ServiceType.allCases.forEach { type in
            let key = BackupServiceTypeMapper.backupKey(for: type)
            XCTAssertEqual(
                BackupServiceTypeMapper.serviceType(from: key),
                type,
                "Missing backup round-trip for \(type.rawValue)"
            )
        }
    }

    func testPangolinBackupMapperRoundTrip() {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .pangolin), "pangolin")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "pangolin"), .pangolin)

        let entry = BackupServiceEntry(
            type: "pangolin",
            label: "Pangolin Edge",
            url: "https://pangolin.local",
            token: nil,
            username: nil,
            apiKey: "pangolin-key",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://pangolin.example.com",
            allowSelfSigned: false,
            password: nil,
            isPreferred: true
        )

        let instance = entry.toServiceInstance()
        XCTAssertEqual(instance?.type, .pangolin)
        XCTAssertEqual(instance?.apiKey, "pangolin-key")
        XCTAssertEqual(instance?.fallbackUrl, "https://pangolin.example.com")
    }

    func testTrueNASBackupMapperAliases() {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .truenas), "truenas")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "truenas"), .truenas)
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "truenas_scale"), .truenas)
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "truenas-scale"), .truenas)
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "truenas_core"), .truenas)
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "truenas-core"), .truenas)
    }

    func testHomeAssistantBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .homeAssistant), "home-assistant")
        for alias in ["home-assistant", "home_assistant", "homeassistant"] {
            XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: alias), .homeAssistant)
            XCTAssertEqual(ServiceType.fromStoredRawValue(alias), .homeAssistant)
        }

        let entry = BackupServiceEntry(
            type: "home-assistant",
            label: "Home Assistant",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-token",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .homeAssistant)
        XCTAssertEqual(instance.apiKey, "test-token")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
    }

    func testImmichBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .immich), "immich")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "immich"), .immich)
        XCTAssertEqual(ServiceType.fromStoredRawValue("IMMICH"), .immich)

        let entry = BackupServiceEntry(
            type: "immich",
            label: "Immich",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-key",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .immich)
        XCTAssertEqual(instance.apiKey, "test-key")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
    }

    func testPaperlessBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .paperless), "paperless-ngx")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "paperless-ngx"), .paperless)
        // Android writes "paperless".
        for key in ["paperless", "paperless_ngx", "paperlessngx", "PAPERLESS"] {
            XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: key), .paperless)
            XCTAssertEqual(ServiceType.fromStoredRawValue(key), .paperless)
        }

        let entry = BackupServiceEntry(
            type: "paperless-ngx",
            label: "Paperless-ngx",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-token",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .paperless)
        XCTAssertEqual(instance.apiKey, "test-token")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
    }

    func testJellyfinBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .jellyfin), "jellyfin")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "jellyfin"), .jellyfin)
        XCTAssertEqual(ServiceType.fromStoredRawValue("JELLYFIN"), .jellyfin)
        // Jellystat stays a separate service.
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "jellystat"), .jellystat)

        let entry = BackupServiceEntry(
            type: "jellyfin",
            label: "Jellyfin",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-key",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .jellyfin)
        XCTAssertEqual(instance.apiKey, "test-key")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
    }

    func testLinkdingBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .linkding), "linkding")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "linkding"), .linkding)
        XCTAssertEqual(ServiceType.fromStoredRawValue("LINKDING"), .linkding)

        let entry = BackupServiceEntry(
            type: "linkding",
            label: "Linkding",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-key",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .linkding)
        XCTAssertEqual(instance.apiKey, "test-key")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
        let restored = instance.toBackupEntry(isPreferred: true)
        XCTAssertEqual(restored.type, "linkding")
        XCTAssertEqual(restored.apiKey, "test-key")
    }

    func testAudiobookshelfBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .audiobookshelf), "audiobookshelf")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "audiobookshelf"), .audiobookshelf)
        XCTAssertEqual(ServiceType.fromStoredRawValue("AUDIOBOOKSHELF"), .audiobookshelf)

        let entry = BackupServiceEntry(
            type: "audiobookshelf",
            label: "Audiobookshelf",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-key",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .audiobookshelf)
        XCTAssertEqual(instance.apiKey, "test-key")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
        let restored = instance.toBackupEntry(isPreferred: true)
        XCTAssertEqual(restored.type, "audiobookshelf")
        XCTAssertEqual(restored.apiKey, "test-key")
    }

    func testVikunjaBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .vikunja), "vikunja")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "vikunja"), .vikunja)
        XCTAssertEqual(ServiceType.fromStoredRawValue("VIKUNJA"), .vikunja)

        let entry = BackupServiceEntry(
            type: "vikunja",
            label: "Vikunja",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-key",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .vikunja)
        XCTAssertEqual(instance.apiKey, "test-key")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
        let restored = instance.toBackupEntry(isPreferred: true)
        XCTAssertEqual(restored.type, "vikunja")
        XCTAssertEqual(restored.apiKey, "test-key")
    }

    func testMinifluxBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .miniflux), "miniflux")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "miniflux"), .miniflux)
        XCTAssertEqual(ServiceType.fromStoredRawValue("MINIFLUX"), .miniflux)

        let entry = BackupServiceEntry(
            type: "miniflux",
            label: "Miniflux",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-key",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .miniflux)
        XCTAssertEqual(instance.apiKey, "test-key")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
        let restored = instance.toBackupEntry(isPreferred: true)
        XCTAssertEqual(restored.type, "miniflux")
        XCTAssertEqual(restored.apiKey, "test-key")
    }

    func testGotifyBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .gotify), "gotify")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "gotify"), .gotify)
        XCTAssertEqual(ServiceType.fromStoredRawValue("GOTIFY"), .gotify)

        let entry = BackupServiceEntry(
            type: "gotify",
            label: "Gotify",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-key",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .gotify)
        XCTAssertEqual(instance.apiKey, "test-key")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
        let restored = instance.toBackupEntry(isPreferred: true)
        XCTAssertEqual(restored.type, "gotify")
        XCTAssertEqual(restored.apiKey, "test-key")
    }

    func testMealieBackupRoundTrip() throws {
        XCTAssertEqual(BackupServiceTypeMapper.backupKey(for: .mealie), "mealie")
        XCTAssertEqual(BackupServiceTypeMapper.serviceType(from: "mealie"), .mealie)
        XCTAssertEqual(ServiceType.fromStoredRawValue("MEALIE"), .mealie)

        let entry = BackupServiceEntry(
            type: "mealie",
            label: "Mealie",
            url: "https://primary.invalid/prefix",
            token: nil,
            username: nil,
            apiKey: "test-key",
            piholePassword: nil,
            piholeAuthMode: nil,
            proxmoxAuthMode: nil,
            proxmoxRealm: nil,
            unifiAuthMode: nil,
            fallbackUrl: "https://fallback.invalid/prefix",
            allowSelfSigned: true,
            password: nil,
            isPreferred: true
        )
        let instance = try XCTUnwrap(entry.toServiceInstance())
        XCTAssertEqual(instance.type, .mealie)
        XCTAssertEqual(instance.apiKey, "test-key")
        XCTAssertEqual(instance.fallbackUrl, "https://fallback.invalid/prefix")
        XCTAssertEqual(instance.allowSelfSigned, true)
        let restored = instance.toBackupEntry(isPreferred: true)
        XCTAssertEqual(restored.type, "mealie")
        XCTAssertEqual(restored.apiKey, "test-key")
    }
}
