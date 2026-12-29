import SwiftUI
import UIKit

struct GenericMediaDashboard: View {
    let serviceType: ServiceType
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @State private var state: LoadableState<Void> = .idle
    @State private var instance: ServiceInstance?
    @State private var statusDetails: [GenericStatusDetail] = []
    @State private var snapshot: GenericServiceSnapshot?
    @State private var isLoadingDetails = false
    @State private var pendingRequestActions: Set<Int> = []
    @State private var pendingSessionDeletions: Set<String> = []
    @State private var isRunningServiceAction = false
    @State private var actionMessage: String?
    @State private var showCopiedToast = false
    @State private var isViewVisible = false
    @State private var silentSnapshotSkips = 0
    @State private var silentDetailsSkips = 0
    @State private var isRefreshing = false
    @State private var pendingInteractiveRefresh = false
    @State private var contentSearchQuery: String = ""
    @State private var contentSearchResults: [GenericLookupResult] = []
    @State private var isSearchingContent = false
    @State private var contentSearchError: String?
    @State private var selectedSearchResult: GenericLookupResult?
    @State private var pendingContentRequestIds: Set<String> = []

    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var reachability: Bool? {
        servicesStore.reachability(for: instanceId)
    }

    private var isPinging: Bool {
        servicesStore.isPinging(instanceId: instanceId)
    }

    @State private var pendingDecline: JellyseerrRequestSummary?
    @State private var showDeclineConfirmation = false

