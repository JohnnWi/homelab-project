import Foundation
import Observation
import Darwin

private final class ServiceClientManager {
    private var portainerClients: [UUID: PortainerAPIClient] = [:]
    private var piholeClients: [UUID: PiHoleAPIClient] = [:]
    private var adguardClients: [UUID: AdGuardHomeAPIClient] = [:]
    private var technitiumClients: [UUID: TechnitiumAPIClient] = [:]
    private var beszelClients: [UUID: BeszelAPIClient] = [:]
    private var healthchecksClients: [UUID: HealthchecksAPIClient] = [:]
    private var linuxUpdateClients: [UUID: LinuxUpdateAPIClient] = [:]
    private var dockhandClients: [UUID: DockhandAPIClient] = [:]
    private var dockmonClients: [UUID: DockmonAPIClient] = [:]
    private var komodoClients: [UUID: KomodoAPIClient] = [:]
    private var maltrailClients: [UUID: MaltrailAPIClient] = [:]
    private var uptimeKumaClients: [UUID: UptimeKumaAPIClient] = [:]
    private var craftyClients: [UUID: CraftyAPIClient] = [:]
    private var unifiClients: [UUID: UniFiAPIClient] = [:]
    private var giteaClients: [UUID: GiteaAPIClient] = [:]
    private var npmClients: [UUID: NginxProxyManagerAPIClient] = [:]
    private var pangolinClients: [UUID: PangolinAPIClient] = [:]
    private var patchmonClients: [UUID: PatchmonAPIClient] = [:]
    private var jellystatClients: [UUID: JellystatAPIClient] = [:]
    private var plexClients: [UUID: PlexAPIClient] = [:]
    private var qbittorrentClients: [UUID: QbittorrentAPIClient] = [:]
    private var radarrClients: [UUID: RadarrAPIClient] = [:]
    private var sonarrClients: [UUID: SonarrAPIClient] = [:]
    private var lidarrClients: [UUID: LidarrAPIClient] = [:]
    private var genericClients: [UUID: GenericAPIClient] = [:]
    private var wakapiClients: [UUID: WakapiAPIClient] = [:]
    private var proxmoxClients: [UUID: ProxmoxAPIClient] = [:]
    private var unraidClients: [UUID: UnraidAPIClient] = [:]
    private var truenasClients: [UUID: TrueNASAPIClient] = [:]
    private var homeAssistantClients: [UUID: HomeAssistantAPIClient] = [:]
    private var immichClients: [UUID: ImmichAPIClient] = [:]
    private var paperlessClients: [UUID: PaperlessAPIClient] = [:]
    private var linkdingClients: [UUID: LinkdingAPIClient] = [:]
    private var audiobookshelfClients: [UUID: AudiobookshelfAPIClient] = [:]
    private var changedetectionClients: [UUID: ChangeDetectionAPIClient] = [:]
    private var vikunjaClients: [UUID: VikunjaAPIClient] = [:]
    private var minifluxClients: [UUID: MinifluxAPIClient] = [:]
    private var navidromeClients: [UUID: NavidromeAPIClient] = [:]
    private var gotifyClients: [UUID: GotifyAPIClient] = [:]
    private var mealieClients: [UUID: MealieAPIClient] = [:]
    private var jellyfinClients: [UUID: JellyfinAPIClient] = [:]
    private var pterodactylClients: [UUID: PterodactylAPIClient] = [:]
    private var calagopusClients: [UUID: CalagopusAPIClient] = [:]

    func portainerClient(id: UUID) -> PortainerAPIClient {
        if let client = portainerClients[id] {
            return client
        }
        let client = PortainerAPIClient(instanceId: id)
        portainerClients[id] = client
        return client
    }

    func piholeClient(id: UUID) -> PiHoleAPIClient {
        if let client = piholeClients[id] {
            return client
        }
        let client = PiHoleAPIClient(instanceId: id)
        piholeClients[id] = client
        return client
    }

    func adguardClient(id: UUID) -> AdGuardHomeAPIClient {
        if let client = adguardClients[id] {
            return client
        }
        let client = AdGuardHomeAPIClient(instanceId: id)
        adguardClients[id] = client
        return client
    }

    func technitiumClient(id: UUID) -> TechnitiumAPIClient {
        if let client = technitiumClients[id] {
            return client
        }
        let client = TechnitiumAPIClient(instanceId: id)
        technitiumClients[id] = client
        return client
    }

    func beszelClient(id: UUID) -> BeszelAPIClient {
        if let client = beszelClients[id] {
            return client
        }
        let client = BeszelAPIClient(instanceId: id)
        beszelClients[id] = client
        return client
    }

    func healthchecksClient(id: UUID) -> HealthchecksAPIClient {
        if let client = healthchecksClients[id] {
            return client
        }
        let client = HealthchecksAPIClient(instanceId: id)
        healthchecksClients[id] = client
        return client
    }

    func linuxUpdateClient(id: UUID) -> LinuxUpdateAPIClient {
        if let client = linuxUpdateClients[id] {
            return client
        }
        let client = LinuxUpdateAPIClient(instanceId: id)
        linuxUpdateClients[id] = client
        return client
    }

    func dockhandClient(id: UUID) -> DockhandAPIClient {
        if let client = dockhandClients[id] {
            return client
        }
        let client = DockhandAPIClient(instanceId: id)
        dockhandClients[id] = client
        return client
    }

    func dockmonClient(id: UUID) -> DockmonAPIClient {
        if let client = dockmonClients[id] {
            return client
        }
        let client = DockmonAPIClient(instanceId: id)
        dockmonClients[id] = client
        return client
    }

    func komodoClient(id: UUID) -> KomodoAPIClient {
        if let client = komodoClients[id] {
            return client
        }
        let client = KomodoAPIClient(instanceId: id)
        komodoClients[id] = client
        return client
    }

    func maltrailClient(id: UUID) -> MaltrailAPIClient {
        if let client = maltrailClients[id] {
            return client
        }
        let client = MaltrailAPIClient(instanceId: id)
        maltrailClients[id] = client
        return client
    }

    func uptimeKumaClient(id: UUID) -> UptimeKumaAPIClient {
        if let client = uptimeKumaClients[id] {
            return client
        }
        let client = UptimeKumaAPIClient(instanceId: id)
        uptimeKumaClients[id] = client
        return client
    }

    func craftyClient(id: UUID) -> CraftyAPIClient {
        if let client = craftyClients[id] {
            return client
        }
        let client = CraftyAPIClient(instanceId: id)
        craftyClients[id] = client
        return client
    }

    func unifiClient(id: UUID) -> UniFiAPIClient {
        if let client = unifiClients[id] {
            return client
        }
        let client = UniFiAPIClient(instanceId: id)
        unifiClients[id] = client
        return client
    }

    func giteaClient(id: UUID) -> GiteaAPIClient {
        if let client = giteaClients[id] {
            return client
        }
        let client = GiteaAPIClient(instanceId: id)
        giteaClients[id] = client
        return client
    }

    func npmClient(id: UUID) -> NginxProxyManagerAPIClient {
        if let client = npmClients[id] {
            return client
        }
        let client = NginxProxyManagerAPIClient(instanceId: id)
        npmClients[id] = client
        return client
    }

    func pangolinClient(id: UUID) -> PangolinAPIClient {
        if let client = pangolinClients[id] {
            return client
        }
        let client = PangolinAPIClient(instanceId: id)
        pangolinClients[id] = client
        return client
    }

    func patchmonClient(id: UUID) -> PatchmonAPIClient {
        if let client = patchmonClients[id] {
            return client
        }
        let client = PatchmonAPIClient(instanceId: id)
        patchmonClients[id] = client
        return client
    }

