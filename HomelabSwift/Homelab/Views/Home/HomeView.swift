import SwiftUI
import Darwin

struct HomeView: View {
    @Environment(ServicesStore.self) private var servicesStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(Localizer.self) private var localizer

    @State private var showLogin: ServiceType? = nil
    @State private var showingServiceOrder = false

    // Summary data (integrated into cards), keyed by instance UUID
    @State private var summaryData: [UUID: ServiceSummaryInfo] = [:]
    @State private var summaryLoading = false
    @State private var summaryRefreshID = UUID()
    @State private var isViewVisible = false

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: AppTheme.gridSpacing, alignment: .top)]

    private var hiddenServiceKeys: Set<String> {
        settingsStore.hiddenServices
    }

    private var visibleTypes: [ServiceType] {
        settingsStore.serviceOrder.filter { ServiceType.homeServices.contains($0) && !hiddenServiceKeys.contains($0.rawValue) }
    }

    private var hasServices: Bool {
        visibleTypes.contains { servicesStore.hasInstances(for: $0) }
    }

    private var connectedHomeCount: Int {
        visibleTypes.reduce(into: 0) { total, type in
            total += servicesStore.instances(for: type).count
        }
    }

    private var connectedEntries: [(type: ServiceType, instance: ServiceInstance)] {
        visibleTypes.flatMap { type in
            servicesStore.instances(for: type).map { (type: type, instance: $0) }
        }
    }

    private var disconnectedTypes: [ServiceType] {
        visibleTypes.filter { servicesStore.instances(for: $0).isEmpty }
    }

    private var instanceTones: [StatusTone] {
        connectedEntries.map { StatusTone(reachable: servicesStore.reachability(for: $0.instance.id)) }
    }

    private var hasUnreachableService: Bool {
        visibleTypes
            .flatMap { servicesStore.instances(for: $0) }
            .contains { servicesStore.reachability(for: $0.id) == false }
    }

    private var reachabilityHash: String {
        visibleTypes.flatMap { servicesStore.instances(for: $0) }.map { instance in
            let r = servicesStore.reachability(for: instance.id)
            return "\(instance.id.uuidString):\(r.map { $0 ? "1" : "0" } ?? "?")"
        }.joined(separator: ",")
    }

    private var preferredSelectionHash: String {
        visibleTypes.map { type in
            let instanceId = servicesStore.preferredInstance(for: type)?.id.uuidString ?? "none"
            return "\(type.rawValue):\(instanceId)"
        }.joined(separator: ",")
    }

    private var suppressTailscaleSection: Bool {
        !servicesStore.instances(for: .pangolin).isEmpty && servicesStore.isTailscaleConnected
    }

    var body: some View {
        NavigationStack {
            homeScrollView
            .background(AppTheme.background)
            .navigationBarHidden(true)
            .sheet(item: $showLogin) { type in
                ServiceLoginView(serviceType: type)
            }
            .sheet(isPresented: $showingServiceOrder) {
                ServiceOrderSheet(services: ServiceType.homeServices)
            }
            .navigationDestination(for: HomeServiceRoute.self) { route in
                serviceDestination(for: route)
            }
            .onAppear {
                isViewVisible = true
                summaryRefreshID = UUID()
            }
            .onDisappear { isViewVisible = false }
            .task(id: summaryRefreshID) {
                guard isViewVisible else { return }
                await fetchAllSummaryData()
            }
            .onChange(of: reachabilityHash) { _, _ in
                if isViewVisible {
                    summaryRefreshID = UUID()
                }
                for type in visibleTypes {
                    for instance in servicesStore.instances(for: type) {
                        if servicesStore.reachability(for: instance.id) == false {
                            summaryData.removeValue(forKey: instance.id)
                        }
                    }
                }
            }
            .onChange(of: preferredSelectionHash) { _, _ in
                summaryData = [:]
                if isViewVisible {
                    summaryRefreshID = UUID()
                }
            }
        }
    }

    private var homeScrollView: some View {
        ScrollView {
            LazyVStack(spacing: AppTheme.gridSpacing) {
                headerSection
                if !instanceTones.isEmpty {
                    InstancesOverview(tones: instanceTones)
                }
                if (hasUnreachableService || servicesStore.isTailscaleConnected) && !suppressTailscaleSection {
                    tailscaleSection
                }
                serviceGrid
                footerSection
            }
            .padding(.horizontal, AppTheme.padding)
        }
    }

    private var headerSection: some View {
        HStack {
            Text(localizer.t.launcherTitle)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(AppTheme.text)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                HapticManager.light()
                showingServiceOrder = true
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.body.weight(.medium))
                    .foregroundStyle(AppTheme.textMuted)
                    .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(localizer.t.homeReorderServices)
        }
        .padding(.top, 8)
    }

    /// How many instances answer, and where the ones that do not are in the list below.

    private var tailscaleSection: some View {
        TailscaleCard(isConnected: servicesStore.isTailscaleConnected)
    }

    @ViewBuilder
    private var serviceGrid: some View {
        if !connectedEntries.isEmpty {
            LazyVGrid(columns: columns, spacing: AppTheme.gridSpacing) {
                ForEach(connectedEntries, id: \.instance.id) { entry in
                    NavigationLink(value: HomeServiceRoute(type: entry.type, instanceId: entry.instance.id)) {
                        InstanceCard(
                            type: entry.type,
                            label: entry.instance.displayLabel,
                            reachable: servicesStore.reachability(for: entry.instance.id),
                            isPinging: servicesStore.isPinging(instanceId: entry.instance.id),
                            summary: summaryData[entry.instance.id],
                            isSummaryLoading: summaryData[entry.instance.id] == nil && summaryLoading
                        ) {
                            Task { await servicesStore.checkReachability(for: entry.instance.id) }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        if !disconnectedTypes.isEmpty {
            Text(localizer.t.launcherNotConfigured)
                .sectionLabel()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, connectedEntries.isEmpty ? 0 : AppTheme.tileSpacing)

            LazyVGrid(columns: columns, spacing: AppTheme.tileSpacing) {
                ForEach(disconnectedTypes) { type in
                    Button {
                        HapticManager.medium()
                        showLogin = type
                    } label: {
                        ConnectServiceCard(type: type)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(localizer.t.launcherTapToConnect)
                }
            }
        }
    }

    private var footerSection: some View {
        Text("\(localizer.t.launcherServices) • \(connectedHomeCount) \(localizer.t.launcherConnected.sentenceCased())")
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
            .frame(maxWidth: .infinity)
            .padding(.top, 16)
            .padding(.bottom, 32)
    }

    @ViewBuilder
    private func serviceDestination(for route: HomeServiceRoute) -> some View {
        switch route.type {
        case .portainer:         PortainerDashboard(instanceId: route.instanceId)
        case .pihole:            PiHoleDashboard(instanceId: route.instanceId)
        case .adguardHome:       AdGuardHomeDashboard(instanceId: route.instanceId)
        case .technitium:        TechnitiumDashboard(instanceId: route.instanceId)
        case .beszel:            BeszelDashboard(instanceId: route.instanceId)
        case .healthchecks:      HealthchecksDashboard(instanceId: route.instanceId)
        case .linuxUpdate:            LinuxUpdateDashboard(instanceId: route.instanceId)
        case .dockhand:               DockhandDashboard(instanceId: route.instanceId)
        case .dockmon:                DockmonDashboard(instanceId: route.instanceId)
        case .komodo:                 KomodoDashboard(instanceId: route.instanceId)
        case .maltrail:               MaltrailDashboard(instanceId: route.instanceId)
        case .uptimeKuma:             UptimeKumaDashboard(instanceId: route.instanceId)
        case .craftyController:       CraftyDashboard(instanceId: route.instanceId)
        case .unifiNetwork:           UniFiDashboard(instanceId: route.instanceId)
        case .gitea:             GiteaDashboard(instanceId: route.instanceId)
        case .nginxProxyManager: NpmDashboard(instanceId: route.instanceId)
        case .pangolin:          PangolinDashboard(instanceId: route.instanceId)
        case .patchmon:          PatchmonDashboard(instanceId: route.instanceId)
        case .jellystat:         JellystatDashboard(instanceId: route.instanceId)
        case .plex:              PlexDashboard(instanceId: route.instanceId)
        case .qbittorrent:       QbittorrentDashboard(instanceId: route.instanceId)
        case .radarr:            RadarrDashboard(instanceId: route.instanceId)
        case .sonarr:            SonarrDashboard(instanceId: route.instanceId)
        case .lidarr:            LidarrDashboard(instanceId: route.instanceId)
        case .wakapi:            WakapiDashboard(instanceId: route.instanceId)
        case .proxmox:           ProxmoxDashboard(instanceId: route.instanceId)
        case .unraid:           UnraidDashboard(instanceId: route.instanceId)
        case .truenas:           TrueNASDashboard(instanceId: route.instanceId)
        case .homeAssistant:     HomeAssistantDashboard(instanceId: route.instanceId)
        case .immich:            ImmichDashboard(instanceId: route.instanceId)
        case .paperless:         PaperlessDashboard(instanceId: route.instanceId)
        case .linkding:    LinkdingDashboard(instanceId: route.instanceId)
        case .audiobookshelf:    AudiobookshelfDashboard(instanceId: route.instanceId)
        case .changedetection:    ChangeDetectionDashboard(instanceId: route.instanceId)
        case .vikunja:    VikunjaDashboard(instanceId: route.instanceId)
        case .miniflux:    MinifluxDashboard(instanceId: route.instanceId)
        case .navidrome:    NavidromeDashboard(instanceId: route.instanceId)
        case .gotify:    GotifyDashboard(instanceId: route.instanceId)
        case .mealie:    MealieDashboard(instanceId: route.instanceId)
        case .jellyfin:          JellyfinDashboard(instanceId: route.instanceId)
        case .pterodactyl:       PterodactylDashboard(instanceId: route.instanceId)
        case .calagopus:         CalagopusDashboard(instanceId: route.instanceId)
        case .jellyseerr, .prowlarr, .bazarr, .gluetun, .flaresolverr:
                                 GenericMediaDashboard(serviceType: route.type, instanceId: route.instanceId)
        }
    }

    // MARK: - Summary Data Fetching

    private func fetchAllSummaryData() async {
        summaryLoading = true
        defer { summaryLoading = false }

        let visibleInstances = visibleTypes.flatMap { type in
            servicesStore.instances(for: type).map { (type, $0) }
        }

        await withTaskGroup(of: (UUID, ServiceSummaryInfo?).self) { group in
            var index = 0
            let instances = visibleInstances.filter { servicesStore.reachability(for: $1.id) == true }
            
            // Fill initial 3
            while index < min(instances.count, 3) {
                let (type, instance) = instances[index]
                group.addTask { await (instance.id, self.fetchSummary(instanceId: instance.id, type: type)) }
                index += 1
            }
            
            while let (id, info) = await group.next() {
                if let info { summaryData[id] = info }
                if index < instances.count {
                    let (type, instance) = instances[index]
                    group.addTask { await (instance.id, self.fetchSummary(instanceId: instance.id, type: type)) }
                    index += 1
                }
            }
        }
    }

    @MainActor
    private func fetchSummary(instanceId: UUID, type: ServiceType) async -> ServiceSummaryInfo? {
        do {
            switch type {
            case .portainer:
                guard let client = await servicesStore.portainerClient(instanceId: instanceId) else { return nil }
                let endpoints = try await client.getEndpoints()
                var totalRunning = 0
                var totalContainers = 0
                for endpoint in endpoints {
                    if let containers = try? await client.getContainers(endpointId: endpoint.Id) {
                        totalContainers += containers.count
                        totalRunning += containers.filter { $0.State == "running" }.count
                    }
                }
                return ServiceSummaryInfo(value: "\(totalRunning)", subValue: "/ \(totalContainers)", label: localizer.t.portainerContainers)
            case .pihole:
                guard let client = await servicesStore.piholeClient(instanceId: instanceId) else { return nil }
                let stats = try await client.getStats()
                return ServiceSummaryInfo(value: Formatters.formatNumber(stats.queries.total), label: localizer.t.summaryQueryTotal)
            case .adguardHome:
                guard let client = await servicesStore.adguardClient(instanceId: instanceId) else { return nil }
                let stats = try await client.getStats()
                return ServiceSummaryInfo(value: Formatters.formatNumber(stats.totalQueries), label: localizer.t.summaryQueryTotal)
            case .technitium:
                guard let client = await servicesStore.technitiumClient(instanceId: instanceId) else { return nil }
                let overview = try await client.getOverview()
                return ServiceSummaryInfo(
                    value: Formatters.formatNumber(overview.totalBlocked),
                    subValue: "/ \(Formatters.formatNumber(overview.totalQueries))",
                    label: localizer.t.technitiumBlockedQueries
                )
            case .beszel:
                guard let client = await servicesStore.beszelClient(instanceId: instanceId) else { return nil }
                let response = try await client.getSystems()
                let online = response.items.filter { $0.isOnline }.count
                return ServiceSummaryInfo(value: "\(online)", subValue: "/ \(response.items.count)", label: localizer.t.summarySystemsOnline)
            case .healthchecks:
                guard let client = await servicesStore.healthchecksClient(instanceId: instanceId) else { return nil }
                let checks = try await client.listChecks()
                let healthy = checks.filter { $0.status == "up" || $0.status == "grace" }.count
                return ServiceSummaryInfo(value: "\(healthy)", subValue: "/ \(checks.count)", label: localizer.t.healthchecksChecks)
            case .linuxUpdate:
                guard let client = await servicesStore.linuxUpdateClient(instanceId: instanceId) else { return nil }
                let stats = try await client.getDashboardStats()
                return ServiceSummaryInfo(
                    value: Formatters.formatNumber(stats.totalUpdates),
                    subValue: "/ \(stats.total)",
                    label: localizer.t.linuxUpdateAvailableUpdates
                )
            case .dockhand:
                guard let client = await servicesStore.dockhandClient(instanceId: instanceId) else { return nil }
                let overview = try await client.getQuickOverview(environmentId: nil)
                return ServiceSummaryInfo(
                    value: "\(overview.runningContainers)",
                    subValue: "/ \(overview.totalContainers)",
                    label: localizer.t.dockhandLiveStats
                )
            case .dockmon:
                guard let client = await servicesStore.dockmonClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: "\(summary.runningContainers)",
                    subValue: "/ \(summary.totalContainers)",
                    label: localizer.t.dockmonContainers
                )
            case .komodo:
                guard let client = await servicesStore.komodoClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: "\(summary.runningContainers)",
                    subValue: "/ \(summary.totalContainers)",
                    label: localizer.t.komodoContainers
                )
            case .maltrail:
                guard let client = await servicesStore.maltrailClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: Formatters.formatNumber(summary.latestCount),
                    subValue: summary.latestDayLabel,
                    label: localizer.t.maltrailFindings
                )
            case .uptimeKuma:
                guard let client = await servicesStore.uptimeKumaClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: "\(summary.up)",
                    subValue: "/ \(summary.total)",
                    label: localizer.t.uptimeKumaMonitors
                )
            case .craftyController:
                guard let client = await servicesStore.craftyClient(instanceId: instanceId) else { return nil }
                let servers = try await client.getServers()
                var running = 0
                for server in servers {
                    if let stat = try? await client.getServerStats(serverId: server.serverID), stat.running {
                        running += 1
                    }
                }
                return ServiceSummaryInfo(value: "\(running)", subValue: "/ \(servers.count)", label: localizer.t.craftyRunningServers)
            case .unifiNetwork:
                guard let client = await servicesStore.unifiClient(instanceId: instanceId) else { return nil }
                let dashboard = try await client.getDashboard()
                return ServiceSummaryInfo(
                    value: "\(dashboard.onlineDevices)",
                    subValue: "/ \(dashboard.totalDevices)",
                    label: localizer.t.unifiOnlineDevices
                )
            case .gitea:
                guard let client = await servicesStore.giteaClient(instanceId: instanceId) else { return nil }
                let allRepos = try await client.getUserRepos()
                return ServiceSummaryInfo(value: "\(allRepos.count)", label: localizer.t.giteaRepos)
            case .nginxProxyManager:
                guard let client = await servicesStore.npmClient(instanceId: instanceId) else { return nil }
                let report = try await client.getHostReport()
                return ServiceSummaryInfo(value: "\(report.proxy)", subValue: "/ \(report.total)", label: localizer.t.npmProxyHosts)
            case .pangolin:
                guard let client = await servicesStore.pangolinClient(instanceId: instanceId) else { return nil }
                let summary = try await client.aggregateSummary()
                return ServiceSummaryInfo(
                    value: "\(summary.sites)",
                    subValue: "/ \(summary.clients)",
                    label: localizer.t.pangolinSitesClientsLabel
                )
            case .patchmon:
                guard let client = await servicesStore.patchmonClient(instanceId: instanceId) else { return nil }
                let response = try await client.getHosts()
                let securityUpdates = response.hosts.reduce(0) { $0 + $1.securityUpdatesCount }
                let totalHosts = response.total ?? response.hosts.count
                return ServiceSummaryInfo(value: "\(securityUpdates)", subValue: "/ \(totalHosts)", label: localizer.t.patchmonSecurity)
            case .jellystat:
                guard let client = await servicesStore.jellystatClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getWatchSummary(days: 7)
                return ServiceSummaryInfo(value: formatWatchTime(summary.totalHours), label: localizer.t.jellystatWatchTimeHome)
            case .plex:
                guard let client = await servicesStore.plexClient(instanceId: instanceId) else { return nil }
                let libs = try await client.getLibraries()
                let totalItems = libs.reduce(0) { $0 + $1.itemCount }
                return ServiceSummaryInfo(value: Formatters.formatNumber(totalItems), label: localizer.t.plexTotalItems)
            case .wakapi:
                guard let client = await servicesStore.wakapiClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary(interval: "today")
                let total = summary.effectiveGrandTotal
                let hours = Double(total.hours ?? 0) + Double(total.minutes ?? 0) / 60.0
                let timeStr = formatWatchTime(hours)
                return ServiceSummaryInfo(value: timeStr, label: localizer.t.wakapiCodedToday)
            case .proxmox:
                guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else { return nil }
                let nodes = try await client.getNodes()
                let inventory = await client.loadInventory(nodes: nodes)
                let vms = inventory.vmsByNode.values.joined().filter { !$0.isTemplate }
                let lxcs = inventory.lxcsByNode.values.joined().filter { !$0.isTemplate }
                let totalGuests = vms.count + lxcs.count
                let totalRunning = vms.filter(\.isRunning).count + lxcs.filter(\.isRunning).count
                let label = inventory.missing.isEmpty
                    ? localizer.t.proxmoxGuestsRunning
                    : localizer.t.proxmoxGuestsRunning + " · " + localizer.t.proxmoxPartialInventory
                return ServiceSummaryInfo(
                    value: "\(totalRunning)",
                    subValue: "/ \(totalGuests)",
                    label: label
                )
            case .unraid:
                guard let client = await servicesStore.unraidClient(instanceId: instanceId) else { return nil }
                let snapshot = try await client.getDashboardSnapshot(full: false)
                return ServiceSummaryInfo(
                    value: snapshot.array?.state ?? "—",
                    subValue: snapshot.usage,
                    label: String(format: localizer.t.unraidRunning, snapshot.running)
                )
            case .truenas:
                guard let client = await servicesStore.truenasClient(instanceId: instanceId) else { return nil }
                let snapshot = try await client.getDashboardSnapshot()
                return ServiceSummaryInfo(
                    value: "\(snapshot.healthyPoolCount)",
                    subValue: "/ \(snapshot.pools.count)",
                    label: localizer.t.truenasHealthyPools
                )
            case .homeAssistant:
                guard let client = await servicesStore.homeAssistantClient(instanceId: instanceId) else { return nil }
                let snapshot = try await client.getDashboardSnapshot()
                return ServiceSummaryInfo(
                    value: snapshot.name,
                    subValue: snapshot.version,
                    label: String(format: localizer.t.haCount, "\(snapshot.entities.count)")
                )
            case .immich:
                guard let client = await servicesStore.immichClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                let photos = summary.assets?.images.map(Formatters.formatNumber) ?? "—"
                let videos = summary.assets?.videos.map(Formatters.formatNumber) ?? "—"
                return ServiceSummaryInfo(
                    value: summary.version,
                    subValue: summary.serverUsage.map { Formatters.formatBytes(Double($0)) },
                    label: String(format: localizer.t.immichPhotosCount, photos) + " · " +
                        String(format: localizer.t.immichVideosCount, videos)
                )
            case .paperless:
                guard let client = await servicesStore.paperlessClient(instanceId: instanceId) else { return nil }
                let statistics = try await client.getStatistics()
                var label = localizer.t.paperlessDocuments
                if let inbox = statistics.inbox, inbox > 0 {
                    label += " · " + String(format: localizer.t.paperlessInboxCount, Formatters.formatNumber(inbox))
                }
                return ServiceSummaryInfo(value: Formatters.formatNumber(statistics.total), label: label)
            case .linkding:
                guard let client = await servicesStore.linkdingClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: summary.username ?? "—",
                    label: String(format: localizer.t.linkdingSummary,
                                  Formatters.formatNumber(summary.active),
                                  Formatters.formatNumber(summary.tags))
                )
            case .audiobookshelf:
                guard let client = await servicesStore.audiobookshelfClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: summary.username,
                    label: String(format: localizer.t.audiobookshelfSummary,
                                  Formatters.formatNumber(summary.libraries),
                                  summary.total.map(Formatters.formatNumber) ?? "—")
                )
            case .changedetection:
                guard let client = await servicesStore.changedetectionClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: summary.info.version,
                    label: String(format: localizer.t.changedetectionSummary,
                                  Formatters.formatNumber(summary.info.watchCount),
                                  Formatters.formatNumber(summary.errorCount))
                )
            case .vikunja:
                guard let client = await servicesStore.vikunjaClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: summary.version,
                    label: summary.forbidden ? localizer.t.vikunjaForbidden : String(format: localizer.t.vikunjaSummary,
                                  Formatters.formatNumber(summary.projects.count),
                                  Formatters.formatNumber(summary.openCount))
                )
            case .miniflux:
                guard let client = await servicesStore.minifluxClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: summary.username,
                    label: String(format: localizer.t.minifluxSummary,
                                  Formatters.formatNumber(summary.feeds),
                                  Formatters.formatNumber(summary.unread))
                )
            case .navidrome:
                guard let client = await servicesStore.navidromeClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: summary.username,
                    label: String(format: localizer.t.navidromeSummary,
                                  Formatters.formatNumber(summary.artists),
                                  Formatters.formatNumber(summary.albums))
                )
            case .gotify:
                guard let client = await servicesStore.gotifyClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                return ServiceSummaryInfo(
                    value: summary.version,
                    label: String(format: localizer.t.gotifySummary,
                                  Formatters.formatNumber(summary.applications),
                                  Formatters.formatNumber(summary.messages))
                )
            case .mealie:
                guard let client = await servicesStore.mealieClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                let label = String(format: localizer.t.mealieSummary,
                                   Formatters.formatNumber(summary.statistics.totalCategories))
                return ServiceSummaryInfo(
                    value: Formatters.formatNumber(summary.statistics.totalRecipes),
                    label: [label, summary.version].compactMap { $0 }.joined(separator: " · ")
                )
            case .jellyfin:
                guard let client = await servicesStore.jellyfinClient(instanceId: instanceId) else { return nil }
                let summary = try await client.getSummary()
                let movies = summary.counts?.movies.map(Formatters.formatNumber) ?? "—"
                let series = summary.counts?.series.map(Formatters.formatNumber) ?? "—"
                return ServiceSummaryInfo(
                    value: summary.info.name ?? ServiceType.jellyfin.displayName,
                    subValue: summary.info.version,
                    label: String(format: localizer.t.jellyfinMoviesCount, movies) + " · " +
                        String(format: localizer.t.jellyfinSeriesCount, series)
                )
            case .pterodactyl:
                guard let client = await servicesStore.pterodactylClient(instanceId: instanceId) else { return nil }
                let servers = try await client.getServers()
                let running = await countRunningPterodactylServers(servers, client: client)
                return ServiceSummaryInfo(value: "\(running)", subValue: "/ \(servers.count)", label: localizer.t.pterodactylRunningServers)
            case .calagopus:
                guard let client = await servicesStore.calagopusClient(instanceId: instanceId) else { return nil }
                let servers = try await client.getServers()
                let running = await countRunningCalagopusServers(servers, client: client)
                return ServiceSummaryInfo(value: "\(running)", subValue: "/ \(servers.count)", label: localizer.t.calagopusRunningServers)
            default:
                return nil
            }
        } catch {
            return nil
        }
    }

    private func formatWatchTime(_ hours: Double) -> String {
        if hours == 0 {
            return "0m"
        }
        if hours > 0, hours < 1 {
            let minutes = Int((hours * 60).rounded(.down))
            if minutes <= 0 {
                return "<1m"
            }
            return "\(minutes)m"
        }
        if hours >= 100 {
            return String(format: "%.0fh", hours)
        }
        return String(format: "%.1fh", hours)
    }

    private func countRunningPterodactylServers(_ servers: [PterodactylServer], client: PterodactylAPIClient) async -> Int {
        var total = 0
        for batch in chunk(servers, size: 4) {
            total += await withTaskGroup(of: Bool.self, returning: Int.self) { group in
                for server in batch {
                    group.addTask {
                        guard !server.isSuspended && !server.isInstalling else { return false }
                        if let resources = try? await client.getServerResources(identifier: server.identifier) {
                            return !resources.isSuspended && resources.currentState == "running"
                        }
                        return server.status == "running"
                    }
                }

                var running = 0
                for await value in group where value {
                    running += 1
                }
                return running
            }
        }
        return total
    }

    private func countRunningCalagopusServers(_ servers: [CalagopusServer], client: CalagopusAPIClient) async -> Int {
        var total = 0
        for batch in chunk(servers, size: 4) {
            total += await withTaskGroup(of: Bool.self, returning: Int.self) { group in
                for server in batch {
                    group.addTask {
                        guard !server.isSuspended else { return false }
                        if let resources = try? await client.getServerResources(uuidShort: server.uuidShort) {
                            return resources.state == "running"
                        }
                        return server.status == "running"
                    }
                }

                var running = 0
                for await value in group where value {
                    running += 1
                }
                return running
            }
        }
        return total
    }

    private func chunk<T>(_ items: [T], size: Int) -> [[T]] {
        guard size > 0 else { return [items] }
        return stride(from: 0, to: items.count, by: size).map { index in
            Array(items[index ..< min(index + size, items.count)])
        }
    }
}

