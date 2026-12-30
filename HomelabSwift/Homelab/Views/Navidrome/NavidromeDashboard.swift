import SwiftUI

struct NavidromeDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: NavidromeDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var refreshId = UUID()

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .navidrome,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                card(t.navidromeServer, icon: "server.rack") {
                    KeyValueRow(label: snapshot.server.type ?? t.serviceNavidrome,
                                value: snapshot.server.serverVersion ?? snapshot.server.version)
                }
                card(t.navidromeLibrary, icon: "music.note.list") {
                    panelContent(snapshot.library) { library in
                        KeyValueRow(label: t.navidromeArtists, value: count(library.artists))
                        KeyValueRow(label: t.navidromeAlbums, value: count(library.albums))
                    }
                    panelContent(snapshot.songs) { songs in
                        if let songs { KeyValueRow(label: t.navidromeSongs, value: count(songs)) }
                    }
                }
                card(t.navidromeRecent, icon: "opticaldisc") {
                    panelContent(snapshot.recent) { albums in
                        if albums.isEmpty { PanelNote(t.navidromeEmpty) }
                        ForEach(albums.indices, id: \.self) { index in
                            let album = albums[index]
                            Text(album.name).font(.headline)
                            details(album.artist, album.year)
                        }
                    }
                }
                card(t.navidromePlaying, icon: "waveform") {
                    panelContent(snapshot.playing) { entries in
                        if entries.isEmpty { PanelNote(t.navidromeIdle) }
                        ForEach(entries.indices, id: \.self) { index in
                            let entry = entries[index]
                            Text(entry.title).font(.headline)
                            details(entry.artist, entry.album)
                            KeyValueRow(label: entry.username, value: String(format: t.navidromeAgo, entry.minutesAgo))
                        }
                    }
                }
            }
        }
        .navigationTitle(ServiceType.navidrome.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    private func card<Content: View>(_ title: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.navidrome.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    @ViewBuilder
    private func panelContent<Value: Sendable, Content: View>(
        _ panel: NavidromePanel<Value>,
        @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch panel {
        case .available(let value):
            content(value)
        case .failed:
            PanelNote(t.minifluxFailed)
        }
    }

    @ViewBuilder
    private func details(_ first: String?, _ second: String?) -> some View {
        let text = [first, second].compactMap { $0 }.joined(separator: " · ")
        if !text.isEmpty { PanelNote(text) }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .navidrome)
        snapshot = nil
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        guard let client = await servicesStore.navidromeClient(instanceId: id) else {
            guard refreshId == requestId else { return }
            state = .error(.notConfigured)
            return
        }
        // Keep the content on screen while refreshing: replacing it would cancel pull-to-refresh.
        if case .loaded = state {} else { state = .loading }
        do {
            let result = try await client.getDashboardSnapshot()
            guard refreshId == requestId, id == selectedInstanceId, !Task.isCancelled else { return }
            snapshot = result
            state = .loaded(Void())
        } catch {
            guard refreshId == requestId, id == selectedInstanceId, !Task.isCancelled else { return }
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