    func jellystatClient(id: UUID) -> JellystatAPIClient {
        if let client = jellystatClients[id] {
            return client
        }
        let client = JellystatAPIClient(instanceId: id)
        jellystatClients[id] = client
        return client
    }

    func plexClient(id: UUID) -> PlexAPIClient {
        if let client = plexClients[id] {
            return client
        }
        let client = PlexAPIClient(instanceId: id)
        plexClients[id] = client
        return client
    }

    func qbittorrentClient(id: UUID) -> QbittorrentAPIClient {
        if let client = qbittorrentClients[id] {
            return client
        }
        let client = QbittorrentAPIClient(instanceId: id)
        qbittorrentClients[id] = client
        return client
    }

    func radarrClient(id: UUID) -> RadarrAPIClient {
        if let client = radarrClients[id] {
            return client
        }
        let client = RadarrAPIClient(instanceId: id)
        radarrClients[id] = client
        return client
    }

    func sonarrClient(id: UUID) -> SonarrAPIClient {
        if let client = sonarrClients[id] {
            return client
        }
        let client = SonarrAPIClient(instanceId: id)
        sonarrClients[id] = client
        return client
    }
    
    func lidarrClient(id: UUID) -> LidarrAPIClient {
        if let client = lidarrClients[id] {
            return client
        }
        let client = LidarrAPIClient(instanceId: id)
        lidarrClients[id] = client
        return client
    }
    func wakapiClient(id: UUID) -> WakapiAPIClient {
        if let client = wakapiClients[id] {
            return client
        }
        let client = WakapiAPIClient(instanceId: id)
        wakapiClients[id] = client
        return client
    }

    func proxmoxClient(id: UUID) -> ProxmoxAPIClient {
        if let client = proxmoxClients[id] {
            return client
        }
        let client = ProxmoxAPIClient(instanceId: id)
        proxmoxClients[id] = client
        return client
    }

    func unraidClient(id: UUID) -> UnraidAPIClient {
        if let client = unraidClients[id] {
            return client
        }
        let client = UnraidAPIClient(instanceId: id)
        unraidClients[id] = client
        return client
    }

    func truenasClient(id: UUID) -> TrueNASAPIClient {
        if let client = truenasClients[id] {
            return client
        }
        let client = TrueNASAPIClient(instanceId: id)
        truenasClients[id] = client
        return client
    }

    func homeAssistantClient(id: UUID) -> HomeAssistantAPIClient {
        if let client = homeAssistantClients[id] {
            return client
        }
        let client = HomeAssistantAPIClient(instanceId: id)
        homeAssistantClients[id] = client
        return client
    }

    func immichClient(id: UUID) -> ImmichAPIClient {
        if let client = immichClients[id] {
            return client
        }
        let client = ImmichAPIClient(instanceId: id)
        immichClients[id] = client
        return client
    }

    func paperlessClient(id: UUID) -> PaperlessAPIClient {
        if let client = paperlessClients[id] {
            return client
        }
        let client = PaperlessAPIClient(instanceId: id)
        paperlessClients[id] = client
        return client
    }

    func linkdingClient(id: UUID) -> LinkdingAPIClient {
        if let client = linkdingClients[id] {
            return client
        }
        let client = LinkdingAPIClient(instanceId: id)
        linkdingClients[id] = client
        return client
    }

    func audiobookshelfClient(id: UUID) -> AudiobookshelfAPIClient {
        if let client = audiobookshelfClients[id] {
            return client
        }
        let client = AudiobookshelfAPIClient(instanceId: id)
        audiobookshelfClients[id] = client
        return client
    }

    func changedetectionClient(id: UUID) -> ChangeDetectionAPIClient {
        if let client = changedetectionClients[id] {
            return client
        }
        let client = ChangeDetectionAPIClient(instanceId: id)
        changedetectionClients[id] = client
        return client
    }

    func vikunjaClient(id: UUID) -> VikunjaAPIClient {
        if let client = vikunjaClients[id] {
            return client
        }
        let client = VikunjaAPIClient(instanceId: id)
        vikunjaClients[id] = client
        return client
    }

    func minifluxClient(id: UUID) -> MinifluxAPIClient {
        if let client = minifluxClients[id] {
            return client
        }
        let client = MinifluxAPIClient(instanceId: id)
        minifluxClients[id] = client
        return client
    }

    func navidromeClient(id: UUID) -> NavidromeAPIClient {
        if let client = navidromeClients[id] {
            return client
        }
        let client = NavidromeAPIClient(instanceId: id)
        navidromeClients[id] = client
        return client
    }

    func gotifyClient(id: UUID) -> GotifyAPIClient {
        if let client = gotifyClients[id] {
            return client
        }
        let client = GotifyAPIClient(instanceId: id)
        gotifyClients[id] = client
        return client
    }

    func mealieClient(id: UUID) -> MealieAPIClient {
        if let client = mealieClients[id] {
            return client
        }
        let client = MealieAPIClient(instanceId: id)
        mealieClients[id] = client
        return client
    }

    func jellyfinClient(id: UUID) -> JellyfinAPIClient {
        if let client = jellyfinClients[id] {
            return client
        }
        let client = JellyfinAPIClient(instanceId: id)
        jellyfinClients[id] = client
        return client
    }

    func pterodactylClient(id: UUID) -> PterodactylAPIClient {
        if let client = pterodactylClients[id] {
            return client
        }
        let client = PterodactylAPIClient(instanceId: id)
        pterodactylClients[id] = client
        return client
    }

    func calagopusClient(id: UUID) -> CalagopusAPIClient {
        if let client = calagopusClients[id] {
            return client
        }
        let client = CalagopusAPIClient(instanceId: id)
        calagopusClients[id] = client
        return client
    }

    func genericClient(id: UUID, type: ServiceType) -> GenericAPIClient {
        if let client = genericClients[id] {
            return client
        }
        let client = GenericAPIClient(serviceType: type, instanceId: id)
        genericClients[id] = client
        return client
    }

