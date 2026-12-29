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

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
    private let tailscaleIconURL = URL(string: "https://cdn.jsdelivr.net/gh/selfhst/icons/png/tailscale.png")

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

    private var gridEntries: [ServiceGridEntry] {
        visibleTypes.flatMap { type -> [ServiceGridEntry] in
            let instances = servicesStore.instances(for: type)
            if instances.isEmpty {
                return [ServiceGridEntry.disconnected(type: type)]
            }
            return instances.map { instance in
                ServiceGridEntry.connected(type: type, instance: instance)
            }
        }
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
            ScrollView {
                LazyVStack(spacing: 0) {
                    headerSection
                    if (hasUnreachableService || servicesStore.isTailscaleConnected) && !suppressTailscaleSection {
                        tailscaleSection
                    }
                    serviceGrid
                    footerSection
                }
                .padding(.horizontal, 16)
            }
            .background(AppTheme.background)
            .navigationBarHidden(true)
            .sheet(item: $showLogin) { type in
                ServiceLoginView(serviceType: type)
            }
            .sheet(isPresented: $showingServiceOrder) {
                ServiceOrderSheet()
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

    private var headerSection: some View {
        HStack {
            Text(localizer.t.launcherTitle)
                .font(.largeTitle)
                .fontWeight(.heavy)
                .foregroundStyle(.primary)

            Spacer()

            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.fill")
                        .font(.caption2)
                        .accessibilityHidden(true)
                    Text("\(connectedHomeCount)")
                        .font(.subheadline.bold())
                }
                .foregroundStyle(AppTheme.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .glassCard(cornerRadius: 20, tint: AppTheme.accent.opacity(0.15))

                Button {
                    HapticManager.light()
                    showingServiceOrder = true
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.subheadline.bold())
                        .foregroundStyle(AppTheme.accent)
                        .frame(width: 36, height: 36)
                        .background(AppTheme.accent.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localizer.t.homeReorderServices)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 16)
    }

    private var tailscaleSection: some View {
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
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AppTheme.surface.opacity(0.95))
                        .frame(width: 44, height: 44)

                    AsyncImage(url: tailscaleIconURL) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                                .frame(width: 26, height: 26)
                        case .failure:
                            Image(systemName: servicesStore.isTailscaleConnected ? "shield.checkered" : "network.badge.shield.half.filled")
                                .font(.title3)
                                .foregroundStyle(servicesStore.isTailscaleConnected ? AppTheme.running : AppTheme.textMuted)
                        case .empty:
                            ProgressView()
                                .scaleEffect(0.7)
                        @unknown default:
                            EmptyView()
                        }
                    }
                    .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(servicesStore.isTailscaleConnected ? localizer.t.tailscaleConnected : localizer.t.tailscaleOpen)
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)

                    Text(servicesStore.isTailscaleConnected ? localizer.t.tailscaleSecure : localizer.t.tailscaleOpenDesc)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }

                Spacer(minLength: 0)

                if servicesStore.isTailscaleConnected {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(AppTheme.running)
                        .font(.title3)
                        .accessibilityHidden(true)
                } else {
                    HStack(spacing: 4) {
                        Text(localizer.t.tailscaleBadge)
                            .font(.caption2.bold())
                            .foregroundStyle(AppTheme.textMuted)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.gray.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .glassCard(tint: servicesStore.isTailscaleConnected ? AppTheme.running.opacity(0.05) : nil)
        }
        .buttonStyle(.plain)
        .padding(.bottom, 16)
    }

    private var serviceGrid: some View {
        GlassGroup(spacing: 16) {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(gridEntries) { entry in
                    switch entry {
                    case .disconnected(let type):
                        Button {
                            HapticManager.medium()
                            showLogin = type
                        } label: {
                            ServiceCardContent(
                                type: type,
                                label: type.displayName,
                                isConnected: false,
                                isPreferred: false,
                                reachable: nil,
                                isPinging: false,
                                summary: nil,
                                isSummaryLoading: false,
                                t: localizer.translations
                            )
                        }
                        .buttonStyle(.plain)
                    case .connected(let type, let instance):
                        let isPreferred = servicesStore.preferredInstance(for: type)?.id == instance.id
                        NavigationLink(value: HomeServiceRoute(type: type, instanceId: instance.id)) {
                            ServiceCardContent(
                                type: type,
                                label: instance.displayLabel,
                                isConnected: true,
                                isPreferred: isPreferred,
                                reachable: servicesStore.reachability(for: instance.id),
                                isPinging: servicesStore.isPinging(instanceId: instance.id),
                                summary: summaryData[instance.id],
                                isSummaryLoading: summaryData[instance.id] == nil && summaryLoading,
                                t: localizer.translations
                            ) {
                                Task { await servicesStore.checkReachability(for: instance.id) }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var footerSection: some View {
        Text("\(localizer.t.launcherServices) • \(connectedHomeCount) \(localizer.t.launcherConnected.sentenceCased())")
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
            .frame(maxWidth: .infinity)
            .padding(.top, 28)
            .padding(.bottom, 40)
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
                let warning = inventory.missing.isEmpty ? "" : " ⚠︎"
                return ServiceSummaryInfo(
                    value: "\(totalRunning)",
                    subValue: "/ \(totalGuests)\(warning)",
                    label: localizer.t.proxmoxGuestsRunning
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

private enum ServiceGridEntry: Identifiable {
    case disconnected(type: ServiceType)
    case connected(type: ServiceType, instance: ServiceInstance)

    var id: String {
        switch self {
        case .disconnected(let type):
            return "disconnected-\(type.rawValue)"
        case .connected(_, let instance):
            return "connected-\(instance.id.uuidString)"
        }
    }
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

private struct ServiceOrderSheet: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(settingsStore.serviceOrder.filter { ServiceType.homeServices.contains($0) }) { type in
                    let isHidden = settingsStore.isServiceHidden(type)
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(type.displayName)
                                .font(.body.weight(.semibold))
                            if isHidden {
                                Text(localizer.t.settingsHiddenBadge)
                                    .font(.caption2.bold())
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.secondary.opacity(0.12), in: Capsule())
                            }
                        }
                        Spacer()
                        HStack(spacing: 12) {
                            Button {
                                settingsStore.toggleServiceVisibility(type)
                                HapticManager.light()
                            } label: {
                                Image(systemName: isHidden ? "eye.slash" : "eye")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(isHidden ? localizer.t.settingsShowServiceGeneric : localizer.t.settingsHideServiceGeneric)

                            Button {
                                settingsStore.moveService(type, offset: -1, within: ServiceType.homeServices)
                                HapticManager.light()
                            } label: {
                                Image(systemName: "chevron.up")
                            }
                            .buttonStyle(.borderless)
                            .disabled(!settingsStore.canMoveService(type, offset: -1, within: ServiceType.homeServices))
                            .accessibilityLabel(localizer.t.settingsMoveUp)

                            Button {
                                settingsStore.moveService(type, offset: 1, within: ServiceType.homeServices)
                                HapticManager.light()
                            } label: {
                                Image(systemName: "chevron.down")
                            }
                            .buttonStyle(.borderless)
                            .disabled(!settingsStore.canMoveService(type, offset: 1, within: ServiceType.homeServices))
                            .accessibilityLabel(localizer.t.settingsMoveDown)
                        }
                    }
                }
            }
            .navigationTitle(localizer.t.homeReorderServices)
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localizer.t.done) { dismiss() }
                }
            }
        }
    }
}

