import SwiftUI

public enum ServiceType: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case portainer
    case pihole
    case adguardHome
    case technitium
    case beszel
    case healthchecks
    case linuxUpdate = "linux_update"
    case dockhand
    case dockmon
    case komodo
    case maltrail
    case uptimeKuma = "uptime_kuma"
    case craftyController = "crafty_controller"
    case unifiNetwork = "unifi_network"
    case gitea
    case nginxProxyManager
    case pangolin
    case patchmon
    case jellystat
    case plex
    case radarr
    case sonarr
    case lidarr
    case qbittorrent
    case jellyseerr
    case prowlarr
    case bazarr
    case gluetun
    case flaresolverr
    case wakapi
    case proxmox
    case unraid
    case truenas
    case homeAssistant = "home-assistant"
    case immich
    case paperless = "paperless-ngx"
    case linkding
    case audiobookshelf
    case changedetection
    case vikunja
    case miniflux
    case navidrome
    case gotify
    case mealie
    case jellyfin
    case pterodactyl
    case calagopus

    public var id: String { rawValue }

    public static func fromStoredRawValue(_ rawValue: String) -> ServiceType? {
        if let direct = ServiceType(rawValue: rawValue) {
            return direct
        }

        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let caseInsensitive = ServiceType.allCases.first(where: {
            $0.rawValue.caseInsensitiveCompare(trimmed) == .orderedSame
        }) {
            return caseInsensitive
        }

        let normalized = trimmed
            .replacingOccurrences(of: "-", with: "_")
            .lowercased()

        switch normalized {
        case "linuxupdate", "linux_update":
            return .linuxUpdate
        case "technitium", "technitium_dns", "technitiumdns":
            return .technitium
        case "dockhand":
            return .dockhand
        case "dockmon":
            return .dockmon
        case "komodo":
            return .komodo
        case "maltrail":
            return .maltrail
        case "uptimekuma", "uptime_kuma":
            return .uptimeKuma
        case "pangolin":
            return .pangolin
        case "crafty", "crafty_controller":
            return .craftyController
        case "unifi", "ubiquiti", "unifi_network", "unifinetwork":
            return .unifiNetwork
        case "proxmox", "proxmox_ve", "proxmoxve", "pve":
            return .proxmox
        case "unraid": return .unraid
        case "truenas", "truenas_scale", "truenasscale", "truenas_core", "truenascore":
            return .truenas
        case "homeassistant", "home_assistant":
            return .homeAssistant
        case "paperless", "paperless_ngx", "paperlessngx":
            return .paperless
        case "pterodactyl":
            return .pterodactyl
        case "calagopus":
            return .calagopus
        default:
            return nil
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        guard let mapped = ServiceType.fromStoredRawValue(rawValue) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown ServiceType raw value: \(rawValue)"
            )
        }
        self = mapped
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static let mediaServices: [ServiceType] = [
        .radarr,
        .sonarr,
        .lidarr,
        .qbittorrent,
        .jellyseerr,
        .prowlarr,
        .bazarr,
        .gluetun,
        .flaresolverr
    ]

    public static var homeServices: [ServiceType] {
        allCases.filter { !mediaServices.contains($0) }
    }

    public var isMediaService: Bool {
        Self.mediaServices.contains(self)
    }

    public var displayName: String {
        switch self {
        case .portainer:          return "Portainer"
        case .pihole:             return "Pi-hole"
        case .adguardHome:        return "AdGuard Home"
        case .technitium:         return "Technitium DNS"
        case .beszel:             return "Beszel"
        case .healthchecks:       return "Healthchecks"
        case .linuxUpdate:             return "Linux Update"
        case .dockhand:                return "Dockhand"
        case .dockmon:                 return "DockMon"
        case .komodo:                  return "Komodo"
        case .maltrail:                return "Maltrail"
        case .uptimeKuma:              return "Uptime Kuma"
        case .craftyController:        return "Crafty Controller"
        case .unifiNetwork:            return "Ubiquiti Network"
        case .gitea:              return "Gitea"
        case .nginxProxyManager:  return "Nginx Proxy Manager"
        case .pangolin:           return "Pangolin"
        case .patchmon:           return "PatchMon"
        case .jellystat:          return "Jellystat"
        case .plex:               return "Plex"
        case .radarr:             return "Radarr"
        case .sonarr:             return "Sonarr"
        case .lidarr:             return "Lidarr"
        case .qbittorrent:        return "qBittorrent"
        case .jellyseerr:         return "Jellyseerr"
        case .prowlarr:           return "Prowlarr"
        case .bazarr:             return "Bazarr"
        case .gluetun:            return "Gluetun"
        case .flaresolverr:       return "FlareSolverr"
        case .wakapi:             return "Wakapi"
        case .proxmox:            return "Proxmox VE"
        case .unraid:            return "Unraid"
        case .truenas:            return "TrueNAS"
        case .homeAssistant:      return "Home Assistant"
        case .immich:             return "Immich"
        case .paperless:          return "Paperless-ngx"
        case .linkding:     return "Linkding"
        case .audiobookshelf:     return "Audiobookshelf"
        case .changedetection:     return "ChangeDetection"
        case .vikunja:     return "Vikunja"
        case .miniflux:     return "Miniflux"
        case .navidrome:     return "Navidrome"
        case .gotify:     return "Gotify"
        case .mealie:     return "Mealie"
        case .jellyfin:           return "Jellyfin"
        case .pterodactyl:        return "Pterodactyl"
        case .calagopus:          return "Calagopus"
        }
    }

    func localizedDescription(using t: Translations) -> String {
        switch self {
        case .portainer:          return t.servicePortainerDesc
        case .pihole:             return t.servicePiholeDesc
        case .adguardHome:        return t.serviceAdguardDesc
        case .technitium:         return t.serviceTechnitiumDesc
        case .beszel:             return t.serviceBeszelDesc
        case .healthchecks:       return t.serviceHealthchecksDesc
        case .linuxUpdate:             return t.serviceLinuxUpdateDesc
        case .dockhand:                return t.serviceDockhandDesc
        case .dockmon:                 return t.serviceDockmonDesc
        case .komodo:                  return t.serviceKomodoDesc
        case .maltrail:                return t.serviceMaltrailDesc
        case .uptimeKuma:              return t.serviceUptimeKumaDesc
        case .craftyController:        return t.serviceCraftyControllerDesc
        case .unifiNetwork:            return t.serviceUnifiNetworkDesc
        case .gitea:              return t.serviceGiteaDesc
        case .nginxProxyManager:  return t.serviceNpmDesc
        case .pangolin:           return t.servicePangolinDesc
        case .patchmon:           return t.servicePatchmonDesc
        case .jellystat:          return t.serviceJellystatDesc
        case .plex:               return t.servicePlexDesc
        case .radarr:             return t.serviceRadarrDesc
        case .sonarr:             return t.serviceSonarrDesc
        case .lidarr:             return t.serviceLidarrDesc
        case .qbittorrent:        return t.serviceQbittorrentDesc
        case .jellyseerr:         return t.serviceJellyseerrDesc
        case .prowlarr:           return t.serviceProwlarrDesc
        case .bazarr:             return t.serviceBazarrDesc
        case .gluetun:            return t.serviceGluetunDesc
        case .flaresolverr:       return t.serviceFlaresolverrDesc
        case .wakapi:             return t.serviceWakapiDesc
        case .proxmox:            return t.serviceProxmoxDesc
        case .unraid:            return t.loginHintUnraid
        case .truenas:            return t.serviceTruenasDesc
        case .homeAssistant:      return t.serviceHomeAssistantDesc
        case .immich:             return t.serviceImmichDesc
        case .paperless:          return t.servicePaperlessDesc
        case .linkding:     return t.serviceLinkdingDesc
        case .audiobookshelf:     return t.serviceAudiobookshelfDesc
        case .changedetection:     return t.serviceChangeDetectionDesc
        case .vikunja:     return t.serviceVikunjaDesc
        case .miniflux:     return t.serviceMinifluxDesc
        case .navidrome:     return t.navidromeLibrary
        case .gotify:     return t.serviceGotifyDesc
        case .mealie:     return t.serviceMealieDesc
        case .jellyfin:           return t.serviceJellyfinDesc
        case .pterodactyl:        return t.servicePterodactylDesc
        case .calagopus:          return t.serviceCalagopusDesc
        }
    }

    @MainActor
    public var description: String {
        localizedDescription(using: Translations.current())
    }

    public var symbolName: String {
        switch self {
        case .portainer:          return "shippingbox.fill"
        case .pihole:             return "shield.fill"
        case .adguardHome:        return "shield.lefthalf.filled"
        case .technitium:         return "network.badge.shield.half.filled"
        case .beszel:             return "server.rack"
        case .healthchecks:       return "heart.text.square.fill"
        case .linuxUpdate:             return "chevron.left.forwardslash.chevron.right"
        case .dockhand:                return "shippingbox.circle.fill"
        case .dockmon:                 return "arrow.triangle.2.circlepath.circle.fill"
        case .komodo:                  return "shippingbox.fill"
        case .maltrail:                return "network.badge.shield.half.filled"
        case .uptimeKuma:              return "heart.text.square.fill"
        case .craftyController:        return "gamecontroller.fill"
        case .unifiNetwork:            return "dot.radiowaves.left.and.right"
        case .gitea:              return "arrow.triangle.branch"
        case .nginxProxyManager:  return "globe"
        case .pangolin:           return "point.3.connected.trianglepath.dotted"
        case .patchmon:           return "shippingbox.circle.fill"
        case .jellystat:          return "chart.line.uptrend.xyaxis"
        case .plex:               return "play.tv"
        case .radarr:             return "film.fill"
        case .sonarr:             return "tv.fill"
        case .lidarr:             return "music.note.list"
        case .qbittorrent:        return "arrow.down.circle.fill"
        case .jellyseerr:         return "star.fill"
        case .prowlarr:           return "magnifyingglass.circle.fill"
        case .bazarr:             return "text.bubble.fill"
        case .gluetun:            return "lock.shield.fill"
        case .flaresolverr:       return "flame.fill"
        case .wakapi:             return "timer"
        case .proxmox:            return "cpu"
        case .unraid:            return "externaldrive.connected.to.line.below.fill"
        case .truenas:            return "externaldrive.connected.to.line.below.fill"
        case .homeAssistant:      return "house.fill"
        case .immich:             return "photo.on.rectangle.angled"
        case .paperless:          return "doc.text.fill"
        case .linkding:     return "star"
        case .audiobookshelf:     return "headphones"
        case .changedetection:     return "eye"
        case .vikunja:     return "checklist"
        case .miniflux:     return "dot.radiowaves.left.and.right"
        case .navidrome:     return "music.note.list"
        case .gotify:     return "bell"
        case .mealie:     return "fork.knife"
        case .jellyfin:           return "play.rectangle.fill"
        case .pterodactyl:        return "gamecontroller.fill"
        case .calagopus:          return "bird.fill"
        }
    }

    public var iconUrl: String {
        switch self {
        case .portainer:          return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/portainer.png"
        case .pihole:             return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/pi-hole.png"
        case .adguardHome:        return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/adguard-home.png"
        case .technitium:         return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/technitium.png"
        case .beszel:             return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/beszel.png"
        case .healthchecks:       return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/healthchecks.png"
        case .linuxUpdate:             return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/linux-update-dashboard.png"
        case .dockhand:                return "https://dockhand.pro/favicon.ico"
        case .dockmon:                 return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/dockmon.png"
        case .komodo:                  return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/komodo.png"
        case .maltrail:                return "https://raw.githubusercontent.com/stamparm/maltrail/master/html/images/mlogo.png"
        case .uptimeKuma:              return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/uptime-kuma.png"
        case .craftyController:        return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/crafty-controller.png"
        case .unifiNetwork:            return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/ubiquiti-unifi.png"
        case .gitea:              return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/gitea.png"
        case .nginxProxyManager:  return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/nginx-proxy-manager.png"
        case .pangolin:           return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/pangolin.png"
        case .patchmon:           return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/patchmon.png"
        case .jellystat:          return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/jellystat.png"
        case .plex:               return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/plex.png"
        case .radarr:             return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/radarr.png"
        case .sonarr:             return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/sonarr.png"
        case .lidarr:             return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/lidarr.png"
        case .qbittorrent:        return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/qbittorrent.png"
        case .jellyseerr:         return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/jellyseerr.png"
        case .prowlarr:           return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/prowlarr.png"
        case .bazarr:             return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/bazarr.png"
        case .gluetun:            return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/gluetun.png"
        case .flaresolverr:       return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/flaresolverr.png"
        case .wakapi:             return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/wakapi.png"
        case .proxmox:            return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/proxmox.png"
        case .unraid:            return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/unraid.png"
        case .truenas:            return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/truenas-scale.png"
        case .homeAssistant:      return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/home-assistant.png"
        case .immich:             return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/immich.png"
        case .paperless:          return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/paperless-ngx.png"
        case .linkding:     return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/linkding.png"
        case .audiobookshelf:     return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/audiobookshelf.png"
        case .changedetection:     return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/changedetection.png"
        case .vikunja:     return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/vikunja.png"
        case .miniflux:     return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/miniflux.png"
        case .navidrome:     return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/navidrome.png"
        case .gotify:     return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/gotify.png"
        case .mealie:     return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/mealie.png"
        case .jellyfin:           return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/jellyfin.png"
        case .pterodactyl:        return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/pterodactyl.png"
        case .calagopus:          return "https://cdn.jsdelivr.net/gh/selfhst/icons/png/calagopus.png"
        }
    }

    public var iconCandidates: [URL] {
        if self == .truenas {
            return URL(string: "https://cdn.jsdelivr.net/gh/selfhst/icons/png/truenas-scale.png")
                .map { [$0] } ?? []
        }

        let slug: String
        switch self {
        case .portainer:          slug = "portainer"
        case .pihole:             slug = "pi-hole"
        case .adguardHome:        slug = "adguard-home"
        case .technitium:         slug = "technitium"
        case .beszel:             slug = "beszel"
        case .healthchecks:       slug = "healthchecks"
        case .linuxUpdate:             slug = "linux-update"
        case .dockhand:                slug = "dockhand"
        case .dockmon:                 slug = "dockmon"
        case .komodo:                  slug = "komodo"
        case .maltrail:                slug = "maltrail"
        case .uptimeKuma:              slug = "uptime-kuma"
        case .craftyController:        slug = "crafty-controller"
        case .unifiNetwork:            slug = "unifi"
        case .gitea:              slug = "gitea"
        case .nginxProxyManager:  slug = "nginx-proxy-manager"
        case .pangolin:           slug = "pangolin"
        case .patchmon:           slug = "patchmon"
        case .jellystat:          slug = "jellystat"
        case .plex:               slug = "plex"
        case .radarr:             slug = "radarr"
        case .sonarr:             slug = "sonarr"
        case .lidarr:             slug = "lidarr"
        case .qbittorrent:        slug = "qbittorrent"
        case .jellyseerr:         slug = "jellyseerr"
        case .prowlarr:           slug = "prowlarr"
        case .bazarr:             slug = "bazarr"
        case .gluetun:            slug = "gluetun"
        case .flaresolverr:       slug = "flaresolverr"
        case .wakapi:             slug = "wakapi"
        case .proxmox:            slug = "proxmox"
        case .unraid:            slug = "unraid"
        case .truenas:            slug = "truenas-scale"
        case .homeAssistant:      slug = "home-assistant"
        case .immich:             slug = "immich"
        case .paperless:          slug = "paperless-ngx"
        case .linkding:     slug = "linkding"
        case .audiobookshelf:     slug = "audiobookshelf"
        case .changedetection:     slug = "changedetection"
        case .vikunja:     slug = "vikunja"
        case .miniflux:     slug = "miniflux"
        case .navidrome:     slug = "navidrome"
        case .gotify:     slug = "gotify"
        case .mealie:     slug = "mealie"
        case .jellyfin:           slug = "jellyfin"
        case .pterodactyl:        slug = "pterodactyl"
        case .calagopus:          slug = "calagopus"
        }
        var orderedCandidates: [String] = []
        let primary = iconUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !primary.isEmpty {
            orderedCandidates.append(primary)
        }
        orderedCandidates.append("https://cdn.jsdelivr.net/gh/selfhst/icons/png/\(slug).png")
        orderedCandidates.append("https://raw.githubusercontent.com/selfhst/icons/main/png/\(slug).png")
        if self == .technitium {
            orderedCandidates.append("https://cdn.jsdelivr.net/gh/selfhst/icons/png/technitium-dns-server.png")
            orderedCandidates.append("https://raw.githubusercontent.com/selfhst/icons/main/png/technitium-dns-server.png")
        }
        var seen = Set<String>()
        let deduped = orderedCandidates.filter { seen.insert($0).inserted }
        return deduped.compactMap(URL.init(string:))
    }

    public var localIconAssetName: String {
        switch self {
        case .portainer:          return "service-portainer"
        case .pihole:             return "service-pi-hole"
        case .adguardHome:        return "service-adguard-home"
        case .technitium:         return "service-technitium-dns-server"
        case .beszel:             return "service-beszel"
        case .healthchecks:       return "service-healthchecks"
        case .linuxUpdate:             return "service-linux-update"
        case .dockhand:                return "service-dockhand"
        case .dockmon:                 return "service-dockmon"
        case .komodo:                  return "service-komodo"
        case .maltrail:                return "service-maltrail"
        case .uptimeKuma:              return "service-uptime-kuma"
        case .craftyController:        return "service-crafty-controller"
        case .unifiNetwork:            return "service-unifi"
        case .gitea:              return "service-gitea"
        case .nginxProxyManager:  return "service-nginx-proxy-manager"
        case .pangolin:           return "service-pangolin"
        case .patchmon:           return "service-patchmon"
        case .jellystat:          return "service-jellystat"
        case .plex:               return "service-plex"
        case .radarr:             return "service-radarr"
        case .sonarr:             return "service-sonarr"
        case .lidarr:             return "service-lidarr"
        case .qbittorrent:        return "service-qbittorrent"
        case .jellyseerr:         return "service-jellyseerr"
        case .prowlarr:           return "service-prowlarr"
        case .bazarr:             return "service-bazarr"
        case .gluetun:            return "service-gluetun"
        case .flaresolverr:       return "service-flaresolverr"
        case .wakapi:             return "service-wakapi"
        case .proxmox:            return "service-proxmox"
        case .unraid:            return "service-unraid"
        case .truenas:            return "service-truenas"
        case .homeAssistant:      return "service-home-assistant"
        case .immich:             return "service-immich"
        case .paperless:          return "service-paperless-ngx"
        case .linkding:     return "service-linkding"
        case .audiobookshelf:     return "service-audiobookshelf"
        case .changedetection:     return "service-changedetection"
        case .vikunja:     return "service-vikunja"
        case .miniflux:     return "service-miniflux"
        case .navidrome:     return "service-navidrome"
        case .gotify:     return "service-gotify"
        case .mealie:     return "service-mealie"
        case .jellyfin:           return "service-jellyfin"
        case .pterodactyl:        return "service-pterodactyl"
        case .calagopus:          return "service-calagopus"
        }
    }

    /// Brand colours as published by each project. Screens use `colors`.
    private var brandColor: (light: UInt32, dark: UInt32) {
        switch self {
        case .portainer:          return (0x13B5EA, 0x13B5EA)
        case .pihole:             return (0xCD2326, 0xCD2326)
        case .adguardHome:        return (0x34C759, 0x34C759)
        case .technitium:         return (0x2D9CDB, 0x2D9CDB)
        case .beszel:             return (0x8B5CF6, 0x8B5CF6)
        case .healthchecks:       return (0x16A34A, 0x16A34A)
        case .linuxUpdate:        return (0x14B8A6, 0x14B8A6)
        case .dockhand:           return (0x4A90A4, 0x4A90A4)
        case .dockmon:            return (0x0EA5E9, 0x0EA5E9)
        case .komodo:             return (0xC2410C, 0xF97316)
        case .maltrail:           return (0xDC2626, 0xDC2626)
        case .uptimeKuma:         return (0x15803D, 0x22C55E)
        case .craftyController:   return (0x2E86FF, 0x2E86FF)
        case .unifiNetwork:       return (0x007AFF, 0x007AFF)
        case .gitea:              return (0x609926, 0x609926)
        case .nginxProxyManager:  return (0xF15B2A, 0xF15B2A)
        case .pangolin:           return (0xFF8A3D, 0xFF8A3D)
        case .patchmon:           return (0x0EA5E9, 0x0EA5E9)
        case .jellystat:          return (0xC93DF6, 0xC93DF6)
        case .plex:               return (0xE5A00D, 0xE5A00D)
        case .radarr:             return (0xFFC230, 0xFFC230)
        case .sonarr:             return (0x89C5CF, 0x89C5CF)
        case .lidarr:             return (0x006B3E, 0x006B3E)
        case .qbittorrent:        return (0x2C86C1, 0x2C86C1)
        case .jellyseerr:         return (0x6C63FF, 0x6C63FF)
        case .prowlarr:           return (0xF97316, 0xF97316)
        case .bazarr:             return (0x2563EB, 0x2563EB)
        case .gluetun:            return (0x06B6D4, 0x06B6D4)
        case .flaresolverr:       return (0xFF4500, 0xFF4500)
        case .wakapi:             return (0x2563EB, 0x2563EB)
        case .proxmox:            return (0xB45309, 0xF59E0B)
        case .unraid:             return (0xBB420D, 0xFF895A)
        case .truenas:            return (0x0078B0, 0x0095D5)
        case .homeAssistant:      return (0x007BA6, 0x48C6F5)
        case .immich:             return (0x4250AF, 0xADCBFA)
        case .paperless:          return (0x17541F, 0x7BC47F)
        case .linkding:     return (0x5641A7, 0xB7ABFF)
        case .audiobookshelf:     return (0x874704, 0xFFC078)
        case .changedetection:     return (0x006B60, 0x94DBCC)
        case .vikunja:     return (0x1973B8, 0x83CCFF)
        case .miniflux:     return (0x37474F, 0xB0BEC5)
        case .navidrome:     return (0x167D98, 0x58CFEB)
        case .gotify:     return (0x12649A, 0x8ACBFF)
        case .mealie:     return (0x994600, 0xFFB36B)
        case .jellyfin:           return (0x00789F, 0x00A4DC)
        case .pterodactyl:        return (0x5D87FF, 0x5D87FF)
        case .calagopus:          return (0x16A34A, 0x16A34A)
        }
    }

    private static let colorSets: [ServiceType: ServiceColorSet] = Dictionary(
        uniqueKeysWithValues: allCases.map { type in
            let brand = type.brandColor
            return (type, ServiceColorSet(
                primary: .serviceAccent(light: brand.light, dark: brand.dark),
                bg: .serviceTile(light: brand.light, dark: brand.dark)
            ))
        }
    )

    public var colors: ServiceColorSet {
        Self.colorSets[self] ?? ServiceColorSet(primary: AppTheme.accent, bg: AppTheme.surfaceHigh)
    }
}

public struct ServiceColorSet: Sendable {
    /// Accent of the service, readable on a panel: icons, meters, charts and short labels.
    public let primary: Color
    /// Tile behind the service logo.
    public let bg: Color

    public init(primary: Color, bg: Color) {
        self.primary = primary
        self.bg = bg
    }
}