private struct HomeServiceRoute: Hashable {
    let type: ServiceType
    let instanceId: UUID
}

struct ServiceSummaryInfo {
    let value: String
    let subValue: String?
    let label: String

    init(value: String, subValue: String? = nil, label: String) {
        self.value = value
        self.subValue = subValue
        self.label = label
    }
}

extension StatusTone {
    /// Result of the last reachability check, `nil` while there is none.
    init(reachable: Bool?) {
        switch reachable {
        case true?:  self = .ok
        case false?: self = .error
        case nil:    self = .unknown
        }
    }
}

/// How many instances answer, and where the ones that do not are in the list below.
struct InstancesOverview: View {
    let tones: [StatusTone]
    @Environment(Localizer.self) private var localizer

    var body: some View {
        let online = tones.filter { $0 == .ok }.count
        let offlineLabel = "\(tones.filter { $0 == .error }.count) \(localizer.t.statusUnreachable)"
        let pendingLabel = "\(tones.filter { $0 == .unknown }.count) \(localizer.t.statusVerifying)"
        let hasOffline = tones.contains(.error)
        let hasPending = tones.contains(.unknown)
        let description = [
            "\(online) \(localizer.t.statusOnline)",
            hasOffline ? offlineLabel : nil,
            hasPending ? pendingLabel : nil
        ].compactMap { $0 }.joined(separator: ", ")

        HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(online, format: .number)
                    .font(.largeTitle.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.text)
                    .contentTransition(.numericText())
                Text("/ \(tones.count)")
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
                Text(localizer.t.statusOnline)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(1)
                    .padding(.leading, 4)
            }
            .accessibilityHidden(true)
            StatusRail(tones: tones, description: description)
            if hasOffline || hasPending {
                HStack(spacing: AppTheme.tileSpacing) {
                    if hasOffline {
                        ToneBadge(tone: .error, label: offlineLabel)
                    }
                    if hasPending {
                        ToneBadge(tone: .unknown, label: pendingLabel)
                    }
                }
                .accessibilityHidden(true)
            }
        }
    }
}

