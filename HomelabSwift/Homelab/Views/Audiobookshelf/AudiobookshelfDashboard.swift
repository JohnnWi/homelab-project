import SwiftUI

struct AudiobookshelfDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: AudiobookshelfDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var refreshId = UUID()

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .audiobookshelf,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                card(t.audiobookshelfLibraries, icon: "books.vertical") {
                    panelContent(snapshot.libraries) { libraries in
                        if libraries.isEmpty { PanelNote(t.audiobookshelfEmpty) }
                        if libraries.count > AudiobookshelfDashboardSnapshot.libraryLimit {
                            PanelNote(t.audiobookshelfLimit)
                        }
                        ForEach(libraries) { library in
                            let type = library.mediaType == "book" ? t.audiobookshelfBooks : t.audiobookshelfPodcasts
                            KeyValueRow(label: library.name, value: type + " · " + count(library.count))
                        }
                    }
                }
                card(t.audiobookshelfRecent, icon: "clock") {
                    panelContent(snapshot.recent) { items in
                        if items.isEmpty { PanelNote(t.audiobookshelfEmpty) }
                        ForEach(items.indices, id: \.self) { index in
                            KeyValueRow(label: items[index].title, value: items[index].library)
                        }
                    }
                }
                card(t.audiobookshelfProgress, icon: "headphones") {
                    panelContent(snapshot.progress) { number in
                        KeyValueRow(label: t.audiobookshelfItems, value: count(number))
                    }
                }
            }
        }
        .navigationTitle(ServiceType.audiobookshelf.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    private func card<Content: View>(_ title: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.audiobookshelf.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    @ViewBuilder
    private func panelContent<Value: Sendable, Content: View>(
        _ panel: AudiobookshelfPanel<Value>,
        @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch panel {
        case .available(let value):
            content(value)
        case .forbidden:
            unavailable(t.audiobookshelfForbidden)
        case .failed:
            unavailable(t.audiobookshelfFailed)
        }
    }

    private func unavailable(_ message: String) -> some View {
        PanelNote(message)
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .audiobookshelf)
        snapshot = nil
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        guard let client = await servicesStore.audiobookshelfClient(instanceId: id) else {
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
