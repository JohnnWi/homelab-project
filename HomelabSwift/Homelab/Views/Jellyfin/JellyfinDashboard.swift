import SwiftUI

struct JellyfinDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: JellyfinDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    private enum Command: Equatable {
        case scan, pause(String), resume(String), stop(String)
    }

    @State private var pending: Command?
    @State private var actionError: String?
    @State private var scanRequested = false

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
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                serverCard(snapshot.info)
                countsCard(snapshot.counts)
                sessionsSection(snapshot.sessions)
                librariesSection(snapshot.libraries)
            }
        }
        .alert(t.error, isPresented: Binding(
            get: { actionError != nil },
            set: { if !$0 { actionError = nil } }
        )) {
            Button(t.proxmoxOk) { actionError = nil }
        } message: {
            Text(actionError ?? "")
        }
        .navigationTitle(ServiceType.jellyfin.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    // MARK: - Panels

    private func serverCard(_ info: JellyfinServerInfo) -> some View {
        card(info.name ?? ServiceType.jellyfin.displayName, icon: "server.rack") {
            if let version = info.version {
                KeyValueRow(format: t.jellyfinVersion, value: version)
            }
            if let operatingSystem = info.operatingSystem {
                KeyValueRow(format: t.jellyfinOs, value: operatingSystem)
            }
            ActionTile(icon: "arrow.clockwise", label: t.jellyfinScanLibrary,
                       tint: accent, isLoading: pending == .scan) {
                perform(.scan)
            }
            .disabled(pending != nil)
            if scanRequested { PanelNote(t.jellyfinScanRequested) }
        }
    }

    private func countsCard(_ panel: JellyfinPanel<JellyfinCounts>) -> some View {
        card(t.jellyfinLibrary, icon: "books.vertical") {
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
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(String(format: t.jellyfinSessions, count(sessions?.count)))
                .sectionLabel()
            panelContent(panel) { value in
                if value.sessions.isEmpty {
                    unavailable(t.jellyfinNoSessions)
                }
            }
            ForEach(sessions ?? []) { session in
                sessionCard(session)
            }
        }
        .padding(.top, 4)
    }

    private func sessionCard(_ session: JellyfinSession) -> some View {
        let device = [session.client, session.deviceName].compactMap { $0 }.joined(separator: " · ")
        return HomelabPanel(title: session.userName ?? t.jellyfinUnknownUser, icon: "person", accent: accent, spacing: 4) {
            if session.nowPlaying != nil {
                ToneBadge(
                    tone: session.isPaused ? .info : .ok,
                    label: session.isPaused ? t.jellyfinPaused : t.jellyfinPlaying
                )
            }
        } content: {
            if let playing = session.nowPlaying {
                Text([playing.seriesName, playing.title].compactMap { $0 }.joined(separator: " – "))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                let toggle: Command = session.isPaused ? .resume(session.id) : .pause(session.id)
                HStack {
                    ActionTile(icon: session.isPaused ? "play" : "pause",
                               label: session.isPaused ? t.actionResume : t.actionPause,
                               tint: accent, isLoading: pending == toggle) {
                        perform(toggle)
                    }
                    ActionTile(icon: "stop", label: t.actionStop, tint: accent,
                               isLoading: pending == .stop(session.id)) {
                        perform(.stop(session.id))
                    }
                }
                .disabled(pending != nil)
            } else {
                PanelNote(t.jellyfinIdle)
            }
            if !device.isEmpty {
                Text(device)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
    }

    private func librariesSection(_ panel: JellyfinPanel<JellyfinLibraries>) -> some View {
        let libraries = panel.value?.libraries
        return card(String(format: t.jellyfinLibraries, count(libraries?.count)), icon: "folder") {
            panelContent(panel) { value in
                if value.libraries.isEmpty {
                    unavailable(t.jellyfinNoLibraries)
                }
            }
            PanelRows(libraries ?? []) { library in
                KeyValueRow(label: library.name, value: collectionTypeLabel(library.collectionType))
                    .padding(.vertical, 4)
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

    private func card<Content: View>(_ title: String, icon: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: accent, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    /// Counts the server version does not report are left out.
    /// Counts the server version does not report are left out.
    @ViewBuilder
    private func countText(_ format: String, _ value: Int?) -> some View {
        if let value {
            KeyValueRow(format: format, value: count(value))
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
        PanelNote(message)
    }

    private func perform(_ command: Command) {
        guard pending == nil else { return }
        let id = selectedInstanceId
        pending = command
        if command == .scan { scanRequested = false }
        Task {
            defer { pending = nil }
            do {
                guard let client = await servicesStore.jellyfinClient(instanceId: id) else {
                    throw APIError.notConfigured
                }
                guard id == selectedInstanceId else { return }
                switch command {
                case .scan: try await client.refreshLibrary()
                case .pause(let session): try await client.pauseSession(session)
                case .resume(let session): try await client.resumeSession(session)
                case .stop(let session): try await client.stopSession(session)
                }
                guard id == selectedInstanceId else { return }
                if command == .scan {
                    scanRequested = true
                } else {
                    await fetchDashboard()
                }
            } catch {
                guard id == selectedInstanceId else { return }
                if case .httpError(statusCode: 403, body: _)? = error as? APIError {
                    actionError = t.jellyfinActionForbidden
                } else {
                    actionError = (error as? APIError)?.localizedDescription ?? error.localizedDescription
                }
            }
        }
    }

    private func selectInstance(_ id: UUID) {
        scanRequested = false
        actionError = nil
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .jellyfin)
        snapshot = nil
        state = .loading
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