    private var arr: ArrStrings {
        localizer.arr
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: serviceType,
            instanceId: instanceId,
            state: state,
            onRefresh: { await refreshStatus(silent: false) }
        ) {
            VStack(spacing: AppTheme.gridSpacing) {
                headerCard

                if !statusDetails.isEmpty {
                    statusDetailsCard
                } else if isLoadingDetails {
                    SkeletonPanel(rows: 2)
                }

                if let actionMessage {
                    actionMessageCard(actionMessage)
                }

                if let snapshot {
                    snapshotCard(snapshot)
                }

                if serviceType == .bazarr {
                    BazarrPanel(instanceId: instanceId).id(instanceId)
                }

                if let instance {
                    detailsCard(instance)
                } else {
                    missingInstanceCard
                }
            }
            if showCopiedToast {
                ToastView(message: localizer.t.settingsCopied)
                    .transition(.opacity)
            }
        }
        .alert(pendingDecline == nil ? arr.declineOldestPending : arr.declineRequest, isPresented: $showDeclineConfirmation) {
            Button(arr.declineRequest, role: .destructive) {
                if let request = pendingDecline {
                    Task { await handleJellyseerrRequestAction(request.id, approve: false) }
                } else {
                    Task { await runJellyseerrBulkAction(.declineOldestPending) }
                }
            }
            Button(localizer.t.cancel, role: .cancel) {}
        } message: {
            if let request = pendingDecline { Text(request.title) }
        }
        .animation(AppTheme.motion, value: showCopiedToast)
        .task {
            isViewVisible = true
            await refreshStatus(silent: false)
        }
        .onAppear { isViewVisible = true }
        .onDisappear { isViewVisible = false }
        .onReceive(timer) { _ in
            guard scenePhase == .active, isViewVisible else { return }
            Task { await refreshStatus(silent: true) }
        }
        .sheet(item: $selectedSearchResult) { result in
            MediaSearchResultDetailSheet(
                result: MediaSearchResultPresentation(
                    id: result.id,
                    title: result.title,
                    subtitle: result.subtitle,
                    supporting: result.supporting,
                    status: result.status.map(localizedSearchStatus),
                    posterURL: result.posterURL,
                    artworkHeaders: serviceArtworkHeaders(for: result.posterURL, instance: instance),
                    detailsURL: result.detailsURL,
                    details: result.details,
                    canRequest: result.requestMediaType != nil && result.requestMediaId != nil
                ),
                openDetailsTitle: arr.openDetails,
                requestTitle: arr.requestContent,
                isRequesting: pendingContentRequestIds.contains(result.id),
                onOpenDetails: result.detailsURL.map { url in
                    { open(url) }
                },
                onRequest: (result.requestMediaType != nil && result.requestMediaId != nil) ? {
                    Task { await runContentRequest(for: result) }
                } : nil
            )
            .presentationDetents([.medium, .large])
        }
    }

    private var headerCard: some View {
        HStack(spacing: AppTheme.innerPadding) {
            ServiceIconTile(type: serviceType, size: 60)
            VStack(alignment: .leading, spacing: 4) {
                Text(serviceType.displayName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                Text(serviceType.localizedDescription(using: localizer.translations))
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                statusPill.padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    @ViewBuilder
    private var statusPill: some View {
        if isPinging {
            HStack(spacing: AppTheme.tileSpacing) {
                ProgressView()
                    .controlSize(.small)
                Text(localizer.t.statusVerifying)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
        } else if let reachability {
            ToneBadge(
                tone: reachability ? .ok : .error,
                label: reachability ? localizer.t.statusOnline : localizer.t.statusUnreachable
            )
        } else {
            ToneBadge(tone: .unknown, label: localizer.t.statusVerifying)
        }
    }

    private var statusDetailsCard: some View {
        HomelabPanel {
            PanelRows(statusDetails) { item in
                KeyValueRow(label: localizedDetailLabel(item.label), value: item.value).padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private func snapshotCard(_ snapshot: GenericServiceSnapshot) -> some View {
        switch snapshot {
        case .jellyseerr(let data):
            jellyseerrCard(data)
        case .prowlarr(let data):
            prowlarrCard(data)
        case .bazarr(let data):
            bazarrCard(data)
        case .gluetun(let data):
            gluetunCard(data)
        case .flaresolverr(let data):
            flaresolverrCard(data)
        }
    }

    @ViewBuilder
    private func jellyseerrCard(_ data: JellyseerrSnapshot) -> some View {
        LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
            MetricTile(label: arr.total, value: "\(data.totalRequests)", icon: "tray.full", tint: accent)
            MetricTile(label: arr.pending, value: "\(data.pendingRequests)", icon: "clock", tint: data.pendingRequests > 0 ? AppTheme.warning : accent)
            MetricTile(label: arr.approved, value: "\(data.approvedRequests)", icon: "checkmark.circle", tint: accent)
            MetricTile(label: arr.available, value: "\(data.availableRequests)", icon: "play.circle", tint: accent)
        }

        MediaCommandsPanel(
            commands: (data.pendingRequests > 0 ? [
                MediaCommand(icon: "checkmark.circle", label: arr.approveOldestPending) {
                    Task { await runJellyseerrBulkAction(.approveOldestPending) }
                },
                MediaCommand(icon: "xmark.circle", label: arr.declineOldestPending, isDestructive: true) {
                    pendingDecline = nil
                    showDeclineConfirmation = true
                }
            ] : []) + [
                MediaCommand(icon: "sparkles", label: arr.recentMediaScan) {
                    Task { await runJellyseerrBulkAction(.runRecentScan) }
                },
                MediaCommand(icon: "arrow.triangle.2.circlepath", label: arr.fullMediaScan) {
                    Task { await runJellyseerrBulkAction(.runFullScan) }
                }
            ],
            columns: 2,
            accent: accent,
            isRunning: isRunningServiceAction
        )

        contentSearchSection(serviceLabel: ServiceType.jellyseerr.displayName)

        HomelabPanel(title: arr.requests, icon: "tray.full", accent: accent) {
            versionTag(data.version)
        } content: {
            if data.recentRequests.isEmpty {
                PanelNote(localizer.t.noData)
            } else {
                PanelRows(Array(data.recentRequests.prefix(8))) { request in
                    requestRow(request)
                }
            }
        }
    }

    private func requestRow(_ request: JellyseerrRequestSummary) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(request.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(2)
                    let detail = [request.requestedBy, request.requestedAt.map { Formatters.formatDate($0) }].compactMap { $0 }
                    if !detail.isEmpty {
                        Text(detail.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ToneBadge(tone: statusTone(request.status), label: request.status)
            }
            if request.isPending {
                HStack(spacing: AppTheme.tileSpacing) {
                    Button {
                        Task { await handleJellyseerrRequestAction(request.id, approve: true) }
                    } label: {
                        TileLabel(icon: "checkmark", title: localizer.t.confirm, tint: AppTheme.running)
                    }
                    Button {
                        pendingDecline = request
                        showDeclineConfirmation = true
                    } label: {
                        TileLabel(icon: "xmark", title: arr.declineRequest, tint: AppTheme.danger)
                    }
                }
                .buttonStyle(.tile)
                .disabled(pendingRequestActions.contains(request.id))
            }
        }
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func versionTag(_ version: String?) -> some View {
        if let version {
            Tag("v\(version)")
        }
    }

    @ViewBuilder
    private func prowlarrCard(_ data: ProwlarrSnapshot) -> some View {
        HStack(spacing: AppTheme.tileSpacing) {
            MetricTile(label: arr.indexers, value: "\(data.indexers.count)", icon: "magnifyingglass", tint: accent)
            MetricTile(label: arr.apps, value: "\(data.applications.count)", icon: "square.stack.3d.up", tint: accent)
            MetricTile(
                label: arr.issues,
                value: "\(data.unhealthyCount)",
                icon: data.unhealthyCount > 0 ? "exclamationmark.triangle" : "checkmark.shield",
                tint: data.unhealthyCount > 0 ? AppTheme.warning : accent
            )
        }
        .fixedSize(horizontal: false, vertical: true)

        MediaCommandsPanel(
            commands: [
                MediaCommand(icon: "checkmark.seal", label: arr.testIndexers) {
                    Task { await runProwlarrAction(.testIndexers) }
                },
                MediaCommand(icon: "arrow.triangle.2.circlepath", label: arr.syncApps) {
                    Task { await runProwlarrAction(.syncApps) }
                },
                MediaCommand(icon: "heart.text.square", label: arr.healthCheck) {
                    Task { await runProwlarrAction(.healthCheck) }
                }
            ],
            accent: accent,
            isRunning: isRunningServiceAction
        )

        if !data.healthIssues.isEmpty {
            MediaIssuesPanel(title: arr.health, messages: Array(data.healthIssues.prefix(4)))
        }

        contentSearchSection(serviceLabel: ServiceType.prowlarr.displayName)

        HomelabPanel(title: arr.indexers, icon: "magnifyingglass", accent: accent) {
            versionTag(data.version)
        } content: {
            if data.indexers.isEmpty {
                PanelNote(localizer.t.noData)
            } else {
                PanelRows(Array(data.indexers.prefix(10))) { indexer in
                    PanelRow(title: indexer.name) {
                        StatusMark(tone: indexer.enabled ? statusTone(indexer.status) : .unknown, label: indexer.status)
                    }
                }
            }
        }

        if !data.recentHistory.isEmpty {
            MediaTextPanel(title: arr.recentHistory, icon: "clock.arrow.circlepath", accent: accent, lines: Array(data.recentHistory.prefix(3)))
        }
    }

    @ViewBuilder
    private func bazarrCard(_ data: BazarrSnapshot) -> some View {
        if !data.badges.isEmpty {
            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                ForEach(data.badges.prefix(6)) { badge in
                    MetricTile(label: badge.label, value: badge.value)
                }
            }
        }
        if !data.issues.isEmpty {
            MediaIssuesPanel(title: arr.health, messages: Array(data.issues.prefix(3)))
        }
        HomelabPanel(title: arr.subtitles, icon: "captions.bubble", accent: accent) {
            versionTag(data.version)
        } content: {
            if data.tasks.isEmpty {
                PanelNote(localizer.t.noData)
            } else {
                PanelRows(Array(data.tasks.prefix(3))) { task in
                    Text(task)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(2)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func gluetunCard(_ data: GluetunSnapshot) -> some View {
        HomelabPanel(title: arr.vpn, icon: "lock.shield", accent: accent) {
            if let status = data.connectionStatus {
                ToneBadge(tone: statusTone(status), label: status)
            }
        } content: {
            detailRow(title: arr.publicIPLabel, value: data.publicIP ?? "—")
            if let country = data.country {
                detailRow(title: arr.countryLabel, value: country)
            }
            if let server = data.serverName {
                detailRow(title: arr.serverLabel, value: server)
            }
            if let provider = data.vpnProvider {
                detailRow(title: arr.provider, value: provider)
            }
            if let port = data.forwardedPort {
                detailRow(title: arr.forwardedPort, value: port)
            }
            Button {
                Task { await restartGluetunVPN() }
            } label: {
                TileLabel(icon: "arrow.triangle.2.circlepath", title: arr.restartVpnTunnel, tint: accent)
            }
            .buttonStyle(.tile)
            .disabled(isRunningServiceAction)
        }
    }

    private func flaresolverrCard(_ data: FlaresolverrSnapshot) -> some View {
        HomelabPanel(title: arr.service, icon: "shield.lefthalf.filled", accent: accent) {
            if let status = data.status {
                ToneBadge(tone: statusTone(status), label: status)
            }
        } content: {
            detailRow(title: arr.versionLabel, value: data.version ?? "—")
            detailRow(title: arr.sessions, value: "\(data.sessions.count)")
            if let message = data.message, !message.isEmpty {
                detailRow(title: arr.messageLabel, value: message)
            }
            if !data.sessions.isEmpty {
                Text(arr.sessionIds)
                    .sectionLabel()
                    .padding(.top, AppTheme.tileSpacing)
                PanelRows(Array(data.sessions.prefix(6))) { session in
                    HStack(spacing: AppTheme.tileSpacing) {
                        Text(session)
                            .font(.footnote.monospaced())
                            .foregroundStyle(AppTheme.text)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button(role: .destructive) {
                            Task { await destroyFlaresolverrSession(session) }
                        } label: {
                            Image(systemName: "trash")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.danger)
                                .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(pendingSessionDeletions.contains(session))
                        .accessibilityLabel(localizer.t.delete)
                    }
                }
            }
            Button {
                Task { await createFlaresolverrSession() }
            } label: {
                TileLabel(icon: "plus", title: arr.newSession, tint: accent)
            }
            .buttonStyle(.tile)
            .disabled(isRunningServiceAction)
        }
    }

    private func actionMessageCard(_ text: String) -> some View {
        Notice(tone: .ok, text: text)
    }

    private func detailsCard(_ instance: ServiceInstance) -> some View {
        HomelabPanel(spacing: AppTheme.innerPadding) {
            infoRow(title: arr.urlLabel, value: instance.url)
            if let fallback = instance.fallbackUrl, !fallback.isEmpty {
                infoRow(title: arr.fallbackURLLabel, value: fallback)
            }
            if let key = instance.apiKey, !key.isEmpty {
                infoRow(title: arr.apiKeyLabel, value: maskedSecret(key))
            }
            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                Button {
                    open(instance.url)
                } label: {
                    TileLabel(icon: "arrow.up.right.square", title: arr.openService, tint: accent)
                }
                Button {
                    copy(instance.url)
                } label: {
                    TileLabel(icon: "doc.on.doc", title: localizer.t.copy.sentenceCased(), tint: accent)
                }
                if let fallback = instance.fallbackUrl, !fallback.isEmpty {
                    Button {
                        open(fallback)
                    } label: {
                        TileLabel(icon: "link", title: arr.openFallback, tint: accent)
                    }
                }
                Button {
                    Task { await refreshStatus(silent: false) }
                } label: {
                    TileLabel(icon: "arrow.clockwise", title: localizer.t.refresh, tint: accent)
                }
                .disabled(isPinging)
            }
            .buttonStyle(.tile)
        }
    }

    private var missingInstanceCard: some View {
        StateMessage(icon: "exclamationmark.triangle", title: localizer.t.settingsNoInstances, tone: .warning)
    }

    private func infoRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.textMuted)
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppTheme.text)
                .textSelection(.enabled)
        }
    }

    private func detailRow(title: String, value: String) -> some View {
        KeyValueRow(label: title, value: value)
    }

    private func contentSearchSection(serviceLabel: String) -> some View {
        ContentSearchPanel(
            prompt: arr.contentSearchPlaceholder(serviceLabel),
            accent: accent,
            query: $contentSearchQuery,
            results: contentSearchResults.prefix(8).map { result in
                MediaSearchResultPresentation(
                    id: result.id,
                    title: result.title,
                    subtitle: result.subtitle,
                    supporting: result.supporting,
                    status: result.status.map(localizedSearchStatus),
                    posterURL: result.posterURL,
                    artworkHeaders: serviceArtworkHeaders(for: result.posterURL, instance: instance),
                    detailsURL: result.detailsURL,
                    details: result.details,
                    canRequest: result.requestMediaType != nil && result.requestMediaId != nil
                )
            },
            isSearching: isSearchingContent,
            errorMessage: contentSearchError,
            onSearch: { Task { await runContentSearch() } },
            onClear: {
                contentSearchQuery = ""
                contentSearchResults = []
                contentSearchError = nil
            },
            onSelect: { id in
                selectedSearchResult = contentSearchResults.first { $0.id == id }
            }
        )
    }

    private var accent: Color { serviceType.colors.primary }

    private func localizedDetailLabel(_ raw: String) -> String {
        switch raw.lowercased() {
        case "status":
            return arr.statusLabel
        case "version":
            return arr.versionLabel
        case "message":
            return arr.messageLabel
        case "ip":
            return arr.publicIPLabel
        case "server":
            return arr.serverLabel
        default:
            return raw
        }
    }

    private func statusTone(_ status: String) -> StatusTone {
        let normalized = status.lowercased()
        if normalized.contains("unhealthy") || normalized.contains("unavailable") {
            return .error
        }
        if normalized.contains("approve") || normalized.contains("available") || normalized.contains("healthy") || normalized.contains("ok") || normalized.contains("running") {
            return .ok
        }
        if normalized.contains("pending") || normalized.contains("processing") || normalized.contains("warning") {
            return .warning
        }
        if normalized.contains("decline") || normalized.contains("error") || normalized.contains("down") || normalized.contains("failed") {
            return .error
        }
        return .info
    }

    private func open(_ rawURL: String) {
        guard let url = URL(string: rawURL) else { return }
        HapticManager.medium()
        openURL(url)
    }

    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        HapticManager.light()
        showCopiedToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation {
                showCopiedToast = false
            }
        }
    }

    private func maskedSecret(_ value: String) -> String {
        guard value.count > 8 else {
            return String(repeating: "•", count: max(4, value.count))
        }

        let prefix = value.prefix(4)
        let suffix = value.suffix(2)
        let hidden = String(repeating: "•", count: max(4, value.count - 6))
        return "\(prefix)\(hidden)\(suffix)"
    }

    @MainActor
    private func runProwlarrAction(_ action: ProwlarrAction) async {
        guard serviceType == .prowlarr else { return }
        guard let current = servicesStore.instance(id: instanceId) else { return }
        if isRunningServiceAction { return }
        isRunningServiceAction = true
        defer { isRunningServiceAction = false }

        let client = GenericAPIClient(serviceType: .prowlarr, instanceId: instanceId)
        await client.configure(
            url: current.url,
            fallbackUrl: current.fallbackUrl,
            apiKey: current.apiKey,
            allowSelfSigned: current.allowSelfSigned
        )

        do {
            switch action {
            case .testIndexers:
                try await client.triggerProwlarrIndexerTest()
                actionMessage = arr.indexerTestStarted
            case .syncApps:
                try await client.triggerProwlarrAppSync()
                actionMessage = arr.applicationSyncStarted
            case .healthCheck:
                try await client.triggerProwlarrHealthCheck()
                actionMessage = arr.healthCheckQueued
            }
            HapticManager.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                actionMessage = nil
            }
            await refreshStatus(silent: false)
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }

    @MainActor
    private func runJellyseerrBulkAction(_ action: JellyseerrBulkAction) async {
        guard serviceType == .jellyseerr else { return }
        guard let current = servicesStore.instance(id: instanceId) else { return }
        if isRunningServiceAction { return }
        isRunningServiceAction = true
        defer { isRunningServiceAction = false }

        let client = GenericAPIClient(serviceType: .jellyseerr, instanceId: instanceId)
        await client.configure(
            url: current.url,
            fallbackUrl: current.fallbackUrl,
            apiKey: current.apiKey,
            allowSelfSigned: current.allowSelfSigned
        )

        do {
            switch action {
            case .approveOldestPending:
                let title = try await client.approveOldestPendingJellyseerrRequest()
                actionMessage = messageWithOptionalDetail(arr.oldestPendingApproved, detail: title)
            case .declineOldestPending:
                let title = try await client.declineOldestPendingJellyseerrRequest()
                actionMessage = messageWithOptionalDetail(arr.oldestPendingDeclined, detail: title)
            case .runRecentScan:
                let job = try await client.triggerJellyseerrRecentScanJob()
                actionMessage = messageWithOptionalDetail(arr.recentScanStarted, detail: job)
            case .runFullScan:
                let job = try await client.triggerJellyseerrFullScanJob()
                actionMessage = messageWithOptionalDetail(arr.fullScanStarted, detail: job)
            }
            HapticManager.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                actionMessage = nil
            }
            await refreshStatus(silent: false)
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }

    private func messageWithOptionalDetail(_ base: String, detail: String?) -> String {
        guard let detail, !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return base
        }
        return "\(base): \(detail)"
    }

    @MainActor
    private func runContentSearch() async {
        guard serviceType == .jellyseerr || serviceType == .prowlarr else { return }
        guard let current = servicesStore.instance(id: instanceId) else { return }
        let term = contentSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= 2 else {
            contentSearchResults = []
            contentSearchError = nil
            return
        }
        if isSearchingContent { return }

        isSearchingContent = true
        defer { isSearchingContent = false }
        contentSearchError = nil

        let client = GenericAPIClient(serviceType: serviceType, instanceId: instanceId)
        await client.configure(
            url: current.url,
            fallbackUrl: current.fallbackUrl,
            apiKey: current.apiKey,
            allowSelfSigned: current.allowSelfSigned
        )

        do {
            contentSearchResults = try await client.searchContent(query: term, limit: 20)
        } catch {
            contentSearchResults = []
            contentSearchError = error.localizedDescription
        }
    }

    private func localizedSearchStatus(_ status: String) -> String {
        switch status.lowercased() {
        case "in library":
            return arr.searchStatusInLibrary
        case "monitored":
            return arr.searchStatusMonitored
        case "unmonitored":
            return arr.searchStatusUnmonitored
        case "ended":
            return arr.searchStatusEnded
        case "pending":
            return arr.searchStatusPending
        case "approved":
            return arr.searchStatusApproved
        case "available":
            return arr.searchStatusAvailable
        case "processing":
            return arr.searchStatusProcessing
        default:
            return status
        }
    }

    @MainActor
    private func runContentRequest(for result: GenericLookupResult) async {
        guard serviceType == .jellyseerr else { return }
        guard let mediaType = result.requestMediaType, let mediaId = result.requestMediaId else { return }
        guard let current = servicesStore.instance(id: instanceId) else { return }
        if pendingContentRequestIds.contains(result.id) { return }

        pendingContentRequestIds.insert(result.id)
        defer { pendingContentRequestIds.remove(result.id) }

        let client = GenericAPIClient(serviceType: .jellyseerr, instanceId: instanceId)
        await client.configure(
            url: current.url,
            fallbackUrl: current.fallbackUrl,
            apiKey: current.apiKey,
            allowSelfSigned: current.allowSelfSigned
        )

        do {
            try await client.requestJellyseerrContent(mediaType: mediaType, mediaId: mediaId)
            actionMessage = messageWithOptionalDetail(arr.requestQueued, detail: result.title)
            HapticManager.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                actionMessage = nil
            }
            selectedSearchResult = nil
            await refreshStatus(silent: false)
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }

    @MainActor
    private func restartGluetunVPN() async {
        guard serviceType == .gluetun else { return }
        guard let current = servicesStore.instance(id: instanceId) else { return }
        if isRunningServiceAction { return }
        isRunningServiceAction = true
        defer { isRunningServiceAction = false }

        let client = GenericAPIClient(serviceType: .gluetun, instanceId: instanceId)
        await client.configure(
            url: current.url,
            fallbackUrl: current.fallbackUrl,
            apiKey: current.apiKey,
            allowSelfSigned: current.allowSelfSigned
        )

        do {
            try await client.triggerGluetunRestart()
            actionMessage = arr.vpnRestartQueued
            HapticManager.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                actionMessage = nil
            }
            await refreshStatus(silent: false)
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }

    @MainActor
    private func createFlaresolverrSession() async {
        guard serviceType == .flaresolverr else { return }
        guard let current = servicesStore.instance(id: instanceId) else { return }
        if isRunningServiceAction { return }
        isRunningServiceAction = true
        defer { isRunningServiceAction = false }

        let client = GenericAPIClient(serviceType: .flaresolverr, instanceId: instanceId)
        await client.configure(
            url: current.url,
            fallbackUrl: current.fallbackUrl,
            apiKey: current.apiKey,
            allowSelfSigned: current.allowSelfSigned
        )

        do {
            let sessionId = try await client.createFlaresolverrSession()
            actionMessage = "\(arr.sessionCreatedPrefix) \(sessionId)"
            HapticManager.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                actionMessage = nil
            }
            await refreshStatus(silent: false)
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }

    @MainActor
    private func destroyFlaresolverrSession(_ session: String) async {
        guard serviceType == .flaresolverr else { return }
        guard let current = servicesStore.instance(id: instanceId) else { return }
        if pendingSessionDeletions.contains(session) { return }
        pendingSessionDeletions.insert(session)
        defer { pendingSessionDeletions.remove(session) }

        let client = GenericAPIClient(serviceType: .flaresolverr, instanceId: instanceId)
        await client.configure(
            url: current.url,
            fallbackUrl: current.fallbackUrl,
            apiKey: current.apiKey,
            allowSelfSigned: current.allowSelfSigned
        )

        do {
            try await client.destroyFlaresolverrSession(session)
            actionMessage = arr.sessionDeleted
            HapticManager.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                actionMessage = nil
            }
            await refreshStatus(silent: false)
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }

    @MainActor
    private func refreshStatus(silent: Bool) async {
        guard let current = servicesStore.instance(id: instanceId) else {
            instance = nil
            state = .error(.notConfigured)
            return
        }
        if isRefreshing {
            if !silent {
                pendingInteractiveRefresh = true
            }
            return
        }
        isRefreshing = true
        defer {
            isRefreshing = false
            if pendingInteractiveRefresh {
                pendingInteractiveRefresh = false
                Task { await refreshStatus(silent: false) }
            }
        }

        if !silent {
            state = .loading
        }

        instance = current
        if !silent || reachability == nil {
            await servicesStore.checkReachability(for: instanceId)
        }

        if silent && servicesStore.reachability(for: instanceId) == false {
            return
        }

        isLoadingDetails = true
        defer { isLoadingDetails = false }

        let client = GenericAPIClient(serviceType: serviceType, instanceId: instanceId)
        await client.configure(
            url: current.url,
            fallbackUrl: current.fallbackUrl,
            apiKey: current.apiKey,
            allowSelfSigned: current.allowSelfSigned
        )

        let shouldRefreshDetails = !silent || silentDetailsSkips >= 1
        if shouldRefreshDetails {
            self.statusDetails = await client.statusDetails()
            silentDetailsSkips = 0
        } else if silent {
            silentDetailsSkips += 1
        }

        let shouldRefreshSnapshot = !silent || silentSnapshotSkips >= 1
        if shouldRefreshSnapshot {
            self.snapshot = await client.serviceSnapshot()
            silentSnapshotSkips = 0
        } else if silent {
            silentSnapshotSkips += 1
        }
        state = .loaded(())
    }

    @MainActor
    private func handleJellyseerrRequestAction(_ requestId: Int, approve: Bool) async {
        guard let current = servicesStore.instance(id: instanceId) else { return }
        if pendingRequestActions.contains(requestId) { return }
        pendingRequestActions.insert(requestId)
        defer { pendingRequestActions.remove(requestId) }

        let client = GenericAPIClient(serviceType: .jellyseerr, instanceId: instanceId)
        await client.configure(
            url: current.url,
            fallbackUrl: current.fallbackUrl,
            apiKey: current.apiKey,
            allowSelfSigned: current.allowSelfSigned
        )

        do {
            if approve {
                try await client.approveJellyseerrRequest(requestId)
            } else {
                try await client.declineJellyseerrRequest(requestId)
            }
            actionMessage = approve ? arr.requestApproved : arr.requestDeclined
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                actionMessage = nil
            }
            HapticManager.success()
            await refreshStatus(silent: false)
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }
}

private enum ProwlarrAction {
    case testIndexers
    case syncApps
    case healthCheck
}

private enum JellyseerrBulkAction {
    case approveOldestPending
    case declineOldestPending
    case runRecentScan
    case runFullScan
}

struct MediaSearchResultPresentation: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String?
    let supporting: String?
    let status: String?
    let posterURL: String?
    let artworkHeaders: [String: String]
    let detailsURL: String?
    let details: [String: String]
    let canRequest: Bool

    init(
        id: String,
        title: String,
        subtitle: String?,
        supporting: String?,
        status: String?,
        posterURL: String?,
        artworkHeaders: [String: String] = [:],
        detailsURL: String?,
        details: [String: String],
        canRequest: Bool
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.supporting = supporting
        self.status = status
        self.posterURL = posterURL
        self.artworkHeaders = artworkHeaders
        self.detailsURL = detailsURL
        self.details = details
        self.canRequest = canRequest
    }
}

func mediaDetailDictionary(_ pairs: [(String, String?)]) -> [String: String] {
    Dictionary(uniqueKeysWithValues: pairs.compactMap { key, value in
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return (key, value)
    })
}

struct MediaSearchResultRow: View {
    let result: MediaSearchResultPresentation

    var body: some View {
        HStack(spacing: AppTheme.innerPadding) {
            ServiceArtworkView(
                url: result.posterURL.flatMap(URL.init(string:)),
                headers: result.artworkHeaders,
                width: 44,
                height: 64
            ) {
                MediaPosterPlaceholder()
            }
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipRadius, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(result.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let subtitle = result.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
                if let supporting = result.supporting {
                    Text(supporting)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let status = result.status {
                Tag(status)
            }
            if result.detailsURL != nil || result.canRequest {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, AppTheme.tileSpacing)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct MediaPosterPlaceholder: View {
    var body: some View {
        AppTheme.surfaceHigh.overlay {
            Image(systemName: "film")
                .font(.body)
                .foregroundStyle(AppTheme.textMuted)
        }
    }
}

// MARK: - Panels shared by the media services

/// One command of a media server: it queues a job and does not change the page.
struct MediaCommand: Identifiable {
    let icon: String
    let label: String
    var isDestructive = false
    let action: () -> Void
    var id: String { label }
}

struct MediaCommandsPanel: View {
    let commands: [MediaCommand]
    var columns = 3
    let accent: Color
    let isRunning: Bool
    var message: String? = nil

    var body: some View {
        VStack(spacing: AppTheme.tileSpacing) {
            if let message {
                Notice(tone: .ok, text: message).transition(.opacity)
            }
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: AppTheme.tileSpacing), count: columns),
                spacing: AppTheme.tileSpacing
            ) {
                ForEach(commands) { command in
                    ActionTile(
                        icon: command.icon,
                        label: command.label,
                        tint: command.isDestructive ? AppTheme.danger : accent,
                        action: command.action
                    )
                }
            }
            .disabled(isRunning)
        }
        .animation(AppTheme.motion, value: message)
    }
}

/// Icon and title on one line, for `.tile` buttons.
struct TileLabel: View {
    let icon: String
    let title: String
    var tint: Color = AppTheme.accent

    var body: some View {
        HStack(spacing: AppTheme.tileSpacing) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(AppTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, AppTheme.tileSpacing)
    }
}

/// Version and branch of a media server.
struct ServiceVersionCard: View {
    let type: ServiceType
    let versionLabel: String
    let version: String
    let branch: String

    var body: some View {
        PanelRow(title: version, detail: versionLabel) {
            ServiceIconTile(type: type)
        } trailing: {
            FeatureTag(icon: "arrow.triangle.branch", label: branch)
        }
        .padding(.horizontal, AppTheme.padding)
        .padding(.vertical, AppTheme.tileSpacing)
        .panelSurface()
    }
}

/// Search in the catalogue of a media server, with its results.
struct ContentSearchPanel: View {
    @Environment(Localizer.self) private var localizer
    let prompt: String
    let accent: Color
    @Binding var query: String
    let results: [MediaSearchResultPresentation]
    let isSearching: Bool
    let errorMessage: String?
    let onSearch: () -> Void
    let onClear: () -> Void
    let onSelect: (String) -> Void

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSearch: Bool { !isSearching && trimmedQuery.count >= 2 }
    private var canClear: Bool { !isSearching && (!trimmedQuery.isEmpty || !results.isEmpty || errorMessage != nil) }

    var body: some View {
        HomelabPanel(title: localizer.arr.contentSearchTitle, icon: "magnifyingglass", accent: accent, spacing: AppTheme.innerPadding) {
            SearchField(prompt: prompt, text: $query).submitLabel(.search).onSubmit(onSearch)

            HStack(spacing: AppTheme.tileSpacing) {
                Button(action: onSearch) {
                    HStack(spacing: AppTheme.tileSpacing) {
                        if isSearching {
                            ProgressView().controlSize(.small)
                        }
                        Text(localizer.arr.searchNow)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.filled(accent))
                .disabled(!canSearch)

                if canClear {
                    Button(action: onClear) {
                        TileLabel(icon: "xmark", title: localizer.arr.clearSearch, tint: AppTheme.textMuted)
                    }
                    .buttonStyle(.tile)
                }
            }

            if let errorMessage {
                Notice(tone: .error, text: errorMessage)
            } else if !isSearching && !trimmedQuery.isEmpty && results.isEmpty {
                PanelNote(localizer.arr.searchNoResults)
            }

            if !results.isEmpty {
                PanelRows(results) { result in
                    Button { onSelect(result.id) } label: {
                        MediaSearchResultRow(result: result)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Rows of a list that starts short, with the button that shows the others.
struct ExpandableRows<Item, Row: View>: View {
    @Environment(Localizer.self) private var localizer
    let items: [Item]
    let previewCount: Int
    @Binding var isExpanded: Bool
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        PanelRows(isExpanded ? items : Array(items.prefix(previewCount)), row: row)
        if items.count > previewCount {
            Button {
                withAnimation(AppTheme.motion) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(isExpanded ? localizer.arr.showLess : localizer.arr.showMore(items.count - previewCount))
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppTheme.accent)
            }
            .buttonStyle(.tile)
        }
    }
}

/// A download in progress: name, progress and time left.
struct MediaDownloadRow: View {
    let title: String
    /// 0–1.
    let progress: Double
    let size: String
    let timeLeft: String?
    let isWarning: Bool
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: AppTheme.tileSpacing) {
                if isWarning {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(AppTheme.warning)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(Formatters.formatPercent(progress * 100))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.text)
            }
            Meter(percent: progress * 100, fill: isWarning ? AppTheme.warning : accent)
            HStack {
                Text(size)
                Spacer(minLength: AppTheme.tileSpacing)
                if let timeLeft, !timeLeft.isEmpty, timeLeft != "00:00:00" {
                    Label(timeLeft, systemImage: "clock")
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(AppTheme.textMuted)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

/// Problems reported by the server itself.
struct MediaIssuesPanel: View {
    let title: String
    let messages: [String]

    var body: some View {
        HomelabPanel(title: title, icon: "exclamationmark.triangle", accent: AppTheme.warning) {
            HeaderCount(value: messages.count)
        } content: {
            PanelRows(messages) { message in
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
            }
        }
    }
}

struct MediaTextPanel: View {
    let title: String
    let icon: String
    let accent: Color
    let lines: [String]

    var body: some View {
        HomelabPanel(title: title, icon: icon, accent: accent) {
            PanelRows(lines) { line in
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
            }
        }
    }
}

struct MediaSearchResultDetailSheet: View {
    let result: MediaSearchResultPresentation
    let openDetailsTitle: String
    let requestTitle: String
    let isRequesting: Bool
    let onOpenDetails: (() -> Void)?
    let onRequest: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(Localizer.self) private var localizer

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.padding) {
                    HStack(alignment: .top, spacing: AppTheme.padding) {
                        ServiceArtworkView(
                            url: result.posterURL.flatMap(URL.init(string:)),
                            headers: result.artworkHeaders,
                            width: 104,
                            height: 152
                        ) {
                            MediaPosterPlaceholder()
                        }
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.smallRadius, style: .continuous))
                        .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 6) {
                            Text(result.title)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(AppTheme.text)
                                .lineLimit(4)
                            if let subtitle = result.subtitle {
                                Text(subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                            if let supporting = result.supporting {
                                Text(supporting)
                                    .font(.subheadline)
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                            if let status = result.status {
                                Tag(status)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if !result.details.isEmpty {
                        HomelabPanel {
                            PanelRows(Array(result.details.sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }.prefix(7))) { key, value in
                                detail(key, value)
                            }
                        }
                    }

                    if let onRequest {
                        Button(action: onRequest) {
                            Group {
                                if isRequesting {
                                    ProgressView()
                                } else {
                                    Label(requestTitle, systemImage: "plus")
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.filled)
                        .disabled(isRequesting)
                    }

                    if let onOpenDetails {
                        Button(action: onOpenDetails) {
                            TileLabel(icon: "arrow.up.right.square", title: openDetailsTitle)
                        }
                        .buttonStyle(.tile)
                    }
                }
                .padding(AppTheme.padding)
            }
            .background(AppTheme.background)
            .navigationTitle(result.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localizer.t.done) { dismiss() }
                }
            }
        }
    }

    /// Long texts, such as the plot, go under their label.
    @ViewBuilder
    private func detail(_ label: String, _ value: String) -> some View {
        if value.count > 60 {
            VStack(alignment: .leading, spacing: 4) {
                Text(label).foregroundStyle(AppTheme.textMuted)
                Text(value).foregroundStyle(AppTheme.text)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, AppTheme.tileSpacing)
        } else {
            KeyValueRow(label: label, value: value).padding(.vertical, 4)
        }
    }
}

struct ArrRequestConfigurationSheet: View {
    let configuration: ArrRequestConfiguration
    let titleText: String
    let messageText: String
    let qualityProfileText: String
    let rootFolderText: String
    let languageProfileText: String
    let metadataProfileText: String
    let confirmTitle: String
    let onConfirm: (ArrRequestSelection) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(Localizer.self) private var localizer

    @State private var selectedQualityProfile: ArrRequestOption?
    @State private var selectedRootFolder: ArrRequestOption?
    @State private var selectedLanguageProfile: ArrRequestOption?
    @State private var selectedMetadataProfile: ArrRequestOption?

    init(
        configuration: ArrRequestConfiguration,
        titleText: String,
        messageText: String,
        qualityProfileText: String,
        rootFolderText: String,
        languageProfileText: String,
        metadataProfileText: String,
        confirmTitle: String,
        onConfirm: @escaping (ArrRequestSelection) -> Void
    ) {
        self.configuration = configuration
        self.titleText = titleText
        self.messageText = messageText
        self.qualityProfileText = qualityProfileText
        self.rootFolderText = rootFolderText
        self.languageProfileText = languageProfileText
        self.metadataProfileText = metadataProfileText
        self.confirmTitle = confirmTitle
        self.onConfirm = onConfirm
        _selectedQualityProfile = State(initialValue: configuration.qualityProfiles.count == 1 ? configuration.qualityProfiles.first : nil)
        _selectedRootFolder = State(initialValue: configuration.rootFolders.count == 1 ? configuration.rootFolders.first : nil)
        _selectedLanguageProfile = State(initialValue: configuration.languageProfiles.count == 1 ? configuration.languageProfiles.first : nil)
        _selectedMetadataProfile = State(initialValue: configuration.metadataProfiles.count == 1 ? configuration.metadataProfiles.first : nil)
    }

    private var canConfirm: Bool {
        (configuration.qualityProfiles.isEmpty || selectedQualityProfile != nil) &&
        (configuration.rootFolders.isEmpty || selectedRootFolder != nil) &&
        (configuration.languageProfiles.isEmpty || selectedLanguageProfile != nil) &&
        (configuration.metadataProfiles.isEmpty || selectedMetadataProfile != nil)
    }

    var body: some View {
        NavigationStack {
            HomelabList {
                Section {
                    Text(messageText)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                }

                if !configuration.qualityProfiles.isEmpty {
                    Section(qualityProfileText) {
                        optionRows(configuration.qualityProfiles, selection: $selectedQualityProfile)
                    }
                }

                if !configuration.rootFolders.isEmpty {
                    Section(rootFolderText) {
                        optionRows(configuration.rootFolders, selection: $selectedRootFolder)
                    }
                }

                if !configuration.languageProfiles.isEmpty {
                    Section(languageProfileText) {
                        optionRows(configuration.languageProfiles, selection: $selectedLanguageProfile)
                    }
                }

                if !configuration.metadataProfiles.isEmpty {
                    Section(metadataProfileText) {
                        optionRows(configuration.metadataProfiles, selection: $selectedMetadataProfile)
                    }
                }
            }
            .navigationTitle(titleText)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    Hairline()
                    Button {
                        onConfirm(
                            ArrRequestSelection(
                                qualityProfile: selectedQualityProfile,
                                rootFolder: selectedRootFolder,
                                languageProfile: selectedLanguageProfile,
                                metadataProfile: selectedMetadataProfile
                            )
                        )
                    } label: {
                        Text(confirmTitle)
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.filled)
                    .disabled(!canConfirm)
                    .padding(.horizontal, AppTheme.padding)
                    .padding(.vertical, AppTheme.innerPadding)
                    .background(AppTheme.surface)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localizer.t.cancel) { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func optionRows(
        _ options: [ArrRequestOption],
        selection: Binding<ArrRequestOption?>
    ) -> some View {
        ForEach(options) { option in
            Button {
                selection.wrappedValue = option
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(option.label)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(AppTheme.text)
                            .multilineTextAlignment(.leading)
                        if let path = option.pathValue, path != option.label {
                            Text(path)
                                .font(.caption)
                                .foregroundStyle(AppTheme.textMuted)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    if selection.wrappedValue?.key == option.key {
                        Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct ServiceArtworkView<Placeholder: View>: View {
    let url: URL?
    let headers: [String: String]
    let width: CGFloat
    let height: CGFloat
    @ViewBuilder let placeholder: () -> Placeholder

    @StateObject private var loader = ServiceArtworkLoader()

    var body: some View {
        Group {
            if let image = loader.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder()
            }
        }
        .frame(width: width, height: height)
        .task(id: cacheIdentifier) {
            await loader.load(url: url, headers: headers)
        }
    }

    private var cacheIdentifier: String {
        let headerKey = headers.keys.sorted().map { "\($0)=\(headers[$0] ?? "")" }.joined(separator: "&")
        return "\(url?.absoluteString ?? "nil")|\(headerKey)"
    }
}

@MainActor
private final class ServiceArtworkLoader: ObservableObject {
    @Published private(set) var image: UIImage?

    private static let cache = NSCache<NSString, UIImage>()

    func load(url: URL?, headers: [String: String]) async {
        guard let url else {
            image = nil
            return
        }

        let headerKey = headers.keys.sorted().map { "\($0)=\(headers[$0] ?? "")" }.joined(separator: "&")
        let cacheKey = NSString(string: "\(url.absoluteString)|\(headerKey)")
        if let cached = Self.cache.object(forKey: cacheKey) {
            image = cached
            return
        }

        do {
            let data = try await BaseNetworkEngine.imageData(from: url, headers: headers)
            guard let decoded = UIImage(data: data) else {
                image = nil
                return
            }
            Self.cache.setObject(decoded, forKey: cacheKey)
            image = decoded
        } catch {
            image = nil
        }
    }
}

private struct BazarrRow {
    let values: [String: Any]

    func field(_ key: String) -> String {
        if let number = values[key] as? NSNumber { return number.stringValue }
        return (values[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func flag(_ key: String) -> Bool {
        ["true", "1"].contains(field(key).lowercased())
    }

    func label(_ parts: [String]) -> String {
        parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var title: String {
        var seen = Set<String>()
        return label(["seriesTitle", "episode_number", "episodeTitle", "title"].map(field).filter { seen.insert($0).inserted })
    }

    var language: String {
        guard let object = values["language"] as? [String: Any] else { return field("language") }
        let row = BazarrRow(values: object)
        return row.field("name").isEmpty ? row.field("code2") : row.field("name")
    }

    var blacklistLabel: String { label([title, field("provider"), language, field("subs_id")]) }
}

private struct BazarrTarget {
    let title: String
    let ids: [String: String]
    let kind: String
    let query: String

    init?(_ row: BazarrRow, movie: Bool) {
        guard let id = Int(row.field(movie ? "radarrId" : "sonarrEpisodeId")), id > 0 else { return nil }
        title = row.title.isEmpty ? "#\(id)" : row.title
        kind = movie ? "movies" : "episodes"
        let key = movie ? "radarrid" : "episodeid"
        query = "\(key)=\(id)"
        var fields = [key: String(id)]
        if !movie {
            guard let series = Int(row.field("sonarrSeriesId")), series > 0 else { return nil }
            fields["seriesid"] = String(series)
        }
        ids = fields
    }
}

private struct BazarrPanel: View {
    enum Tab: String, CaseIterable {
        case episodes, movies, tasks, history, blacklist
    }

    let instanceId: UUID
    @Environment(ServicesStore.self) private var store
    @Environment(Localizer.self) private var localizer
    private var t: Translations { localizer.t.snapshot }
    @State private var tab = Tab.episodes
    @State private var movies = false
    @State private var target: BazarrTarget?
    @State private var offset = 0
    @State private var revision = 0
    @State private var rows: [BazarrRow] = []
    @State private var total = 0
    @State private var loading = true
    @State private var busy = false
    @State private var failure: String?
    @State private var done = false
    @State private var pending: BazarrRow?

    private var kind: String { movies ? "movies" : "episodes" }
    private var route: String {
        if let target { return "providers/\(target.kind)?\(target.query)" }
        let path: String
        switch tab {
        case .episodes, .movies: path = "\(tab.rawValue)/wanted"
        case .tasks: path = "system/tasks"
        case .history, .blacklist: path = "\(kind)/\(tab.rawValue)"
        }
        return path + (offset > 0 ? "?start=\(offset)&length=50" : "")
    }

    private func reload(accepted: Bool = false) {
        loading = true
        done = accepted
        failure = nil
        rows = []
        total = 0
        revision += 1
    }

    private func load() async {
        do {
            guard let client = await store.genericMediaClient(instanceId: instanceId) else { throw APIError.notConfigured }
            let data = try await client.bazarrRequest(route)
            try Task.checkCancellation()
            guard let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let objects = envelope["data"] as? [[String: Any]] else {
                failure = t.bazInvalid
                loading = false
                return
            }
            rows = objects.map { BazarrRow(values: $0) }
            total = Int(BazarrRow(values: envelope).field("total")) ?? rows.count
        } catch {
            if Task.isCancelled { return }
            failure = error.localizedDescription
        }
        loading = false
    }

    private func submit(_ path: String, _ method: String, _ fields: [String: String]) {
        guard !busy, !loading else { return }
        busy = true
        failure = nil
        done = false
        Task {
            defer { busy = false }
            do {
                guard let client = await store.genericMediaClient(instanceId: instanceId) else { throw APIError.notConfigured }
                _ = try await client.bazarrRequest(path, method: method, fields: fields)
                target = nil
                if method == "DELETE", rows.count == 1 { offset = 0 }
                reload(accepted: true)
            } catch {
                failure = error.localizedDescription
            }
        }
    }

    private func title(_ item: Tab) -> String {
        switch item {
        case .episodes: return t.bazEpisodes
        case .movies: return t.bazMovies
        case .tasks: return t.bazTasks
        case .history: return t.bazHistory
        case .blacklist: return t.bazBlacklist
        }
    }

    private var accent: Color { ServiceType.bazarr.colors.primary }

    private func tileButton(_ title: String, icon: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TileLabel(icon: icon, title: title, tint: tint ?? accent)
        }
        .buttonStyle(.tile)
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppTheme.tileSpacing) {
                    ForEach(Tab.allCases, id: \.self) { item in
                        FilterChip(title: title(item), selected: tab == item, tint: accent) {
                            tab = item
                            movies = false
                            target = nil
                            offset = 0
                            reload()
                        }
                    }
                }
            }
            if tab == .history || tab == .blacklist {
                Picker(title(tab), selection: $movies) {
                    Text(t.bazTv).tag(false)
                    Text(t.bazFilm).tag(true)
                }.pickerStyle(.segmented).onChange(of: movies) {
                    offset = 0
                    reload()
                }
            }
            if let target {
                tileButton(t.bazBack, icon: "chevron.left") { self.target = nil; reload() }
                Text(target.title).sectionLabel()
            }
            if done { Notice(tone: .ok, text: t.bazDone) }
            if let failure {
                Notice(tone: .error, text: failure)
                tileButton(t.retry, icon: "arrow.clockwise") { reload() }
            }
            if loading { SkeletonPanel() }
            if rows.isEmpty && !loading && failure == nil { StateMessage(icon: "captions.bubble", title: t.bazEmpty) }
            ForEach(rows.indices, id: \.self) { index in
                HomelabPanel {
                    content(rows[index])
                }
            }
            if target == nil {
                HStack(spacing: AppTheme.tileSpacing) {
                        if offset > 0 { tileButton(t.bazFirst, icon: "backward.end") { offset = 0; reload() } }
                        let end = offset + rows.count
                    if end < total && !rows.isEmpty {
                        tileButton(String(format: t.bazMore, end, total), icon: "chevron.right") { offset = end; reload() }
                        }
                        if failure == nil { tileButton(t.refresh, icon: "arrow.clockwise") { reload() } }
                    }
            }
        }
        .disabled(busy || loading)
        .task(id: revision) { await load() }
        .alert(t.bazConfirm, isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
               presenting: pending) { row in
            Button(t.bazRemove, role: .destructive) {
                submit("\(kind)/blacklist", "DELETE", ["provider": row.field("provider"), "subs_id": row.field("subs_id")])
            }
            Button(t.cancel, role: .cancel) {}
        } message: { row in Text(row.blacklistLabel) }
    }

    @ViewBuilder
    private func content(_ row: BazarrRow) -> some View {
        let provider = row.field("provider")
        if let target {
            let subtitle = row.field("subtitle")
            rowText(row.label([provider, row.language, row.field("score")]), row.field("release_info"))
            if provider.isEmpty || subtitle.isEmpty { PanelNote(t.bazInvalid) }
            else {
                tileButton(t.bazDownload, icon: "arrow.down.circle") {
                    var fields = target.ids
                    fields["provider"] = provider
                    fields["subtitle"] = subtitle
                    fields["original_format"] = "false"
                    fields["hi"] = String(row.flag("hearing_impaired"))
                    fields["forced"] = String(row.flag("forced"))
                    submit("providers/\(target.kind)", "POST", fields)
                }
            }
        } else {
            switch tab {
            case .tasks:
                let id = row.field("job_id")
                let next = row.field("next_run_time")
                HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                    rowText(row.field("name").isEmpty ? id : row.field("name"), String(format: t.bazNext, next.isEmpty ? "—" : next))
                    Tag(row.flag("job_running") ? t.bazRunning : t.bazIdle, color: row.flag("job_running") ? accent : AppTheme.textMuted)
                }
                if id.isEmpty { PanelNote(t.bazInvalid) }
                else { tileButton(t.bazRun, icon: "play") { submit("system/tasks", "POST", ["taskid": id]) } }
            case .blacklist:
                Text(row.blacklistLabel)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.text)
                if provider.isEmpty || row.field("subs_id").isEmpty { PanelNote(t.bazInvalid) }
                else { tileButton(t.bazRemove, icon: "trash", tint: AppTheme.danger) { pending = row } }
            case .history:
                let details = row.label([row.field("description"), provider, row.language, row.field("timestamp")])
                rowText(row.title, details.isEmpty ? t.bazInvalid : details)
            case .episodes, .movies:
                if let item = BazarrTarget(row, movie: tab == .movies) {
                    wanted(row, item)
                } else {
                    rowText(row.title, t.bazInvalid)
                }
            }
        }
    }

    private func rowText(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.text)
            if !detail.isEmpty {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func wanted(_ row: BazarrRow, _ item: BazarrTarget) -> some View {
        HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
            rowText(item.title, "")
            Menu {
                Button(t.bazScan) { perform("scan-disk", item) }
                Button(t.bazMissing) { perform("search-missing", item) }
                Button(t.bazSync) { perform("sync", item) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.body)
                    .foregroundStyle(accent)
                    .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(tab == .movies ? t.bazMovieActions : t.bazSeriesActions)
        }
        let missing = row.values["missing_subtitles"] as? [Any] ?? []
        if missing.isEmpty { PanelNote(t.bazInvalid) }
        ForEach(missing.indices, id: \.self) { index in
            let language = BazarrRow(values: missing[index] as? [String: Any] ?? [:])
            let code = language.field("code2")
            if code.isEmpty { PanelNote(t.bazInvalid) }
            else {
                let forced = language.flag("forced")
                let hi = language.flag("hi")
                let name = language.field("name")
                let label = row.label([name.isEmpty ? code : name, forced ? t.bazForced : "", hi ? t.bazHI : ""])
                tileButton(String(format: t.bazAuto, label), icon: "sparkle.magnifyingglass") {
                    var fields = item.ids
                    fields["language"] = code
                    fields["forced"] = String(forced)
                    fields["hi"] = String(hi)
                    submit("\(item.kind)/subtitles", "PATCH", fields)
                }
            }
        }
        tileButton(t.bazManual, icon: "list.bullet") { target = item; reload() }
    }

    private func perform(_ action: String, _ item: BazarrTarget) {
        var fields = item.ids
        fields["episodeid"] = nil
        fields["action"] = action
        submit(tab == .movies ? "movies" : "series", "PATCH", fields)
    }
}