/// Shortcut to the Tailscale app, or the confirmation that the tunnel is up.
struct TailscaleCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let isConnected: Bool
    @Environment(Localizer.self) private var localizer

    // The regular logo is black and would disappear on a dark tile.
    private var iconURL: URL? {
        URL(string: "https://cdn.jsdelivr.net/gh/selfhst/icons/png/tailscale\(colorScheme == .dark ? "-light" : "").png")
    }

    var body: some View {
        Button {
            HapticManager.medium()
            if let url = URL(string: "tailscale://app") {
                UIApplication.shared.open(url, options: [:]) { success in
                    if !success, let appStoreUrl = URL(string: "https://apps.apple.com/app/tailscale/id1475387142") {
                        UIApplication.shared.open(appStoreUrl)
                    }
                }
            }
        } label: {
            PanelRow(
                title: isConnected ? localizer.t.tailscaleConnected : localizer.t.tailscaleOpen,
                detail: isConnected ? localizer.t.tailscaleSecure : localizer.t.tailscaleOpenDesc
            ) {
                AsyncImage(url: iconURL) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(width: 26, height: 26)
                    } else {
                        Image(systemName: "network.badge.shield.half.filled")
                            .font(.body)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .frame(width: 40, height: 40)
                .iconTileBackground()
                .accessibilityHidden(true)
            } trailing: {
                if isConnected {
                    StatusDot(tone: .ok, label: localizer.t.statusOnline)
                } else {
                    Tag(localizer.t.tailscaleBadge)
                }
            }
            .padding(.horizontal, AppTheme.innerPadding)
            .padding(.vertical, 4)
            .panelSurface()
        }
        .buttonStyle(.plain)
    }
}