    func removeClient(id: UUID, type: ServiceType) {
        switch type {
        case .portainer:
            portainerClients.removeValue(forKey: id)
        case .pihole:
            piholeClients.removeValue(forKey: id)
        case .adguardHome:
            adguardClients.removeValue(forKey: id)
        case .technitium:
            technitiumClients.removeValue(forKey: id)
        case .beszel:
            beszelClients.removeValue(forKey: id)
        case .healthchecks:
            healthchecksClients.removeValue(forKey: id)
        case .linuxUpdate:
            linuxUpdateClients.removeValue(forKey: id)
        case .dockhand:
            dockhandClients.removeValue(forKey: id)
        case .dockmon:
            dockmonClients.removeValue(forKey: id)
        case .komodo:
            komodoClients.removeValue(forKey: id)
        case .maltrail:
            maltrailClients.removeValue(forKey: id)
        case .uptimeKuma:
            uptimeKumaClients.removeValue(forKey: id)
        case .craftyController:
            craftyClients.removeValue(forKey: id)
        case .unifiNetwork:
            unifiClients.removeValue(forKey: id)
        case .gitea:
            giteaClients.removeValue(forKey: id)
        case .nginxProxyManager:
            npmClients.removeValue(forKey: id)
        case .pangolin:
            pangolinClients.removeValue(forKey: id)
        case .patchmon:
            patchmonClients.removeValue(forKey: id)
        case .jellystat:
            jellystatClients.removeValue(forKey: id)
        case .plex:
            plexClients.removeValue(forKey: id)
        case .qbittorrent:
            qbittorrentClients.removeValue(forKey: id)
        case .radarr:
            radarrClients.removeValue(forKey: id)
        case .sonarr:
            sonarrClients.removeValue(forKey: id)
        case .lidarr:
            lidarrClients.removeValue(forKey: id)
        case .wakapi:
            wakapiClients.removeValue(forKey: id)
        case .proxmox:
            proxmoxClients.removeValue(forKey: id)
        case .unraid:
            unraidClients.removeValue(forKey: id)
        case .truenas:
            truenasClients.removeValue(forKey: id)
        case .homeAssistant:
            homeAssistantClients.removeValue(forKey: id)
        case .immich:
            immichClients.removeValue(forKey: id)
        case .paperless:
            paperlessClients.removeValue(forKey: id)
        case .linkding:
            linkdingClients.removeValue(forKey: id)
        case .audiobookshelf:
            audiobookshelfClients.removeValue(forKey: id)
        case .changedetection:
            changedetectionClients.removeValue(forKey: id)
        case .vikunja:
            vikunjaClients.removeValue(forKey: id)
        case .miniflux:
            minifluxClients.removeValue(forKey: id)
        case .navidrome:
            navidromeClients.removeValue(forKey: id)
        case .gotify:
            gotifyClients.removeValue(forKey: id)
        case .mealie:
            mealieClients.removeValue(forKey: id)
        case .jellyfin:
            jellyfinClients.removeValue(forKey: id)
        case .pterodactyl:
            pterodactylClients.removeValue(forKey: id)
        case .calagopus:
            calagopusClients.removeValue(forKey: id)
        case .jellyseerr, .prowlarr, .bazarr, .gluetun, .flaresolverr:
            genericClients.removeValue(forKey: id)
        }
    }

    /// Removes all clients whose instance IDs are no longer present in the store.
    /// Call this after deleting instances or rebuilding the service list.
    func purgeUnknownClients(knownInstanceIds: Set<UUID>) {
        portainerClients = portainerClients.filter { knownInstanceIds.contains($0.key) }
        piholeClients = piholeClients.filter { knownInstanceIds.contains($0.key) }
        adguardClients = adguardClients.filter { knownInstanceIds.contains($0.key) }
        technitiumClients = technitiumClients.filter { knownInstanceIds.contains($0.key) }
        beszelClients = beszelClients.filter { knownInstanceIds.contains($0.key) }
        healthchecksClients = healthchecksClients.filter { knownInstanceIds.contains($0.key) }
        linuxUpdateClients = linuxUpdateClients.filter { knownInstanceIds.contains($0.key) }
        dockhandClients = dockhandClients.filter { knownInstanceIds.contains($0.key) }
        dockmonClients = dockmonClients.filter { knownInstanceIds.contains($0.key) }
        komodoClients = komodoClients.filter { knownInstanceIds.contains($0.key) }
        maltrailClients = maltrailClients.filter { knownInstanceIds.contains($0.key) }
        uptimeKumaClients = uptimeKumaClients.filter { knownInstanceIds.contains($0.key) }
        craftyClients = craftyClients.filter { knownInstanceIds.contains($0.key) }
        unifiClients = unifiClients.filter { knownInstanceIds.contains($0.key) }
        giteaClients = giteaClients.filter { knownInstanceIds.contains($0.key) }
        npmClients = npmClients.filter { knownInstanceIds.contains($0.key) }
        pangolinClients = pangolinClients.filter { knownInstanceIds.contains($0.key) }
        patchmonClients = patchmonClients.filter { knownInstanceIds.contains($0.key) }
        jellystatClients = jellystatClients.filter { knownInstanceIds.contains($0.key) }
        plexClients = plexClients.filter { knownInstanceIds.contains($0.key) }
        qbittorrentClients = qbittorrentClients.filter { knownInstanceIds.contains($0.key) }
        radarrClients = radarrClients.filter { knownInstanceIds.contains($0.key) }
        sonarrClients = sonarrClients.filter { knownInstanceIds.contains($0.key) }
        lidarrClients = lidarrClients.filter { knownInstanceIds.contains($0.key) }
        wakapiClients = wakapiClients.filter { knownInstanceIds.contains($0.key) }
        proxmoxClients = proxmoxClients.filter { knownInstanceIds.contains($0.key) }
        unraidClients = unraidClients.filter { knownInstanceIds.contains($0.key) }
        truenasClients = truenasClients.filter { knownInstanceIds.contains($0.key) }
        homeAssistantClients = homeAssistantClients.filter { knownInstanceIds.contains($0.key) }
        immichClients = immichClients.filter { knownInstanceIds.contains($0.key) }
        paperlessClients = paperlessClients.filter { knownInstanceIds.contains($0.key) }
        linkdingClients = linkdingClients.filter { knownInstanceIds.contains($0.key) }
        audiobookshelfClients = audiobookshelfClients.filter { knownInstanceIds.contains($0.key) }
        changedetectionClients = changedetectionClients.filter { knownInstanceIds.contains($0.key) }
        vikunjaClients = vikunjaClients.filter { knownInstanceIds.contains($0.key) }
        minifluxClients = minifluxClients.filter { knownInstanceIds.contains($0.key) }
        navidromeClients = navidromeClients.filter { knownInstanceIds.contains($0.key) }
        gotifyClients = gotifyClients.filter { knownInstanceIds.contains($0.key) }
        mealieClients = mealieClients.filter { knownInstanceIds.contains($0.key) }
        jellyfinClients = jellyfinClients.filter { knownInstanceIds.contains($0.key) }
        pterodactylClients = pterodactylClients.filter { knownInstanceIds.contains($0.key) }
        calagopusClients = calagopusClients.filter { knownInstanceIds.contains($0.key) }
        genericClients = genericClients.filter { knownInstanceIds.contains($0.key) }
    }
}

@Observable
@MainActor
final class ServicesStore {

    private(set) var instancesById: [UUID: ServiceInstance] = [:]
    private(set) var preferredInstanceIdByType: [ServiceType: UUID] = [:]
    private(set) var loadError: Error?
    private(set) var isReady: Bool = false
    private(set) var reachabilityByInstanceId: [UUID: Bool?] = [:]
    private(set) var pingingByInstanceId: [UUID: Bool] = [:]
    private(set) var isTailscaleConnected: Bool = false

    private var lastReachabilityCheck: Date?
    private var healthCheckTask: Task<Void, Never>?
    private let clientManager = ServiceClientManager()

