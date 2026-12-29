import SwiftUI

struct JellyfinDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: JellyfinDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    private let accent = ServiceType.jellyfin.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .jellyfin,
            instanceId: selectedInstanceId,
            state: state,
            onRefresh: fetchDashboard
        ) {
            instancePicker
            if let snapshot {
                serverCard(snapshot.info)
                countsCard(snapshot.counts)
                sessionsSection(snapshot.sessions)
                librariesSection(snapshot.libraries)
            }
        }
        .navigationTitle(ServiceType.jellyfin.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    // MARK: - Panels

    private func serverCard(_ info: JellyfinServerInfo) -> some View {
        card(t.jellyfinServer) {
            Text(info.name ?? ServiceType.jellyfin.displayName).font(.title3.bold())
            if let version = info.version {
                Text(String(format: t.jellyfinVersion, version))
            }
            if let operatingSystem = info.operatingSystem {
                Text(String(format: t.jellyfinOs, operatingSystem))
            }
        }
    }

    private func countsCard(_ panel: JellyfinPanel<JellyfinCounts>) -> some View {
        card(t.jellyfinLibrary) {
            panelContent(panel) { counts in
                countText(t.jellyfinMoviesCount, counts.movies)
                countText(t.jellyfinSeriesCount, counts.series)
                countText(t.jellyfinEpisodesCount, counts.episodes)
                countText(t.jellyfinArtistsCount, counts.artists)
                countText(t.jellyfinAlbumsCount, counts.albums)
                countText(t.jellyfinSongsCount, counts.songs)
                countText(t.jellyfinBooksCount, counts.books)
            }
        }
    }

    @ViewBuilder
    private func sessionsSection(_ panel: JellyfinPanel<JellyfinSessions>) -> some View {
        let sessions = panel.value?.sessions
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle(String(format: t.jellyfinSessions, count(sessions?.count)))
            panelContent(panel) { value in
                if value.sessions.isEmpty {
                    unavailable(t.jellyfinNoSessions)
                }
            }
        }
        .padding(.top, 8)
        ForEach(sessions ?? []) { session in
            sessionCard(session)
        }
    }

    private func sessionCard(_ session: JellyfinSession) -> some View {
        let device = [session.client, session.deviceName].compactMap { $0 }.joined(separator: " · ")
        return card(session.userName ?? t.jellyfinUnknownUser) {
            if !device.isEmpty {
                Text(device)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)
            }
            if let playing = session.nowPlaying {
                Text([playing.seriesName, playing.title].compactMap { $0 }.joined(separator: " – "))
                    .fontWeight(.semibold)
                Text(session.isPaused ? t.jellyfinPaused : t.jellyfinPlaying)
                    .foregroundStyle(accent)
            } else {
                Text(t.jellyfinIdle)
            }
        }
    }

    @ViewBuilder
    private func librariesSection(_ panel: JellyfinPanel<JellyfinLibraries>) -> some View {
        let libraries = panel.value?.libraries
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle(String(format: t.jellyfinLibraries, count(libraries?.count)))
            panelContent(panel) { value in
                if value.libraries.isEmpty {
                    unavailable(t.jellyfinNoLibraries)
                }
            }
        }
        .padding(.top, 8)
        ForEach(libraries ?? []) { library in
            card(library.name) {
                Text(collectionTypeLabel(library.collectionType))
            }
        }
    }

    /// Types introduced by future server versions are shown exactly as the server reports them.
    private func collectionTypeLabel(_ type: String?) -> String {
        guard let type else { return t.jellyfinTypeMixed }
        switch type {
        case "unknown":     return t.jellyfinTypeMixed
        case "movies":      return t.jellyfinTypeMovies
        case "tvshows":     return t.jellyfinTypeTvshows
        case "music":       return t.jellyfinTypeMusic
        case "musicvideos": return t.jellyfinTypeMusicvideos
        case "trailers":    return t.jellyfinTypeTrailers
        case "homevideos":  return t.jellyfinTypeHomevideos
        case "boxsets":     return t.jellyfinTypeBoxsets
        case "books":       return t.jellyfinTypeBooks
        case "photos":      return t.jellyfinTypePhotos
        case "livetv":      return t.jellyfinTypeLivetv
        case "playlists":   return t.jellyfinTypePlaylists
        case "folders":     return t.jellyfinTypeFolders
        default:            return type
        }
    }

    // MARK: - Building blocks

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(accent)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle(title)
            content()
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard()
    }

    /// Counts the server version does not report are left out.
    @ViewBuilder
    private func countText(_ format: String, _ value: Int?) -> some View {
        if let value {
            Text(String(format: format, count(value)))
        }
    }

    @ViewBuilder
    private func panelContent<Value: Sendable, Content: View>(
        _ panel: JellyfinPanel<Value>,
        @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch panel {
        case .available(let value):
            content(value)
        case .forbidden:
            unavailable(t.jellyfinForbidden)
        case .failed:
            unavailable(t.jellyfinFailed)
        }
    }

    private func unavailable(_ message: String) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
    }

    private var instancePicker: some View {
        let instances = servicesStore.instances(for: .jellyfin)
        return Group {
            if instances.count > 1 {
                VStack(alignment: .leading, spacing: 12) {
                    Text(t.jellyfinInstance)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                        .textCase(.uppercase)

                    ForEach(instances) { instance in
                        Button {
                            HapticManager.light()
                            guard instance.id != selectedInstanceId else { return }
                            selectedInstanceId = instance.id
                            servicesStore.setPreferredInstance(id: instance.id, for: .jellyfin)
                            snapshot = nil
                            state = .loading
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(instance.id == selectedInstanceId ? accent : AppTheme.textMuted.opacity(0.4))
                                    .frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(instance.displayLabel)
                                        .font(.subheadline.weight(.semibold))
                                    Text(instance.url)
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(14)
                            .glassCard(tint: instance.id == selectedInstanceId ? accent.opacity(0.1) : nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        guard let client = await servicesStore.jellyfinClient(instanceId: id) else {
            state = .error(.notConfigured)
            return
        }
        // Keep the content on screen while refreshing: replacing it would cancel pull-to-refresh.
        if case .loaded = state {} else { state = .loading }
        do {
            let result = try await client.getDashboardSnapshot()
            guard id == selectedInstanceId, !Task.isCancelled else { return }
            snapshot = result
            state = .loaded(Void())
        } catch {
            guard id == selectedInstanceId, !Task.isCancelled else { return }
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
