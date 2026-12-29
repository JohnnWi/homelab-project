import SwiftUI

struct QbittorrentDashboard: View {
    let instanceId: UUID
    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.scenePhase) private var scenePhase

    @State private var client: QbittorrentAPIClient?
    @State private var transferInfo: QbittorrentTransferInfo?
    @State private var torrents: [QbittorrentTorrent] = []
    @State private var state: LoadableState<Void> = .idle
    @State private var selectedFilter: QbittorrentFilter = .all
    @State private var searchQuery: String = ""
    @State private var pendingIncludeTorrents: Bool?
    @State private var isFetching = false
    @State private var isViewVisible = false
    @State private var isRunningTorrentAction = false
    @State private var pendingDelete: (torrent: QbittorrentTorrent, deleteFiles: Bool)?
    @State private var actionMessage: String?
    private var arr: ArrStrings { localizer.arr }

    // Keep transfer stats closer to real time while refreshing the heavier torrent list less often.
    private let transferTimer = Timer.publish(every: 8, on: .main, in: .common).autoconnect()
    private let listTimer = Timer.publish(every: 24, on: .main, in: .common).autoconnect()

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .qbittorrent,
            instanceId: instanceId,
            state: state,
            onRefresh: { await fetchData(silent: false, includeTorrents: true) }
        ) {
            if let transferInfo {
                transferStatsSection(transferInfo: transferInfo)
            }

            if let actionMessage {
                actionMessageBanner(actionMessage)
            }

            filterSection

            if !displayedTorrents.isEmpty {
                torrentsListSection
            } else if case .loaded = state {
                StateMessage(icon: "arrow.down.circle", title: localizer.t.noData)
            }
        }
        .alert(
            pendingDelete?.deleteFiles == true ? arr.deleteWithData : localizer.t.delete,
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { deletion in
            Button(deletion.deleteFiles ? arr.deleteWithData : localizer.t.delete, role: .destructive) {
                Task {
                    let message = deletion.deleteFiles ? arr.torrentAndDataDeleted : arr.torrentDeleted
                    await performTorrentAction(successMessage: message) {
                        try await requireClient().deleteTorrent(
                            hash: deletion.torrent.hash, deleteFiles: deletion.deleteFiles
                        )
                    }
                }
            }
            Button(localizer.t.cancel, role: .cancel) {}
        } message: { deletion in
            Text(deletion.torrent.name)
        }
        .task {
            self.client = await servicesStore.qbittorrentClient(instanceId: instanceId)
            await fetchData(silent: false, includeTorrents: true)
        }
        .onAppear { isViewVisible = true }
        .onDisappear { isViewVisible = false }
        .onReceive(transferTimer) { _ in
            guard scenePhase == .active, isViewVisible else { return }
            Task { await fetchData(silent: true, includeTorrents: false) }
        }
        .onReceive(listTimer) { _ in
            guard scenePhase == .active, isViewVisible else { return }
            Task { await fetchData(silent: true, includeTorrents: true) }
        }
    }

    @MainActor
    private func fetchData(silent: Bool, includeTorrents: Bool) async {
        guard servicesStore.instance(id: instanceId) != nil else {
            if !silent { state = .error(.notConfigured) }
            return
        }
        guard let client else { return }
        if isFetching {
            if silent {
                pendingIncludeTorrents = includeTorrents || pendingIncludeTorrents == true
            }
            return
        }
        if silent {
            guard isViewVisible, servicesStore.reachability(for: instanceId) != false else { return }
        }

        isFetching = true
        defer { isFetching = false }

        var silent = silent
        var includeTorrents = includeTorrents
        while true {
            pendingIncludeTorrents = nil
            if !silent { state = .loading }
            do {
                self.transferInfo = try await client.getTransferInfo()
                if includeTorrents {
                    self.torrents = try await client.getTorrents(filter: "all")
                }
                state = .loaded(())
            } catch let apiError as APIError {
                if silent {
                    await servicesStore.checkReachability(for: instanceId)
                } else {
                    state = .error(apiError)
                }
            } catch {
                if silent {
                    await servicesStore.checkReachability(for: instanceId)
                } else {
                    state = .error(.custom(error.localizedDescription))
                }
            }
            guard let pending = pendingIncludeTorrents,
                  scenePhase == .active, isViewVisible,
                  servicesStore.reachability(for: instanceId) != false else { break }
            silent = true
            includeTorrents = pending
        }
    }

    private var accent: Color { ServiceType.qbittorrent.colors.primary }

    @ViewBuilder
    private func transferStatsSection(transferInfo: QbittorrentTransferInfo) -> some View {
        let isConnected = transferInfo.connection_status.lowercased() == "connected"
        HStack(spacing: AppTheme.tileSpacing) {
            MetricTile(
                label: arr.download,
                value: Formatters.formatBytes(Double(transferInfo.dl_info_speed)) + "/s",
                icon: "arrow.down",
                tint: accent
            )
            MetricTile(
                label: arr.upload,
                value: Formatters.formatBytes(Double(transferInfo.up_info_speed)) + "/s",
                icon: "arrow.up",
                tint: AppTheme.violet
            )
        }
        .fixedSize(horizontal: false, vertical: true)
        HomelabPanel(title: arr.connection, icon: "network", accent: accent) {
            ToneBadge(tone: isConnected ? .ok : .warning, label: transferInfo.connection_status.capitalized)
        } content: {
            KeyValueRow(label: arr.dhtLabel, value: "\(transferInfo.dht_nodes ?? 0)")
            KeyValueRow(label: arr.altSpeedLabel, value: transferInfo.use_alt_speed_limits == true ? localizer.t.yes : localizer.t.no)
            if let freeDisk = transferInfo.free_space_on_disk {
                KeyValueRow(label: arr.diskFreeLabel, value: Formatters.formatBytes(Double(freeDisk)))
            }
        }
    }

    private func actionMessageBanner(_ text: String) -> some View {
        Notice(tone: .ok, text: text)
    }

    private var filterSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            SearchField(prompt: arr.searchTorrents, text: $searchQuery)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppTheme.tileSpacing) {
                    ForEach(QbittorrentFilter.allCases, id: \.self) { filter in
                        FilterChip(title: filterTitle(filter), selected: selectedFilter == filter, tint: accent) {
                            selectedFilter = filter
                        }
                    }
                }
            }
        }
    }

    private var displayedTorrents: [QbittorrentTorrent] {
        let filtered = torrents.filter { torrent in
            let matchesFilter: Bool = switch selectedFilter {
            case .all:
                true
            case .downloading:
                torrent.isDownloading || torrent.isUploading || torrent.isChecking
            case .completed:
                torrent.progress >= 0.999 && !torrent.isDownloading && !torrent.isChecking && !torrent.isError
            case .paused:
                torrent.isPaused
            }
            guard matchesFilter else { return false }

            let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty else { return true }
            return torrent.name.localizedCaseInsensitiveContains(query) ||
                torrent.hash.localizedCaseInsensitiveContains(query)
        }

        return filtered.sorted { lhs, rhs in
            let lhsRank = statusRank(lhs)
            let rhsRank = statusRank(rhs)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            if lhs.progress != rhs.progress { return lhs.progress > rhs.progress }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private func statusRank(_ torrent: QbittorrentTorrent) -> Int {
        if torrent.isError { return 0 }
        if torrent.isDownloading { return 1 }
        if torrent.isUploading { return 2 }
        if torrent.isChecking { return 3 }
        if torrent.isPaused { return 4 }
        return 5
    }

    private var torrentsListSection: some View {
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                Text(arr.torrents).sectionLabel()
                Spacer()
                Button {
                    Task {
                        guard !isRunningTorrentAction else { return }
                        isRunningTorrentAction = true
                        defer { isRunningTorrentAction = false }
                        do {
                            HapticManager.medium()
                            try await requireClient().toggleAlternativeSpeedLimits()
                            actionMessage = arr.altLimitsToggled
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                actionMessage = nil
                            }
                            await fetchData(silent: false, includeTorrents: true)
                        } catch {
                            state = .error(.custom(error.localizedDescription))
                            HapticManager.error()
                        }
                    }
                } label: {
                    headerIcon("speedometer")
                }
                .accessibilityLabel(arr.altSpeedLabel)
                .buttonStyle(.plain)
                .disabled(isRunningTorrentAction)

                Button {
                    Task {
                        guard !isRunningTorrentAction else { return }
                        isRunningTorrentAction = true
                        defer { isRunningTorrentAction = false }
                        HapticManager.medium()
                        do {
                            try await requireClient().resumeAll()
                            actionMessage = arr.allResumed
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                actionMessage = nil
                            }
                            await fetchData(silent: false, includeTorrents: true)
                        } catch {
                            state = .error(.custom(error.localizedDescription))
                            HapticManager.error()
                        }
                    }
                } label: {
                    headerIcon("play")
                }
                .accessibilityLabel(localizer.t.actionResume)
                .buttonStyle(.plain)
                .disabled(isRunningTorrentAction)

                Button {
                    Task {
                        guard !isRunningTorrentAction else { return }
                        isRunningTorrentAction = true
                        defer { isRunningTorrentAction = false }
                        HapticManager.medium()
                        do {
                            try await requireClient().pauseAll()
                            actionMessage = arr.allPaused
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                actionMessage = nil
                            }
                            await fetchData(silent: false, includeTorrents: true)
                        } catch {
                            state = .error(.custom(error.localizedDescription))
                            HapticManager.error()
                        }
                    }
                } label: {
                    headerIcon("pause")
                }
                .accessibilityLabel(localizer.t.actionPause)
                .buttonStyle(.plain)
                .disabled(isRunningTorrentAction)
            }
            HomelabPanel {
                PanelRows(displayedTorrents) { torrent in
                    torrentRow(torrent)
                }
            }
        }
    }

    private func torrentRow(_ torrent: QbittorrentTorrent) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: AppTheme.tileSpacing) {
                Image(systemName: torrentIcon(torrent))
                    .font(.body)
                    .foregroundStyle(torrent.isError ? AppTheme.danger : AppTheme.textMuted)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(torrent.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if torrent.isError {
                    ToneBadge(tone: .error, label: localizer.t.error)
                }

                Menu {
                    Button(torrent.isPaused ? localizer.t.actionResume : localizer.t.actionPause) {
                        Task {
                            await performTorrentAction(successMessage: torrent.isPaused ? arr.torrentResumed : arr.torrentPaused) {
                                if torrent.isPaused {
                                    try await requireClient().resumeTorrent(hash: torrent.hash)
                                } else {
                                    try await requireClient().pauseTorrent(hash: torrent.hash)
                                }
                            }
                        }
                    }

                    Button(arr.recheck) {
                        Task {
                            await performTorrentAction(successMessage: arr.recheckStarted) {
                                try await requireClient().recheckTorrent(hash: torrent.hash)
                            }
                        }
                    }

                    Button(arr.reannounce) {
                        Task {
                            await performTorrentAction(successMessage: arr.reannounceQueued) {
                                try await requireClient().reannounceTorrent(hash: torrent.hash)
                            }
                        }
                    }

                    Button(localizer.t.delete) {
                        pendingDelete = (torrent, false)
                    }

                    Button(arr.deleteWithData, role: .destructive) {
                        pendingDelete = (torrent, true)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body)
                        .foregroundStyle(AppTheme.textMuted)
                        .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                        .contentShape(Rectangle())
                }
                .disabled(isRunningTorrentAction)
            }

            Meter(percent: torrent.progress * 100, fill: torrent.isError ? AppTheme.danger : (torrent.isPaused ? AppTheme.unknown : accent))
            figures(torrent)
        }
        .padding(.vertical, AppTheme.tileSpacing)
    }

    private func headerIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body)
            .foregroundStyle(accent)
            .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
            .contentShape(Rectangle())
    }

    private func torrentIcon(_ torrent: QbittorrentTorrent) -> String {
        if torrent.isDownloading { return "arrow.down.circle" }
        if torrent.isUploading { return "arrow.up.circle" }
        if torrent.isPaused { return "pause.circle" }
        if torrent.isChecking { return "arrow.triangle.2.circlepath" }
        if torrent.isError { return "exclamationmark.triangle" }
        return "checkmark.circle"
    }

    private func figures(_ torrent: QbittorrentTorrent) -> some View {
        var details = ["\(Formatters.formatBytes(Double(torrent.downloaded))) / \(Formatters.formatBytes(Double(torrent.size)))"]
        if let ratio = torrent.ratio { details.append("\(arr.ratioLabel) \(String(format: "%.2f", ratio))") }
        if let seeds = torrent.num_seeds, let leechs = torrent.num_leechs { details.append("\(arr.seedsLeechersLabel) \(seeds)/\(leechs)") }
        if torrent.eta > 0 { details.append("\(arr.etaLabel) \(formatETA(seconds: torrent.eta))") }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: AppTheme.innerPadding) {
                Text(Formatters.formatPercent(torrent.progress * 100))
                if torrent.dlspeed > 0 {
                    Label("\(Formatters.formatBytes(Double(torrent.dlspeed)))/s", systemImage: "arrow.down")
                }
                if torrent.upspeed > 0 {
                    Label("\(Formatters.formatBytes(Double(torrent.upspeed)))/s", systemImage: "arrow.up")
                }
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(AppTheme.text)
            Text(details.joined(separator: " · "))
                .font(.caption.monospacedDigit())
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(2)

            let category = torrent.category ?? ""
            let tags = torrent.tags ?? ""
            if !category.isEmpty || !tags.isEmpty {
                HStack(spacing: 6) {
                    if !category.isEmpty { Tag(category) }
                    if !tags.isEmpty {
                        Text(tags)
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    @MainActor
    private func performTorrentAction(successMessage: String, _ action: () async throws -> Void) async {
        guard !isRunningTorrentAction else { return }
        isRunningTorrentAction = true
        defer { isRunningTorrentAction = false }

        do {
            HapticManager.light()
            try await action()
            actionMessage = successMessage
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                actionMessage = nil
            }
            await fetchData(silent: false, includeTorrents: true)
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }

    private func requireClient() throws -> QbittorrentAPIClient {
        guard let client else {
            throw APIError.notConfigured
        }
        return client
    }

    private func filterTitle(_ filter: QbittorrentFilter) -> String {
        switch filter {
        case .all: return arr.filterAll
        case .downloading: return arr.filterActive
        case .completed: return arr.filterDone
        case .paused: return arr.filterPaused
        }
    }

    private func formatETA(seconds: Int64) -> String {
        guard seconds > 0 else { return "--" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h \(minutes % 60)m" }
        let days = hours / 24
        return "\(days)d \(hours % 24)h"
    }
}

private enum QbittorrentFilter: CaseIterable {
    case all
    case downloading
    case completed
    case paused
}