    var connectedCount: Int { instancesById.count }
    var allInstances: [ServiceInstance] {
        instancesById.values.sorted { lhs, rhs in
            if lhs.type != rhs.type {
                return lhs.type.rawValue < rhs.type.rawValue
            }
            if lhs.displayLabel != rhs.displayLabel {
                return lhs.displayLabel.localizedCaseInsensitiveCompare(rhs.displayLabel) == .orderedAscending
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    init() {
        NotificationCenter.default.addObserver(
            forName: .serviceUnauthorized,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let instanceId = notification.userInfo?["instanceId"] as? UUID else { return }
            Task { @MainActor in
                await self?.handleUnauthorized(instanceId: instanceId)
            }
        }
    }

    func initialize() async {
        let state: ServiceStateV2
        do {
            state = try KeychainService.loadServiceState()
            loadError = nil
        } catch {
            loadError = error
            isReady = true
            NSLog("Cannot decode saved service state. Service changes are blocked.")
            return
        }
        var didNormalize = false
        let normalizedInstances = state.instances.map { instance in
            let normalized = normalizedInstance(instance)
            if normalized != instance { didNormalize = true }
            return normalized
        }
        instancesById = Dictionary(uniqueKeysWithValues: normalizedInstances.map { ($0.id, $0) })
        preferredInstanceIdByType = state.preferredInstanceIdByType

        repairAllPreferredInstances()

        if didNormalize {
            persistState()
        }

        for instance in allInstances {
            await configureClient(for: instance, refreshPiHoleAuth: true)
            reachabilityByInstanceId[instance.id] = nil
        }

        isReady = true

        Task {
            await checkAllReachability()
            await checkTailscale()
        }

        startPeriodicHealthChecks()
    }

    func instances(for type: ServiceType) -> [ServiceInstance] {
        allInstances.filter { $0.type == type }
    }

    func instance(id: UUID) -> ServiceInstance? {
        instancesById[id]
    }

    func hasInstances(for type: ServiceType) -> Bool {
        !instances(for: type).isEmpty
    }

    func isConnected(_ type: ServiceType) -> Bool {
        hasInstances(for: type)
    }

    func preferredInstance(for type: ServiceType) -> ServiceInstance? {
        if let preferredId = preferredInstanceIdByType[type],
           let preferred = instancesById[preferredId],
           preferred.type == type {
            return preferred
        }

        let fallback = instances(for: type).first
        if preferredInstanceIdByType[type] != fallback?.id {
            preferredInstanceIdByType[type] = fallback?.id
            persistState()
        }
        return fallback
    }

    func preferredReachability(for type: ServiceType) -> Bool? {
        guard let instance = preferredInstance(for: type) else { return nil }
        return reachability(for: instance.id)
    }

    func isReachable(_ type: ServiceType) -> Bool? {
        preferredReachability(for: type)
    }

    func preferredPinging(for type: ServiceType) -> Bool {
        guard let instance = preferredInstance(for: type) else { return false }
        return isPinging(instanceId: instance.id)
    }

    func isPinging(_ type: ServiceType) -> Bool {
        preferredPinging(for: type)
    }

    func connection(for type: ServiceType) -> ServiceInstance? {
        preferredInstance(for: type)
    }

    func reachability(for instanceId: UUID) -> Bool? {
        guard instancesById[instanceId] != nil else { return nil }
        return reachabilityByInstanceId[instanceId] ?? nil
    }

    func isPinging(instanceId: UUID) -> Bool {
        pingingByInstanceId[instanceId] ?? false
    }

    func markInstanceReachable(_ instanceId: UUID) {
        guard instancesById[instanceId] != nil else { return }
        pingingByInstanceId[instanceId] = false
        reachabilityByInstanceId[instanceId] = true
    }

    func replaceFromBackup(
        _ items: [(type: ServiceType, instance: ServiceInstance, isPreferred: Bool)]
    ) async -> Result<Void, Error> {
        let types = Set(items.map { $0.type })
        let previousInstances = instancesById
        let previousPreferences = preferredInstanceIdByType
        let removed = previousInstances.values.filter { types.contains($0.type) }
        let replacements = items.map { normalizedInstance($0.instance) }

        // Commit one aggregate before changing clients or yielding the main actor.
        for instance in removed {
            instancesById[instance.id] = nil
        }
        for type in types {
            preferredInstanceIdByType[type] = nil
        }
        for (item, instance) in zip(items, replacements) {
            instancesById[instance.id] = instance
            if item.isPreferred || preferredInstanceIdByType[item.type] == nil {
                preferredInstanceIdByType[item.type] = instance.id
            }
        }
        let result = persistState()
        if case .failure = result {
            instancesById = previousInstances
            preferredInstanceIdByType = previousPreferences
            return result
        }

        for instance in removed {
            reachabilityByInstanceId.removeValue(forKey: instance.id)
            pingingByInstanceId.removeValue(forKey: instance.id)
            clientManager.removeClient(id: instance.id, type: instance.type)
        }
        for instance in replacements {
            await configureClient(for: instance, refreshPiHoleAuth: false)
        }
        return result
    }

    @discardableResult
    func saveInstance(
        _ instance: ServiceInstance,
        refreshPiHoleAuth: Bool = false,
        triggerReachabilityCheck: Bool = true
    ) async -> Result<Void, Error> {
        let normalized = normalizedInstance(instance)
        let oldPreferences = preferredInstanceIdByType
        let previous = instancesById[normalized.id]
        instancesById[normalized.id] = normalized

        if previous?.type != normalized.type {
            repairPreferredInstance(for: previous?.type)
        }
        if preferredInstanceIdByType[normalized.type] == nil || preferredInstanceIdByType[normalized.type] == normalized.id {
            preferredInstanceIdByType[normalized.type] = normalized.id
        }

        if case let .failure(error) = persistState() {
            instancesById[normalized.id] = previous
            preferredInstanceIdByType = oldPreferences
            return .failure(error)
        }
        await configureClient(for: normalized, refreshPiHoleAuth: refreshPiHoleAuth)

        if triggerReachabilityCheck {
            reachabilityByInstanceId[normalized.id] = nil
            Task { await checkReachability(for: normalized.id) }
        }
        return .success(())
    }

    @discardableResult
    func deleteInstance(id: UUID) -> Result<Void, Error> {
        let oldPreferences = preferredInstanceIdByType
        guard let removed = instancesById.removeValue(forKey: id) else { return .success(()) }
        repairPreferredInstance(for: removed.type)
        if case let .failure(error) = persistState() {
            instancesById[id] = removed
            preferredInstanceIdByType = oldPreferences
            return .failure(error)
        }
        reachabilityByInstanceId.removeValue(forKey: id)
        pingingByInstanceId.removeValue(forKey: id)
        clientManager.removeClient(id: id, type: removed.type)
        return .success(())
    }

    @discardableResult
    func setPreferredInstance(id: UUID, for type: ServiceType) -> Result<Void, Error> {
        guard let instance = instancesById[id], instance.type == type else {
            repairPreferredInstance(for: type)
            return .success(())
        }
        let previous = preferredInstanceIdByType[type]
        preferredInstanceIdByType[type] = id
        let result = persistState()
        if case .failure = result {
            preferredInstanceIdByType[type] = previous
        }
        return result
    }

    func updateFallbackURL(instanceId: UUID, fallbackUrl: String) async {
        guard let current = instancesById[instanceId] else { return }
        let normalizedFallback = normalizeOptionalURL(fallbackUrl)
        let updated = normalizedInstance(
            current.updating(
                fallbackUrl: normalizedFallback,
                allowSelfSigned: current.allowSelfSigned
            )
        )
        instancesById[instanceId] = updated
        persistState()
        await configureClient(for: updated, refreshPiHoleAuth: false)
    }

    func portainerClient(instanceId: UUID) async -> PortainerAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .portainer else { return nil }
        return clientManager.portainerClient(id: instance.id)
    }

    func piholeClient(instanceId: UUID) async -> PiHoleAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .pihole else { return nil }
        return clientManager.piholeClient(id: instance.id)
    }

    func adguardClient(instanceId: UUID) async -> AdGuardHomeAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .adguardHome else { return nil }
        return clientManager.adguardClient(id: instance.id)
    }