private struct ServiceCardContent: View {
    @Environment(\.colorScheme) private var colorScheme

    let type: ServiceType
    let label: String
    let isConnected: Bool
    let isPreferred: Bool
    let reachable: Bool?
    let isPinging: Bool
    let summary: ServiceSummaryInfo?
    let isSummaryLoading: Bool
    let t: Translations
    var onRefresh: (() -> Void)? = nil
    
    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
    }

    private var defaultCardTint: Color? {
        if isConnected && reachable == false {
            return type.colors.primary.opacity(0.06)
        }
        return nil
    }

    private var cardGradient: LinearGradient {
        let dark = colorScheme == .dark
        let topAlpha: Double = dark ? (reachable == false ? 0.11 : 0.07) : (reachable == false ? 0.08 : 0.05)
        let bottomAlpha: Double = dark ? (reachable == false ? 0.04 : 0.015) : (reachable == false ? 0.025 : 0.01)
        return LinearGradient(
            colors: [
                type.colors.primary.opacity(topAlpha),
                type.colors.dark.opacity(bottomAlpha),
                Color.clear
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var cardBorderColor: Color {
        let dark = colorScheme == .dark
        if reachable == false {
            return type.colors.primary.opacity(dark ? 0.9 : 0.76)
        }
        if !isConnected {
            return type.colors.primary.opacity(dark ? 0.62 : 0.5)
        }
        return type.colors.primary.opacity(dark ? 0.74 : 0.6)
    }

    private var cardGlassTint: Color? {
        let dark = colorScheme == .dark
        if reachable == false {
            return type.colors.primary.opacity(dark ? 0.08 : 0.06)
        }
        return type.colors.primary.opacity(dark ? 0.05 : 0.03)
    }

    var body: some View {
        let cardCore = VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ServiceIconView(type: type, size: 34)
                .frame(width: 56, height: 56)
                .background(type.colors.bg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)

                Spacer(minLength: 6)

                if isConnected && reachable == true, let summary {
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(summary.value)
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .foregroundStyle(type.colors.primary)
                            if let sub = summary.subValue {
                                Text(sub)
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                        Text(summary.label.sentenceCased())
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(2)
                            .minimumScaleFactor(0.72)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .frame(maxWidth: 122, alignment: .trailing)
                } else if isConnected && reachable == true && isSummaryLoading {
                    SkeletonLoader(height: 16, cornerRadius: 4)
                        .frame(width: 60)
                } else if isConnected && reachable == false, let onRefresh {
                    Button(action: onRefresh) {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.bold())
                            .foregroundStyle(type.colors.primary)
                            .frame(width: 36, height: 36)
                            .background(type.colors.primary.opacity(0.1), in: Circle())
                            .rotationEffect(.degrees(isPinging ? 360 : 0))
                            .animation(isPinging ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: isPinging)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t.refresh)
                } else if isConnected && reachable == nil {
                    ProgressView()
                        .controlSize(.small)
                        .tint(type.colors.primary)
                }
            }
            .padding(.bottom, 10)

            Text(label)
                .font(.body.bold())
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                statusBadge



            }
        }
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .leading)
        .padding(14)
        .contentShape(Rectangle())

        cardCore
            .glassCard(tint: defaultCardTint)
        .task {
            if isConnected, reachable == nil, !isPinging {
                onRefresh?()
            }
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if !isConnected {
            HStack(spacing: 5) {
                Text(t.launcherTapToConnect)
                    .font(.caption2.bold())
                    .foregroundStyle(AppTheme.textMuted)
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.gray.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else if reachable == false {
            HStack(spacing: 5) {
                Circle().fill(Color.red).frame(width: 6, height: 6)
                Text(t.statusUnreachable)
                    .font(.caption2.bold())
                    .foregroundStyle(Color.red)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else if reachable == true {
            HStack(spacing: 5) {
                Circle().fill(Color.green).frame(width: 6, height: 6)
                Text(t.statusOnline)
                    .font(.caption2.bold())
                    .foregroundStyle(Color.green)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            HStack(spacing: 5) {
                Circle().fill(AppTheme.info).frame(width: 6, height: 6)
                Text(t.statusVerifying)
                    .font(.caption2.bold())
                    .foregroundStyle(AppTheme.info)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(AppTheme.info.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

// MARK: - Reusable Components

struct ServiceIconView: View {
    let type: ServiceType
    let size: CGFloat

    private var candidates: [URL] { type.iconCandidates }
    private var localAssetName: String { type.localIconAssetName }

    var body: some View {
        Group {
            if type == .truenas, let primary = candidates.first {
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
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                if type == .truenas {
                    Color.clear
                } else if candidates.count > 1 {
                    secondaryIconView
                } else {
                    fallbackView
                }
            case .empty:
                if type == .truenas {
                    Color.clear
                } else {
                    fallbackView
                }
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
