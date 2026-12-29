import SwiftUI

struct MediaDashboardView: View {
    @Environment(ServicesStore.self) private var servicesStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(Localizer.self) private var localizer

    @AppStorage("homelab_media_arr_tutorial_dismissed") private var hasDismissedTutorial = false
    @State private var quickSetupType: ServiceType?

    @State private var showingMediaServiceOrder = false
    @State private var cardPreviewsByInstanceId: [UUID: MediaCardPreviewData] = [:]
    @State private var previewLoadingIds: Set<UUID> = []
    @State private var previewErrorIds: Set<UUID> = []
    @State private var previewLastLoadedAt: [UUID: Date] = [:]

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: AppTheme.gridSpacing, alignment: .top)]
    private let previewMinRefreshInterval: TimeInterval = 90

    private var hiddenServiceKeys: Set<String> {
        settingsStore.hiddenServices
    }

    private var mediaServices: [ServiceType] {
        settingsStore.serviceOrder.filter { ServiceType.mediaServices.contains($0) && !hiddenServiceKeys.contains($0.rawValue) }
    }

    private var configuredMediaServices: [ServiceType] {
        mediaServices.filter { servicesStore.hasInstances(for: $0) }
    }

    private var unconfiguredMediaServices: [ServiceType] {
        mediaServices.filter { !servicesStore.hasInstances(for: $0) }
    }

    private var connectedEntries: [(type: ServiceType, instance: ServiceInstance)] {
        mediaServices.flatMap { type in
            servicesStore.instances(for: type).map { (type: type, instance: $0) }
        }
    }

    private var hasUnreachableMediaService: Bool {
        configuredMediaServices
            .flatMap { servicesStore.instances(for: $0) }
            .contains { servicesStore.reachability(for: $0.id) == false }
    }

    private var suppressTailscaleSection: Bool {
        !servicesStore.instances(for: .pangolin).isEmpty && servicesStore.isTailscaleConnected
    }

    private var arr: ArrStrings {
        localizer.arr
    }

    private func previewState(for instanceId: UUID) -> MediaCardPreviewState {
        MediaCardPreviewState(
            preview: cardPreviewsByInstanceId[instanceId],
            isLoading: previewLoadingIds.contains(instanceId),
            hasError: previewErrorIds.contains(instanceId)
        )
    }

    @MainActor
    private func requestCardPreview(for instance: ServiceInstance, force: Bool = false) async {
        guard servicesStore.reachability(for: instance.id) != false else { return }
        if previewLoadingIds.contains(instance.id) { return }

        if !force,
           let lastLoaded = previewLastLoadedAt[instance.id],
           Date().timeIntervalSince(lastLoaded) < previewMinRefreshInterval,
           cardPreviewsByInstanceId[instance.id] != nil {
            return
        }

        previewLoadingIds.insert(instance.id)
        previewErrorIds.remove(instance.id)
        defer { previewLoadingIds.remove(instance.id) }

        do {
            let preview = try await loadCardPreview(for: instance)
            cardPreviewsByInstanceId[instance.id] = preview
            previewLastLoadedAt[instance.id] = Date()
            previewErrorIds.remove(instance.id)
        } catch {
            if cardPreviewsByInstanceId[instance.id] == nil {
                previewErrorIds.insert(instance.id)
            }
        }
    }

    private func loadCardPreview(for instance: ServiceInstance) async throws -> MediaCardPreviewData {
        switch instance.type {
        case .qbittorrent:
            guard let client = await servicesStore.qbittorrentClient(instanceId: instance.id) else {
                throw APIError.notConfigured
            }
            let transfer = try await client.getTransferInfo()
            return MediaCardPreviewData(
                headline: transfer.connection_status.capitalized,
                metrics: [
                    MediaCardPreviewMetric(label: arr.download, value: "\(Formatters.formatBytes(Double(transfer.dl_info_speed)))/s"),
                    MediaCardPreviewMetric(label: arr.upload, value: "\(Formatters.formatBytes(Double(transfer.up_info_speed)))/s"),
                    MediaCardPreviewMetric(label: arr.dhtLabel, value: "\(transfer.dht_nodes ?? 0)")
                ]
            )
        case .radarr:
            guard let client = await servicesStore.radarrClient(instanceId: instance.id) else {
                throw APIError.notConfigured
            }
            async let statusTask = client.getSystemStatus()
            async let queueTask = client.getQueue()
            async let healthTask = client.getHealthMessages()
            async let upcomingTask = client.getUpcomingTitles(limit: 8)
            let status = try await statusTask
            let queue = try await queueTask
            let health = try await healthTask
            let upcoming = try await upcomingTask
            return MediaCardPreviewData(
                headline: "v\(status.version) · \(status.displayBranch)",
                metrics: [
                    MediaCardPreviewMetric(label: arr.download, value: "\(queue.totalRecords)"),
                    MediaCardPreviewMetric(label: arr.health, value: "\(health.count)"),
                    MediaCardPreviewMetric(label: arr.upcoming, value: "\(upcoming.count)")
                ]
            )
        case .sonarr:
            guard let client = await servicesStore.sonarrClient(instanceId: instance.id) else {
                throw APIError.notConfigured
            }
            async let statusTask = client.getSystemStatus()
            async let queueTask = client.getQueue()
            async let healthTask = client.getHealthMessages()
            async let upcomingTask = client.getUpcomingTitles(limit: 8)
            let status = try await statusTask
            let queue = try await queueTask
            let health = try await healthTask
            let upcoming = try await upcomingTask
            return MediaCardPreviewData(
                headline: "v\(status.version) · \(status.displayBranch)",
                metrics: [
                    MediaCardPreviewMetric(label: arr.download, value: "\(queue.totalRecords)"),
                    MediaCardPreviewMetric(label: arr.health, value: "\(health.count)"),
                    MediaCardPreviewMetric(label: arr.upcoming, value: "\(upcoming.count)")
                ]
            )
        case .lidarr:
            guard let client = await servicesStore.lidarrClient(instanceId: instance.id) else {
                throw APIError.notConfigured
            }
            async let statusTask = client.getSystemStatus()
            async let queueTask = client.getQueue()
            async let healthTask = client.getHealthMessages()
            async let upcomingTask = client.getUpcomingTitles(limit: 8)
            let status = try await statusTask
            let queue = try await queueTask
            let health = try await healthTask
            let upcoming = try await upcomingTask
            return MediaCardPreviewData(
                headline: "v\(status.version) · \(status.displayBranch)",
                metrics: [
                    MediaCardPreviewMetric(label: arr.download, value: "\(queue.totalRecords)"),
                    MediaCardPreviewMetric(label: arr.health, value: "\(health.count)"),
                    MediaCardPreviewMetric(label: arr.upcoming, value: "\(upcoming.count)")
                ]
            )
        case .jellyseerr, .prowlarr, .bazarr, .gluetun, .flaresolverr:
            guard let client = await servicesStore.genericMediaClient(instanceId: instance.id) else {
                throw APIError.notConfigured
            }
            guard let snapshot = await client.serviceSnapshot() else {
                throw APIError.custom("No data")
            }
            return genericPreview(from: snapshot)
        default:
            throw APIError.notConfigured
        }
    }

    private func genericPreview(from snapshot: GenericServiceSnapshot) -> MediaCardPreviewData {
        switch snapshot {
        case .jellyseerr(let data):
            return MediaCardPreviewData(
                headline: data.version.map { "v\($0)" },
                metrics: [
                    MediaCardPreviewMetric(label: arr.requests, value: "\(data.totalRequests)"),
                    MediaCardPreviewMetric(label: arr.pending, value: "\(data.pendingRequests)"),
                    MediaCardPreviewMetric(label: arr.available, value: "\(data.availableRequests)")
                ]
            )
        case .prowlarr(let data):
            return MediaCardPreviewData(
                headline: data.version.map { "v\($0)" },
                metrics: [
                    MediaCardPreviewMetric(label: arr.indexers, value: "\(data.indexers.count)"),
                    MediaCardPreviewMetric(label: arr.apps, value: "\(data.applications.count)"),
                    MediaCardPreviewMetric(label: arr.issues, value: "\(data.unhealthyCount)")
                ]
            )
        case .bazarr(let data):
            let wanted = data.badges.first(where: { $0.label.lowercased() == "wanted" })?.value
            let missing = data.badges.first(where: { $0.label.lowercased() == "missing" })?.value
            let providers = data.badges.first(where: { $0.label.lowercased() == "providers" })?.value
            return MediaCardPreviewData(
                headline: data.version.map { "v\($0)" },
                metrics: [
                    MediaCardPreviewMetric(label: arr.subtitles, value: wanted ?? "0"),
                    MediaCardPreviewMetric(label: arr.issues, value: "\(data.issues.count)"),
                    MediaCardPreviewMetric(label: arr.provider, value: providers ?? missing ?? "0")
                ]
            )
        case .gluetun(let data):
            return MediaCardPreviewData(
                headline: data.vpnProvider ?? data.serverName ?? data.connectionStatus,
                metrics: [
                    MediaCardPreviewMetric(label: arr.statusLabel, value: data.connectionStatus ?? localizer.t.noData),
                    MediaCardPreviewMetric(label: arr.publicIPLabel, value: data.publicIP ?? localizer.t.noData),
                    MediaCardPreviewMetric(label: arr.forwardedPort, value: data.forwardedPort ?? localizer.t.noData)
                ]
            )
        case .flaresolverr(let data):
            return MediaCardPreviewData(
                headline: data.version.map { "v\($0)" } ?? data.message,
                metrics: [
                    MediaCardPreviewMetric(label: arr.sessions, value: "\(data.sessions.count)"),
                    MediaCardPreviewMetric(label: arr.statusLabel, value: data.status ?? localizer.t.noData)
                ]
            )
        }
    }

    @MainActor
    private func prunePreviewCache() {
        let validIds = Set(connectedEntries.map(\.instance.id))

        cardPreviewsByInstanceId = cardPreviewsByInstanceId.filter { validIds.contains($0.key) }
        previewLastLoadedAt = previewLastLoadedAt.filter { validIds.contains($0.key) }
        previewLoadingIds = previewLoadingIds.filter { validIds.contains($0) }
        previewErrorIds = previewErrorIds.filter { validIds.contains($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: AppTheme.gridSpacing) {
                    headerSection

                    if !connectedEntries.isEmpty {
                        InstancesOverview(
                            tones: connectedEntries.map { StatusTone(reachable: servicesStore.reachability(for: $0.instance.id)) },
                            t: localizer.translations
                        )
                    }

                    if !hasDismissedTutorial {
                        tutorialSection
                    }

                    if (hasUnreachableMediaService || servicesStore.isTailscaleConnected) && !suppressTailscaleSection {
                        tailscaleSection
                    }

                    if mediaServices.isEmpty {
                        StateMessage(
                            icon: "play.tv.fill",
                            title: localizer.t.settingsNoInstances,
                            message: localizer.t.settingsAddInstance
                        )
                    } else {
                        serviceGrid
                    }

                    if !unconfiguredMediaServices.isEmpty {
                        quickSetupSection
                    }
                }
                .padding(.horizontal, AppTheme.padding)
                .padding(.bottom, 40)
            }
            .background(AppTheme.background)
            .navigationBarHidden(true)
            .navigationDestination(for: MediaServiceRoute.self) { route in
                mediaServiceDestination(for: route)
            }
            .sheet(item: $quickSetupType) { type in
                ServiceLoginView(serviceType: type)
            }

            .sheet(isPresented: $showingMediaServiceOrder) {
                ServiceOrderSheet(services: ServiceType.mediaServices)
            }
            .onChange(of: connectedEntries.map(\.instance.id)) { _, _ in
                prunePreviewCache()
            }
            .task {
                prunePreviewCache()
            }
        }
    }

    @ViewBuilder
    private func mediaServiceDestination(for route: MediaServiceRoute) -> some View {
        switch route.type {
        case .qbittorrent:
            QbittorrentDashboard(instanceId: route.instanceId)
        case .radarr:
            RadarrDashboard(instanceId: route.instanceId)
        case .sonarr:
            SonarrDashboard(instanceId: route.instanceId)
        case .lidarr:
            LidarrDashboard(instanceId: route.instanceId)
        case .jellyseerr, .prowlarr, .bazarr, .gluetun, .flaresolverr:
            GenericMediaDashboard(serviceType: route.type, instanceId: route.instanceId)
        default:
            EmptyView()
        }
    }

    private var headerSection: some View {
        HStack {
            Text(localizer.t.tabMedia)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(AppTheme.text)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                HapticManager.light()
                showingMediaServiceOrder = true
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

    private var tailscaleSection: some View {
        TailscaleCard(isConnected: servicesStore.isTailscaleConnected, t: localizer.translations)
    }

    private var tutorialSection: some View {
        HomelabPanel(title: arr.tutorialTitle, icon: "sparkles.rectangle.stack", spacing: AppTheme.innerPadding) {
            Text(arr.tutorialBody)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textMuted)

            tutorialRow(icon: "1.circle.fill", text: arr.tutorialStepConnect)
            tutorialRow(icon: "2.circle.fill", text: arr.tutorialStepOpen)
            tutorialRow(icon: "3.circle.fill", text: arr.tutorialStepAutomations)

            HStack(spacing: AppTheme.tileSpacing) {
                if let firstUnconfigured = unconfiguredMediaServices.first {
                    Button {
                        quickSetupType = firstUnconfigured
                    } label: {
                        Label(arr.tutorialActionConfigure, systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.filled)
                }

                Button {
                    hasDismissedTutorial = true
                } label: {
                    Text(arr.tutorialActionDismiss)
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppTheme.text)
                }
                .buttonStyle(.tile)
            }
        }
    }

    private var quickSetupSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(arr.quickSetupTitle)
                .sectionLabel()
            Text(arr.quickSetupSubtitle)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
                .padding(.bottom, 4)

            LazyVGrid(columns: columns, spacing: AppTheme.tileSpacing) {
                ForEach(unconfiguredMediaServices, id: \.self) { type in
                    Button {
                        HapticManager.medium()
                        quickSetupType = type
                    } label: {
                        ConnectServiceCard(type: type)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(localizer.t.launcherTapToConnect)
                }
            }
        }
        .padding(.top, AppTheme.tileSpacing)
    }

    private func tutorialRow(icon: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.tileSpacing) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(AppTheme.accent)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(AppTheme.text)
        }
    }

    private var serviceGrid: some View {
        LazyVGrid(columns: columns, spacing: AppTheme.gridSpacing) {
            ForEach(connectedEntries, id: \.instance.id) { entry in
                let state = previewState(for: entry.instance.id)
                NavigationLink(value: MediaServiceRoute(type: entry.type, instanceId: entry.instance.id)) {
                    MediaInstanceCard(
                        type: entry.type,
                        instance: entry.instance,
                        reachable: servicesStore.reachability(for: entry.instance.id),
                        preview: state.preview,
                        previewLoading: state.isLoading,
                        previewFailed: state.hasError,
                        onRequestPreview: {
                            await requestCardPreview(for: entry.instance)
                        },
                        onRefresh: {
                            await servicesStore.checkReachability(for: entry.instance.id)
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct MediaServiceRoute: Hashable {
    let type: ServiceType
    let instanceId: UUID
}

private struct MediaCardPreviewMetric: Identifiable, Equatable {
    let label: String
    let value: String

    var id: String { "\(label)-\(value)" }
}

private struct MediaCardPreviewData: Equatable {
    let headline: String?
    let metrics: [MediaCardPreviewMetric]
}

private struct MediaCardPreviewState {
    let preview: MediaCardPreviewData?
    let isLoading: Bool
    let hasError: Bool
}

private struct MediaInstanceCard: View {
    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    let type: ServiceType
    let instance: ServiceInstance
    let reachable: Bool?
    let preview: MediaCardPreviewData?
    let previewLoading: Bool
    let previewFailed: Bool
    let onRequestPreview: () async -> Void
    let onRefresh: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(alignment: .top) {
                ServiceIconTile(type: type)
                Spacer(minLength: AppTheme.tileSpacing)
                state
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(instance.displayLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                if let headline = preview?.headline, !headline.isEmpty {
                    Text(headline)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
            figures
        }
        .frame(maxWidth: .infinity, minHeight: 148, alignment: .topLeading)
        .padding(AppTheme.innerPadding)
        .panelSurface(highlight: reachable == false ? AppTheme.danger.opacity(0.45) : nil)
        .task(id: reachable) {
            if reachable == nil {
                await servicesStore.checkReachability(for: instance.id)
            }
            if reachable != false {
                await onRequestPreview()
            }
        }
    }

    @ViewBuilder
    private var state: some View {
        if reachable == false {
            Button {
                Task { await onRefresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.textMuted)
                    .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // The target is larger than the drawing: keep the symbol on the corner of the card.
            .padding(.top, -10)
            .padding(.trailing, -10)
            .accessibilityLabel(localizer.t.refresh)
        } else {
            StatusDot(
                tone: StatusTone(reachable: reachable),
                label: reachable == true ? localizer.t.statusOnline : localizer.t.statusVerifying
            )
            .padding(4)
        }
    }

    @ViewBuilder
    private var figures: some View {
        if reachable == false {
            ToneBadge(tone: .error, label: localizer.t.statusUnreachable)
        } else if let preview {
            VStack(spacing: 4) {
                ForEach(preview.metrics) { metric in
                    metricRow(metric)
                }
            }
        } else if previewLoading {
            VStack(alignment: .leading, spacing: 6) {
                SkeletonLoader(height: 10)
                SkeletonLoader(height: 10)
                SkeletonLoader(height: 10)
            }
        } else if previewFailed {
            Text(localizer.t.noData)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
        }
    }

    private func metricRow(_ metric: MediaCardPreviewMetric) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.tileSpacing) {
            Text(metric.label)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            Text(metric.value)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .accessibilityElement(children: .combine)
    }
}