    func technitiumClient(instanceId: UUID) async -> TechnitiumAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .technitium else { return nil }
        return clientManager.technitiumClient(id: instance.id)
    }

    func beszelClient(instanceId: UUID) async -> BeszelAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .beszel else { return nil }
        return clientManager.beszelClient(id: instance.id)
    }

    func healthchecksClient(instanceId: UUID) async -> HealthchecksAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .healthchecks else { return nil }
        return clientManager.healthchecksClient(id: instance.id)
    }

    func linuxUpdateClient(instanceId: UUID) async -> LinuxUpdateAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .linuxUpdate else { return nil }
        return clientManager.linuxUpdateClient(id: instance.id)
    }

    func dockhandClient(instanceId: UUID) async -> DockhandAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .dockhand else { return nil }
        return clientManager.dockhandClient(id: instance.id)
    }

    func dockmonClient(instanceId: UUID) async -> DockmonAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .dockmon else { return nil }
        return clientManager.dockmonClient(id: instance.id)
    }

    func komodoClient(instanceId: UUID) async -> KomodoAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .komodo else { return nil }
        return clientManager.komodoClient(id: instance.id)
    }

    func maltrailClient(instanceId: UUID) async -> MaltrailAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .maltrail else { return nil }
        return clientManager.maltrailClient(id: instance.id)
    }

    func uptimeKumaClient(instanceId: UUID) async -> UptimeKumaAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .uptimeKuma else { return nil }
        return clientManager.uptimeKumaClient(id: instance.id)
    }

    func craftyClient(instanceId: UUID) async -> CraftyAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .craftyController else { return nil }
        return clientManager.craftyClient(id: instance.id)
    }

    func unifiClient(instanceId: UUID) async -> UniFiAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .unifiNetwork else { return nil }
        return clientManager.unifiClient(id: instance.id)
    }

    func giteaClient(instanceId: UUID) async -> GiteaAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .gitea else { return nil }
        return clientManager.giteaClient(id: instance.id)
    }

    func npmClient(instanceId: UUID) async -> NginxProxyManagerAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .nginxProxyManager else { return nil }
        return clientManager.npmClient(id: instance.id)
    }

    func patchmonClient(instanceId: UUID) async -> PatchmonAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .patchmon else { return nil }
        return clientManager.patchmonClient(id: instance.id)
    }

    func pangolinClient(instanceId: UUID) async -> PangolinAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .pangolin else { return nil }
        return clientManager.pangolinClient(id: instance.id)
    }

    func jellystatClient(instanceId: UUID) async -> JellystatAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .jellystat else { return nil }
        return clientManager.jellystatClient(id: instance.id)
    }

    func plexClient(instanceId: UUID) async -> PlexAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .plex else { return nil }
        return clientManager.plexClient(id: instance.id)
    }

    func qbittorrentClient(instanceId: UUID) async -> QbittorrentAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .qbittorrent else { return nil }
        return clientManager.qbittorrentClient(id: instance.id)
    }

    func radarrClient(instanceId: UUID) async -> RadarrAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .radarr else { return nil }
        return clientManager.radarrClient(id: instance.id)
    }

    func sonarrClient(instanceId: UUID) async -> SonarrAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .sonarr else { return nil }
        return clientManager.sonarrClient(id: instance.id)
    }

    func lidarrClient(instanceId: UUID) async -> LidarrAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .lidarr else { return nil }
        return clientManager.lidarrClient(id: instance.id)
    }

    func wakapiClient(instanceId: UUID) async -> WakapiAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .wakapi else { return nil }
        return clientManager.wakapiClient(id: instance.id)
    }

    func proxmoxClient(instanceId: UUID) async -> ProxmoxAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .proxmox else { return nil }
        return clientManager.proxmoxClient(id: instance.id)
    }

    func unraidClient(instanceId: UUID) async -> UnraidAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .unraid else { return nil }
        return clientManager.unraidClient(id: instance.id)
    }

    func truenasClient(instanceId: UUID) async -> TrueNASAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .truenas else { return nil }
        return clientManager.truenasClient(id: instance.id)
    }

    func homeAssistantClient(instanceId: UUID) async -> HomeAssistantAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .homeAssistant else { return nil }
        return clientManager.homeAssistantClient(id: instance.id)
    }

    func immichClient(instanceId: UUID) async -> ImmichAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .immich else { return nil }
        return clientManager.immichClient(id: instance.id)
    }

    func paperlessClient(instanceId: UUID) async -> PaperlessAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .paperless else { return nil }
        return clientManager.paperlessClient(id: instance.id)
    }

    func linkdingClient(instanceId: UUID) async -> LinkdingAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .linkding else { return nil }
        return clientManager.linkdingClient(id: instance.id)
    }

    func audiobookshelfClient(instanceId: UUID) async -> AudiobookshelfAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .audiobookshelf else { return nil }
        return clientManager.audiobookshelfClient(id: instance.id)
    }

    func changedetectionClient(instanceId: UUID) async -> ChangeDetectionAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .changedetection else { return nil }
        return clientManager.changedetectionClient(id: instance.id)
    }

    func vikunjaClient(instanceId: UUID) async -> VikunjaAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .vikunja else { return nil }
        return clientManager.vikunjaClient(id: instance.id)
    }

    func minifluxClient(instanceId: UUID) async -> MinifluxAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .miniflux else { return nil }
        return clientManager.minifluxClient(id: instance.id)
    }

    func navidromeClient(instanceId: UUID) async -> NavidromeAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .navidrome else { return nil }
        return clientManager.navidromeClient(id: instance.id)
    }

    func gotifyClient(instanceId: UUID) async -> GotifyAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .gotify else { return nil }
        return clientManager.gotifyClient(id: instance.id)
    }

    func mealieClient(instanceId: UUID) async -> MealieAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .mealie else { return nil }
        return clientManager.mealieClient(id: instance.id)
    }

    func jellyfinClient(instanceId: UUID) async -> JellyfinAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .jellyfin else { return nil }
        return clientManager.jellyfinClient(id: instance.id)
    }

    func pterodactylClient(instanceId: UUID) async -> PterodactylAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .pterodactyl else { return nil }
        return clientManager.pterodactylClient(id: instance.id)
    }

    func calagopusClient(instanceId: UUID) async -> CalagopusAPIClient? {
        guard let instance = instancesById[instanceId], instance.type == .calagopus else { return nil }
        return clientManager.calagopusClient(id: instance.id)
    }

    func genericMediaClient(instanceId: UUID) async -> GenericAPIClient? {
        guard let instance = instancesById[instanceId],
              [.jellyseerr, .prowlarr, .bazarr, .gluetun, .flaresolverr].contains(instance.type) else {
            return nil
        }
        return clientManager.genericClient(id: instance.id, type: instance.type)
    }

    func checkReachability(for instanceId: UUID) async {
        guard let instance = instancesById[instanceId], pingingByInstanceId[instanceId] != true else { return }

        pingingByInstanceId[instanceId] = true
        reachabilityByInstanceId[instanceId] = nil
        defer { pingingByInstanceId[instanceId] = false }

        let ok: Bool
        switch instance.type {
        case .portainer:
            ok = await clientManager.portainerClient(id: instanceId).ping()
        case .pihole:
            ok = await clientManager.piholeClient(id: instanceId).ping()
        case .adguardHome:
            ok = await clientManager.adguardClient(id: instanceId).ping()
        case .technitium:
            ok = await clientManager.technitiumClient(id: instanceId).ping()
        case .beszel:
            ok = await clientManager.beszelClient(id: instanceId).ping()
        case .healthchecks:
            ok = await clientManager.healthchecksClient(id: instanceId).ping()
        case .linuxUpdate:
            ok = await clientManager.linuxUpdateClient(id: instanceId).ping()
        case .dockhand:
            ok = await clientManager.dockhandClient(id: instanceId).ping()
        case .dockmon:
            ok = await clientManager.dockmonClient(id: instanceId).ping()
        case .komodo:
            ok = await clientManager.komodoClient(id: instanceId).ping()
        case .maltrail:
            ok = await clientManager.maltrailClient(id: instanceId).ping()
        case .uptimeKuma:
            ok = await clientManager.uptimeKumaClient(id: instanceId).ping()
        case .craftyController:
            ok = await clientManager.craftyClient(id: instanceId).ping()
        case .unifiNetwork:
            ok = await clientManager.unifiClient(id: instanceId).ping()
        case .gitea:
            ok = await clientManager.giteaClient(id: instanceId).ping()
        case .nginxProxyManager:
            ok = await clientManager.npmClient(id: instanceId).ping()
        case .pangolin:
            ok = await clientManager.pangolinClient(id: instanceId).ping()
        case .patchmon:
            ok = await clientManager.patchmonClient(id: instanceId).ping()
        case .jellystat:
            ok = await clientManager.jellystatClient(id: instanceId).ping()
        case .plex:
            ok = await clientManager.plexClient(id: instanceId).ping()
        case .qbittorrent:
            ok = await clientManager.qbittorrentClient(id: instanceId).ping()
        case .radarr:
            ok = await clientManager.radarrClient(id: instanceId).ping()
        case .sonarr:
            ok = await clientManager.sonarrClient(id: instanceId).ping()
        case .lidarr:
            ok = await clientManager.lidarrClient(id: instanceId).ping()
        case .wakapi:
            ok = await clientManager.wakapiClient(id: instanceId).ping()
        case .proxmox:
            ok = await clientManager.proxmoxClient(id: instanceId).ping()
        case .unraid:
            ok = await clientManager.unraidClient(id: instanceId).ping()
        case .truenas:
            ok = await clientManager.truenasClient(id: instanceId).ping()
        case .homeAssistant:
            ok = await clientManager.homeAssistantClient(id: instanceId).ping()
        case .immich:
            ok = await clientManager.immichClient(id: instanceId).ping()
        case .paperless:
            ok = await clientManager.paperlessClient(id: instanceId).ping()
        case .linkding:
            ok = await clientManager.linkdingClient(id: instanceId).ping()
        case .audiobookshelf:
            ok = await clientManager.audiobookshelfClient(id: instanceId).ping()
        case .changedetection:
            ok = await clientManager.changedetectionClient(id: instanceId).ping()
        case .vikunja:
            ok = await clientManager.vikunjaClient(id: instanceId).ping()
        case .miniflux:
            ok = await clientManager.minifluxClient(id: instanceId).ping()
        case .navidrome:
            ok = await clientManager.navidromeClient(id: instanceId).ping()
        case .gotify:
            ok = await clientManager.gotifyClient(id: instanceId).ping()
        case .mealie:
            ok = await clientManager.mealieClient(id: instanceId).ping()
        case .jellyfin:
            ok = await clientManager.jellyfinClient(id: instanceId).ping()
        case .pterodactyl:
            ok = await clientManager.pterodactylClient(id: instanceId).ping()
        case .calagopus:
            ok = await clientManager.calagopusClient(id: instanceId).ping()
        case .jellyseerr, .prowlarr, .bazarr, .gluetun, .flaresolverr:
            ok = await clientManager.genericClient(id: instanceId, type: instance.type).ping()
        }

        reachabilityByInstanceId[instanceId] = ok
    }

    func checkAllReachability(force: Bool = false) async {
        if !force, let last = lastReachabilityCheck, Date().timeIntervalSince(last) < 5 {
            return
        }
        lastReachabilityCheck = Date()

        let ids = Array(instancesById.keys)
        guard !ids.isEmpty else { return }

        // Purge any orphaned clients that no longer correspond to known instances.
        clientManager.purgeUnknownClients(knownInstanceIds: Set(ids))

        await withTaskGroup(of: Void.self) { group in
            for id in ids {
                group.addTask { await self.checkReachability(for: id) }
            }
        }
        await checkTailscale()
    }

    func checkTailscale() async {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else {
            isTailscaleConnected = false
            return
        }
        defer { freeifaddrs(first) }

        func ipv4Value(_ ip: String) -> UInt32? {
            var addr = in_addr()
            guard inet_pton(AF_INET, ip, &addr) == 1 else { return nil }
            return UInt32(bigEndian: addr.s_addr)
        }

        let tailscaleStart = ipv4Value("100.64.0.0") ?? 0
        let tailscaleEnd = ipv4Value("100.127.255.255") ?? 0

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        var found = false
        while let addr = cursor {
            let name = String(cString: addr.pointee.ifa_name)
            let isTailscaleInterface = name.hasPrefix("utun") || name.localizedCaseInsensitiveContains("tailscale")
            if isTailscaleInterface, let sa = addr.pointee.ifa_addr {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(sa, socklen_t(sa.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
                let slice = hostname.prefix { $0 != 0 }
                let bytes = slice.map { UInt8(bitPattern: $0) }
                let ip = String(decoding: bytes, as: UTF8.self)
                switch sa.pointee.sa_family {
                case UInt8(AF_INET):
                    if let value = ipv4Value(ip), value >= tailscaleStart, value <= tailscaleEnd {
                        found = true
                    }
                case UInt8(AF_INET6):
                    if ip.lowercased().hasPrefix("fd7a:115c:a1e0") {
                        found = true
                    }
                default:
                    break
                }
                if found { break }
            }
            cursor = addr.pointee.ifa_next
        }
        isTailscaleConnected = found
    }

    func startPeriodicHealthChecks() {
        guard healthCheckTask == nil else { return }
        healthCheckTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(180))
                guard !Task.isCancelled else { break }
                await self?.checkAllReachability()
            }
        }
    }

    func stopPeriodicHealthChecks() {
        healthCheckTask?.cancel()
        healthCheckTask = nil
    }

    @discardableResult
    private func persistState() -> Result<Void, Error> {
        if let loadError {
            NSLog("Refusing to overwrite unreadable service state.")
            return .failure(loadError)
        }
        let state = ServiceStateV2(
            instances: allInstances,
            preferredInstanceIdByType: preferredInstanceIdByType
        )
        return Result { try KeychainService.saveServiceState(state) }
    }

    private func repairAllPreferredInstances() {
        for type in ServiceType.allCases {
            repairPreferredInstance(for: type)
        }
    }

    private func repairPreferredInstance(for type: ServiceType?) {
        guard let type else { return }
        let validPreferred = preferredInstanceIdByType[type].flatMap { id in
            instancesById[id].flatMap { $0.type == type ? $0.id : nil }
        }
        if let validPreferred {
            preferredInstanceIdByType[type] = validPreferred
            return
        }

        preferredInstanceIdByType[type] = instances(for: type).first?.id
    }

    private func handleUnauthorized(instanceId: UUID) async {
        guard let current = instancesById[instanceId] else { return }

        if current.type == .pihole,
           let password = current.piHoleStoredSecret,
           !password.isEmpty {
            do {
                let client = clientManager.piholeClient(id: instanceId)
                let refreshedSID = try await client.authenticate(url: current.url, password: password, fallbackUrl: current.fallbackUrl)
                let authMode: PiHoleAuthMode = refreshedSID == password ? .legacy : .session
                let refreshed = current.updatingToken(refreshedSID, piholeAuthMode: authMode)
                instancesById[instanceId] = refreshed
                persistState()
                await configureClient(for: refreshed, refreshPiHoleAuth: false)
                return
            } catch {
                // Fall through to marking unreachable.
            }
        }

        // Beszel: re-authenticate using stored email/password (PocketBase JWT refresh)
        if current.type == .beszel,
           let email = current.username, !email.isEmpty,
           let password = current.password, !password.isEmpty {
            do {
                let client = clientManager.beszelClient(id: instanceId)
                let newToken = try await client.authenticate(url: current.url, email: email, password: password)
                var refreshed = current
                refreshed.token = newToken
                instancesById[instanceId] = refreshed
                persistState()
                await configureClient(for: refreshed, refreshPiHoleAuth: false)
                return
            } catch {
                // Fall through to marking unreachable.
            }
        }

        // Nginx Proxy Manager: re-authenticate using stored email/password
        if current.type == .nginxProxyManager,
           let email = current.username, !email.isEmpty,
           let password = current.password, !password.isEmpty {
            do {
                let client = clientManager.npmClient(id: instanceId)
                let newToken = try await client.authenticate(url: current.url, email: email, password: password, fallbackUrl: current.fallbackUrl)
                var refreshed = current
                refreshed.token = newToken
                instancesById[instanceId] = refreshed
                persistState()
                await configureClient(for: refreshed, refreshPiHoleAuth: false)
                return
            } catch {
                // Fall through to marking unreachable.
            }
        }

        // Keep stored instances and mark them temporarily unreachable when auth expires.
        // This prevents destructive data loss for services that require re-login.
        // Proxmox: re-authenticate using stored username/password
        if current.type == .proxmox,
           current.proxmoxAuthMode != .apiToken,
           let username = current.username, !username.isEmpty,
           let password = current.password, !password.isEmpty {
            let client = clientManager.proxmoxClient(id: instanceId)
            if await client.refreshAuthenticatedSession() {
                return
            }
        }

        if instancesById[instanceId] != nil {
            reachabilityByInstanceId[instanceId] = false
            persistState()
        }
    }


    private func configureClient(for instance: ServiceInstance, refreshPiHoleAuth: Bool) async {
        switch instance.type {
        case .portainer:
            let client = clientManager.portainerClient(id: instance.id)
            if let apiKey = instance.apiKey, !apiKey.isEmpty {
                await client.configureWithApiKey(url: instance.url, apiKey: apiKey, fallbackUrl: instance.fallbackUrl, allowSelfSigned: instance.allowSelfSigned)
            } else {
                let id = instance.id
                await client.configure(
                    url: instance.url, jwt: instance.token, fallbackUrl: instance.fallbackUrl,
                    allowSelfSigned: instance.allowSelfSigned, username: instance.username, password: instance.password
                ) { [weak self] previous, renewed in
                    guard let self, var current = self.instancesById[id],
                          current.type == .portainer, current.apiKey?.isEmpty != false,
                          current.url == instance.url, current.username == instance.username,
                          current.password == instance.password, current.token == previous else { return false }
                    current.token = renewed
                    self.instancesById[id] = current
                    self.reachabilityByInstanceId[id] = true
                    self.persistState()
                    return true
                }
            }

        case .pihole:
            let client = clientManager.piholeClient(id: instance.id)
            let configuredSID: String
            var authMode = instance.piholeAuthMode

            if refreshPiHoleAuth,
               let password = instance.piHoleStoredSecret,
               !password.isEmpty {
                do {
                    configuredSID = try await client.authenticate(url: instance.url, password: password, fallbackUrl: instance.fallbackUrl)
                    authMode = configuredSID == password ? .legacy : .session
                    let refreshed = instance.updatingToken(configuredSID, piholeAuthMode: authMode)
                    if refreshed != instance {
                        instancesById[instance.id] = refreshed
                        persistState()
                    }
                } catch {
                    configuredSID = instance.token
                }
            } else {
                configuredSID = instance.token
            }

            await client.configure(url: instance.url, sid: configuredSID, authMode: authMode, fallbackUrl: instance.fallbackUrl, password: instance.piHoleStoredSecret, allowSelfSigned: instance.allowSelfSigned)
            let instanceId = instance.id
            await client.setTokenRefreshCallback { [weak self] newSid, newMode in
                Task { @MainActor in
                    guard let self else { return }
                    if var existing = self.instancesById[instanceId] {
                        existing = existing.updatingToken(newSid, piholeAuthMode: newMode)
                        self.instancesById[instanceId] = existing
                        self.persistState()
                    }
                }
            }

        case .adguardHome:
            let client = clientManager.adguardClient(id: instance.id)
            await client.configure(url: instance.url, username: instance.username ?? "", password: instance.password ?? "", fallbackUrl: instance.fallbackUrl, allowSelfSigned: instance.allowSelfSigned)

        case .technitium:
            let client = clientManager.technitiumClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.token,
                fallbackUrl: instance.fallbackUrl,
                username: instance.username,
                password: instance.password
            , allowSelfSigned: instance.allowSelfSigned)
            let instanceId = instance.id
            await client.setTokenRefreshCallback { [weak self] newToken in
                Task { @MainActor in
                    guard let self, var current = self.instancesById[instanceId] else { return }
                    current.token = newToken
                    self.instancesById[instanceId] = current
                    self.persistState()
                }
            }

        case .beszel:
            let client = clientManager.beszelClient(id: instance.id)
            await client.configure(url: instance.url, token: instance.token, fallbackUrl: instance.fallbackUrl, email: instance.username, password: instance.password, allowSelfSigned: instance.allowSelfSigned)
            let instanceId = instance.id
            await client.setTokenRefreshCallback { [weak self] newToken in
                Task { @MainActor in
                    guard let self, var current = self.instancesById[instanceId] else { return }
                    current.token = newToken
                    self.instancesById[instanceId] = current
                    self.persistState()
                }
            }

        case .healthchecks:
            let client = clientManager.healthchecksClient(id: instance.id)
            await client.configure(url: instance.url, apiKey: instance.apiKey ?? "", fallbackUrl: instance.fallbackUrl, allowSelfSigned: instance.allowSelfSigned)

        case .linuxUpdate:
            let client = clientManager.linuxUpdateClient(id: instance.id)
            await client.configure(url: instance.url, apiToken: instance.apiKey ?? "", fallbackUrl: instance.fallbackUrl, allowSelfSigned: instance.allowSelfSigned)

        case .dockhand:
            let client = clientManager.dockhandClient(id: instance.id)
            await client.configure(
                url: instance.url,
                sessionCookie: instance.token,
                fallbackUrl: instance.fallbackUrl,
                username: instance.username,
                password: instance.password
            , allowSelfSigned: instance.allowSelfSigned)

        case .dockmon:
            let client = clientManager.dockmonClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .komodo:
            let client = clientManager.komodoClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                apiSecret: instance.password ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .maltrail:
            let client = clientManager.maltrailClient(id: instance.id)
            await client.configure(
                url: instance.url,
                fallbackUrl: instance.fallbackUrl,
                username: instance.username,
                password: instance.password,
                sessionCookie: instance.token,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .uptimeKuma:
            let client = clientManager.uptimeKumaClient(id: instance.id)
            await client.configure(
                url: instance.url,
                fallbackUrl: instance.fallbackUrl,
                username: instance.username,
                password: instance.password,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .craftyController:
            let client = clientManager.craftyClient(id: instance.id)
            await client.configure(
                url: instance.url,
                username: instance.username ?? "",
                password: instance.password ?? "",
                token: instance.token,
                fallbackUrl: instance.fallbackUrl
            , allowSelfSigned: instance.allowSelfSigned)
            let instanceId = instance.id
            await client.setTokenRefreshCallback { [weak self] newToken in
                Task { @MainActor in
                    guard let self, var current = self.instancesById[instanceId] else { return }
                    current.token = newToken
                    self.instancesById[instanceId] = current
                    self.persistState()
                }
            }

        case .unifiNetwork:
            let client = clientManager.unifiClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                mode: instance.unifiAuthMode ?? .siteManager,
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .gitea:
            let client = clientManager.giteaClient(id: instance.id)
            await client.configure(url: instance.url, token: instance.token, fallbackUrl: instance.fallbackUrl, allowSelfSigned: instance.allowSelfSigned)

        case .nginxProxyManager:
            let client = clientManager.npmClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.token,
                fallbackUrl: instance.fallbackUrl,
                email: instance.username,
                password: instance.password
            , allowSelfSigned: instance.allowSelfSigned)
            let instanceId = instance.id
            await client.setTokenRefreshCallback { [weak self] newToken in
                Task { @MainActor in
                    guard let self, var current = self.instancesById[instanceId] else { return }
                    current.token = newToken
                    self.instancesById[instanceId] = current
                    self.persistState()
                }
            }

        case .pangolin:
            let client = clientManager.pangolinClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                orgId: instance.username
            , allowSelfSigned: instance.allowSelfSigned)

        case .patchmon:
            let client = clientManager.patchmonClient(id: instance.id)
            await client.configure(
                url: instance.url,
                tokenKey: instance.username ?? "",
                tokenSecret: instance.password ?? "",
                fallbackUrl: instance.fallbackUrl
            , allowSelfSigned: instance.allowSelfSigned)

        case .jellystat:
            let client = clientManager.jellystatClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl
            , allowSelfSigned: instance.allowSelfSigned)

        case .wakapi:
            let client = clientManager.wakapiClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl
            , allowSelfSigned: instance.allowSelfSigned)

        case .plex:
            let client = clientManager.plexClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl
            , allowSelfSigned: instance.allowSelfSigned)
        case .qbittorrent:
            let client = clientManager.qbittorrentClient(id: instance.id)
            await client.configure(
                url: instance.url,
                sid: instance.token,
                apiKey: instance.apiKey,
                fallbackUrl: instance.fallbackUrl,
                username: instance.username,
                password: instance.password
            , allowSelfSigned: instance.allowSelfSigned)
            let instanceId = instance.id
            await client.setTokenRefreshCallback { [weak self] newSid in
                Task { @MainActor in
                    guard let self, var current = self.instancesById[instanceId] else { return }
                    current.token = newSid
                    self.instancesById[instanceId] = current
                    self.persistState()
                }
            }
        case .radarr:
            let client = clientManager.radarrClient(id: instance.id)
            await client.configure(url: instance.url, apiKey: instance.apiKey ?? "", fallbackUrl: instance.fallbackUrl, allowSelfSigned: instance.allowSelfSigned)
        case .sonarr:
            let client = clientManager.sonarrClient(id: instance.id)
            await client.configure(url: instance.url, apiKey: instance.apiKey ?? "", fallbackUrl: instance.fallbackUrl, allowSelfSigned: instance.allowSelfSigned)
        case .lidarr:
            let client = clientManager.lidarrClient(id: instance.id)
            await client.configure(url: instance.url, apiKey: instance.apiKey ?? "", fallbackUrl: instance.fallbackUrl, allowSelfSigned: instance.allowSelfSigned)
        case .jellyseerr, .prowlarr, .bazarr, .gluetun, .flaresolverr:
            let client = clientManager.genericClient(id: instance.id, type: instance.type)
            await client.configure(url: instance.url, fallbackUrl: instance.fallbackUrl, apiKey: instance.apiKey, allowSelfSigned: instance.allowSelfSigned)

        case .unraid:
            let client = clientManager.unraidClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .truenas:
            let client = clientManager.truenasClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .homeAssistant:
            let client = clientManager.homeAssistantClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .immich:
            let client = clientManager.immichClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .paperless:
            let client = clientManager.paperlessClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .linkding:
            let client = clientManager.linkdingClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .audiobookshelf:
            let client = clientManager.audiobookshelfClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .changedetection:
            let client = clientManager.changedetectionClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .vikunja:
            let client = clientManager.vikunjaClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .miniflux:
            let client = clientManager.minifluxClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .navidrome:
            let client = clientManager.navidromeClient(id: instance.id)
            await client.configure(
                url: instance.url,
                username: instance.username ?? "",
                password: instance.password ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .gotify:
            let client = clientManager.gotifyClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .mealie:
            let client = clientManager.mealieClient(id: instance.id)
            await client.configure(
                url: instance.url,
                token: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .jellyfin:
            let client = clientManager.jellyfinClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .pterodactyl:
            let client = clientManager.pterodactylClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .calagopus:
            let client = clientManager.calagopusClient(id: instance.id)
            await client.configure(
                url: instance.url,
                apiKey: instance.apiKey ?? "",
                fallbackUrl: instance.fallbackUrl,
                allowSelfSigned: instance.allowSelfSigned
            )

        case .proxmox:
            let client = clientManager.proxmoxClient(id: instance.id)
            let authMode = instance.proxmoxAuthMode ?? ((instance.password?.isEmpty == false || instance.username?.isEmpty == false) ? .credentials : .apiToken)
            await client.configure(
                url: instance.url,
                fallbackUrl: instance.fallbackUrl,
                ticket: authMode == .credentials ? instance.token : nil,
                csrfToken: authMode == .credentials ? instance.apiKey : nil,
                apiTokenString: authMode == .apiToken ? instance.apiKey : nil,
                username: instance.username,
                password: instance.password,
                otp: instance.proxmoxOTP,
                realm: instance.proxmoxRealm,
                allowSelfSigned: instance.allowSelfSigned
            )
            let instanceId = instance.id
            await client.setTokenRefreshCallback { [weak self] newTicket, newCsrf in
                Task { @MainActor in
                    guard let self, var current = self.instancesById[instanceId] else { return }
                    current.token = newTicket
                    current = current.updating(apiKey: newCsrf)
                    self.instancesById[instanceId] = current
                    self.persistState()
                }
            }
        }
    }

    // MARK: - URL Normalization

    private func normalizeServiceURL(_ raw: String, type: ServiceType? = nil) -> String {
        var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let trailing = CharacterSet(charactersIn: ")]},;")
        while let last = clean.unicodeScalars.last, trailing.contains(last) {
            clean = String(clean.dropLast())
        }
        if !clean.hasPrefix("http://") && !clean.hasPrefix("https://") {
            clean = "https://" + clean
        }
        clean = clean.replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
        return type == .unifiNetwork ? stripKnownUniFiAPIPath(from: clean) : clean
    }

    private func normalizeOptionalURL(_ raw: String?, type: ServiceType? = nil) -> String? {
        guard let raw else { return nil }
        let normalized = normalizeServiceURL(raw, type: type)
        return normalized.isEmpty ? nil : normalized
    }

    private func normalizedInstance(_ instance: ServiceInstance) -> ServiceInstance {
        let normalizedUrl = normalizeServiceURL(instance.url, type: instance.type)
        let normalizedFallback = normalizeOptionalURL(instance.fallbackUrl, type: instance.type)
        if normalizedUrl == instance.url && normalizedFallback == instance.fallbackUrl {
            return instance
        }
        return instance.updating(
            url: normalizedUrl,
            fallbackUrl: normalizedFallback,
            allowSelfSigned: instance.allowSelfSigned
        )
    }

    private func stripKnownUniFiAPIPath(from raw: String) -> String {
        guard var components = URLComponents(string: raw) else {
            return raw
        }
        let path = components.percentEncodedPath
        guard !path.isEmpty, isKnownUniFiAPIPath(path) else {
            return raw
        }
        components.percentEncodedPath = ""
        components.percentEncodedQuery = nil
        components.fragment = nil
        return components.string ?? raw
    }

    private func isKnownUniFiAPIPath(_ path: String) -> Bool {
        let normalized = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return normalized == "proxy/network/integration/v1" ||
            normalized.hasPrefix("proxy/network/integration/v1/") ||
            normalized == "v1" ||
            normalized.hasPrefix("v1/")
    }
}
