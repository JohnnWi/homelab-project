import SwiftUI

struct PlexDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var state: LoadableState<Void> = .idle
    @State private var dashboard: PlexDashboardData?

    private let plexColor     = ServiceType.plex.colors.primary
    private let smoothAnim    = AppTheme.motion

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .plex,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchDashboard(force: true) }
        ) {
            heroCard

            if let dashboard {
                statsGrid(dashboard.stats)
                librariesCard(dashboard.libraries)
                if !dashboard.activeSessions.isEmpty {
                    sessionsCard(dashboard.activeSessions)
                }
                recentlyAddedCard(dashboard.recentlyAdded)
                if !dashboard.watchHistory.isEmpty {
                    historyCard(dashboard.watchHistory)
                }
            } else {
                emptyState
            }
        }
        .animation(smoothAnim, value: dashboard?.stats.totalItems ?? 0)
        .sensoryFeedback(.success, trigger: dashboard?.stats.totalItems ?? 0)
        .navigationTitle(localizer.t.servicePlex)
        .task(id: selectedInstanceId.uuidString) { await fetchDashboard(force: true) }
    }

    private func selectInstance(_ id: UUID) {
        withAnimation(AppTheme.motion) {
            selectedInstanceId = id
            servicesStore.setPreferredInstance(id: id, for: .plex)
            dashboard = nil
            state = .idle
        }
    }

    // MARK: - Hero Card

    private var heroCard: some View {
        HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(spacing: AppTheme.innerPadding) {
                ServiceIconTile(type: .plex, size: 60)
                VStack(alignment: .leading, spacing: 4) {
                    Text(dashboard?.serverInfo.name ?? localizer.t.servicePlex)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                    if let server = dashboard?.serverInfo {
                        Text("\(server.platform) · v\(server.version)")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    } else {
                        Text(localizer.t.plexOverviewSubtitle)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - Stats Grid (movies / shows / episodes / music)

    private func statsGrid(_ stats: PlexStats) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack {
                Text(localizer.t.plexTotalItems)
                    .sectionLabel()
                Spacer()
                HeaderCount(value: stats.totalItems)
            }
            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                statTile(icon: "film", tint: plexColor, value: Formatters.formatNumber(stats.totalMovies), label: localizer.t.plexMovies)
                statTile(icon: "tv", tint: plexColor, value: Formatters.formatNumber(stats.totalShows), label: localizer.t.plexShows)
                statTile(icon: "rectangle.stack", tint: plexColor, value: Formatters.formatNumber(stats.totalEpisodes), label: localizer.t.plexEpisodes)
                statTile(icon: "music.note", tint: plexColor, value: Formatters.formatNumber(stats.totalMusic), label: localizer.t.plexMusic)
            }
        }
    }

    private func statTile(icon: String, tint: Color, value: String, label: String) -> some View {
        MetricTile(label: label, value: value, icon: icon, tint: tint)
    }

    // MARK: - Libraries Card

    private func librariesCard(_ libs: [PlexLibrary]) -> some View {
        let total = max(libs.reduce(0) { $0 + $1.itemCount }, 1)
        return HomelabPanel(title: localizer.t.plexLibraries, icon: "square.stack", accent: plexColor, spacing: AppTheme.innerPadding) {
            HeaderCount(value: libs.count)
        } content: {
            ForEach(libs) { lib in
                libraryRow(lib: lib, total: total)
            }
        }
    }

    private func libraryRow(lib: PlexLibrary, total: Int) -> some View {
        ShareRow(
            label: lib.title,
            value: Formatters.formatNumber(lib.itemCount),
            percent: Double(lib.itemCount) / Double(total) * 100,
            icon: lib.sfSymbol,
            detail: lib.type == "show" && lib.episodeCount > 0 ? "\(Formatters.formatNumber(lib.episodeCount)) ep." : nil,
            tint: plexColor
        )
    }

    // MARK: - Sessions Card

    private func sessionsCard(_ sessions: [PlexSession]) -> some View {
        HomelabPanel(title: localizer.t.plexActiveSessions, icon: "play.circle", accent: plexColor) {
            HeaderCount(value: sessions.count)
        } content: {
            PanelRows(sessions) { session in
                sessionRow(session: session)
            }
        }
    }

    private func sessionRow(session: PlexSession) -> some View {
        let isPlaying = session.playerState == "playing"
        return VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(spacing: AppTheme.innerPadding) {
                IconTile(icon: isPlaying ? "play.fill" : "pause.fill", tint: isPlaying ? plexColor : AppTheme.textMuted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                    if !session.displaySubtitle.isEmpty {
                        Text(session.displaySubtitle)
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(session.username)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                    Label(session.playerPlatform.capitalized, systemImage: session.isLocal ? "house" : "globe")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
                .lineLimit(1)
            }
            Meter(percent: session.progressRatio * 100, fill: plexColor)
            HStack(spacing: 6) {
                if !session.resolutionLabel.isEmpty {
                    Tag(session.resolutionLabel)
                }
                FeatureTag(
                    icon: session.isTranscoding ? "arrow.triangle.2.circlepath" : "bolt.horizontal",
                    label: session.isTranscoding ? "Transcode" : "Direct"
                )
                if session.bandwidth > 0 {
                    Tag(String(format: "%.1f Mbps", session.bandwidthMbps))
                }
            }
        }
        .padding(.vertical, 10)
    }

    // MARK: - Recently Added Card

    private func recentlyAddedCard(_ items: [PlexRecentItem]) -> some View {
        HomelabPanel(title: localizer.t.plexRecentlyAdded, icon: "sparkles", accent: plexColor) {
            HeaderCount(value: items.count)
        } content: {
            if items.isEmpty {
                PanelNote(localizer.t.plexNoRecentItems)
            } else {
                PanelRows(Array(items.prefix(10))) { item in
                    mediaRow(icon: item.sfSymbol, title: item.displayTitle, detail: item.year.map(String.init), date: item.addedAt)
                }
            }
        }
    }

    private func mediaRow(icon: String, title: String, detail: String?, date: Date) -> some View {
        PanelRow(title: title, detail: detail, detailLines: 1) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(AppTheme.textMuted)
                .frame(width: 24)
                .accessibilityHidden(true)
        } trailing: {
            Text(relativeDate(date))
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(1)
        }
    }

    // MARK: - History Card

    private func historyCard(_ items: [PlexHistoryItem]) -> some View {
        HomelabPanel(title: localizer.t.plexWatchHistory, icon: "clock.arrow.circlepath", accent: plexColor) {
            HeaderCount(value: items.count)
        } content: {
            PanelRows(Array(items.prefix(10))) { item in
                mediaRow(
                    icon: symbol(forMediaType: item.type),
                    title: item.displayTitle,
                    detail: item.displayTitle == item.title ? nil : item.title,
                    date: item.viewedAt
                )
            }
        }
    }

    private func symbol(forMediaType type: String) -> String {
        switch type {
        case "movie": return "film"
        case "episode", "show": return "tv"
        case "track", "album": return "music.note"
        default: return "play.rectangle"
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        StateMessage(icon: "play.tv", title: localizer.t.plexNoData)
    }

    // MARK: - Staged animation

    // MARK: - Badge helper

    // MARK: - Fetch

    private func fetchDashboard(force: Bool) async {
        if state.isLoading { return }
        if case .loaded = state, !force { return }
        state = .loading
        do {
            guard let client = await servicesStore.plexClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }
            let loaded = try await client.getDashboard()
            withAnimation(smoothAnim) { dashboard = loaded }
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }

    // MARK: - Helpers

    private func relativeDate(_ date: Date) -> String {
        let i = Date().timeIntervalSince(date)
        if i < 3600    { return localizer.t.timeNow }
        if i < 86400   { return String(format: localizer.t.timeHoursAgo, Int(i / 3600)) }
        if i < 172800  { return localizer.t.timeDayAgo }
        return String(format: localizer.t.timeDaysAgo, Int(i / 86400))
    }
}