/// Order and visibility of the services of a tab.
struct ServiceOrderSheet: View {
    let services: [ServiceType]
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(settingsStore.serviceOrder.filter { services.contains($0) }) { type in
                    row(type)
                        .listRowBackground(AppTheme.surface)
                }
            }
            .navigationTitle(localizer.t.homeReorderServices)
            .navigationBarTitleDisplayMode(.inline)
            .listStyle(.insetGrouped)
            .pageBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localizer.t.done) { dismiss() }
                }
            }
        }
    }

    private func row(_ type: ServiceType) -> some View {
        let isHidden = settingsStore.isServiceHidden(type)
        return HStack(spacing: AppTheme.innerPadding) {
            ServiceIconTile(type: type)
                .opacity(isHidden ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(type.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isHidden ? AppTheme.textMuted : AppTheme.text)
                if isHidden {
                    Tag(localizer.t.settingsHiddenBadge)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                control(
                    isHidden ? "eye.slash" : "eye",
                    label: isHidden ? localizer.t.settingsShowServiceGeneric : localizer.t.settingsHideServiceGeneric
                ) {
                    settingsStore.toggleServiceVisibility(type)
                }
                control("chevron.up", label: localizer.t.settingsMoveUp) {
                    settingsStore.moveService(type, offset: -1, within: services)
                }
                .disabled(!settingsStore.canMoveService(type, offset: -1, within: services))
                control("chevron.down", label: localizer.t.settingsMoveDown) {
                    settingsStore.moveService(type, offset: 1, within: services)
                }
                .disabled(!settingsStore.canMoveService(type, offset: 1, within: services))
            }
        }
    }

    private func control(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            HapticManager.light()
        } label: {
            Image(systemName: icon)
                .font(.subheadline.weight(.medium))
                .frame(width: 40, height: AppTheme.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

/// A configured instance: logo and state on top, then name, figure and what the figure counts.
private struct InstanceCard: View {
    let type: ServiceType
    let label: String
    let reachable: Bool?
    let isPinging: Bool
    let summary: ServiceSummaryInfo?
    let isSummaryLoading: Bool
    @Environment(Localizer.self) private var localizer
    let onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(alignment: .top) {
                ServiceIconTile(type: type)
                Spacer(minLength: AppTheme.tileSpacing)
                state
            }

            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.text)
                .lineLimit(1)

            Spacer(minLength: 0)
            figures
        }
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
        .padding(AppTheme.innerPadding)
        .panelSurface(highlight: reachable == false ? AppTheme.danger.opacity(0.45) : nil)
        .task {
            if reachable == nil, !isPinging {
                onRefresh()
            }
        }
    }

    @ViewBuilder
    private var state: some View {
        if reachable == false {
            Button(action: onRefresh) {
                Group {
                    if isPinging {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isPinging)
            // The target is larger than the drawing: keep the symbol on the corner of the card.
            .padding(.top, -10)
            .padding(.trailing, -10)
            .accessibilityLabel(localizer.t.refresh)
        } else {
            StatusDot(
                tone: reachable == true ? .ok : .unknown,
                label: reachable == true ? localizer.t.statusOnline : localizer.t.statusVerifying
            )
            .padding(4)
        }
    }

    @ViewBuilder
    private var figures: some View {
        if reachable == false {
            ToneBadge(tone: .error, label: localizer.t.statusUnreachable)
        } else if let summary {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(summary.value)
                        .font(.title2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppTheme.text)
                        .contentTransition(.numericText())
                    if let sub = summary.subValue {
                        Text(sub)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)

                Text(summary.label.sentenceCased())
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(2)
            }
        } else if reachable == nil || isSummaryLoading {
            VStack(alignment: .leading, spacing: 6) {
                SkeletonLoader(height: 22)
                    .frame(width: 64)
                SkeletonLoader(height: 10)
                    .frame(width: 96)
            }
        } else {
            Text(localizer.t.statusOnline)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
        }
    }
}

/// A service without instances: smaller, so it does not compete with the ones in use.
struct ConnectServiceCard: View {
    let type: ServiceType

    var body: some View {
        HStack(spacing: AppTheme.tileSpacing) {
            ServiceIconTile(type: type, size: 32)
            Text(type.displayName)
                .font(.footnote.weight(.medium))
                .foregroundStyle(AppTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "plus")
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.textMuted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AppTheme.innerPadding)
        .frame(minHeight: 56)
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous)
                .strokeBorder(AppTheme.border, lineWidth: 1)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Reusable Components

struct ServiceIconView: View {
    let type: ServiceType
    let size: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    private var candidates: [URL] { type.iconCandidates }
    private var localAssetName: String { type.localIconAssetName }

    /// Logos with black parts disappear on a dark tile: these have a variant for it.
    private var darkVariant: URL? {
        guard colorScheme == .dark, type == .proxmox else { return nil }
        return URL(string: "https://cdn.jsdelivr.net/gh/selfhst/icons/png/proxmox-light.png")
    }

    var body: some View {
        Group {
            if let darkVariant {
                AsyncImage(url: darkVariant) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .renderingMode(.original)
                            .scaledToFit()
                    } else {
                        fallbackView
                    }
                }
            } else if type == .truenas, let primary = candidates.first {
                primaryIconView(primary)
            } else if let local = UIImage(named: localAssetName) {
                Image(uiImage: local)
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
            } else {
                if let primary = candidates.first {
                    primaryIconView(primary)
                } else {
                    fallbackView
                }
            }
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private func primaryIconView(_ url: URL) -> some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
            case .failure:
                if candidates.count > 1 {
                    secondaryIconView
                } else {
                    fallbackView
                }
            case .empty:
                fallbackView
            @unknown default:
                fallbackView
            }
        }
        .id(url.absoluteString)
    }

    @ViewBuilder
    private var secondaryIconView: some View {
        if candidates.count > 1 {
            AsyncImage(url: candidates[1]) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .renderingMode(.original)
                        .scaledToFit()
                case .failure:
                    fallbackView
                case .empty:
                    fallbackView
                @unknown default:
                    fallbackView
                }
            }
            .id(candidates[1].absoluteString)
        } else {
            fallbackView
        }
    }

    private var fallbackView: some View {
        Image(systemName: type.symbolName)
            .font(.system(size: size * 0.6))
            .foregroundStyle(type.colors.primary)
    }
}
