import SwiftUI

struct MinifluxDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: MinifluxDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var refreshId = UUID()

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .miniflux,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                card(t.minifluxOverview, icon: "chart.bar") {
                    KeyValueRow(label: t.minifluxUser, value: snapshot.profile.username)
                    KeyValueRow(label: t.minifluxFeeds, value: count(snapshot.feeds.value?.count))
                    KeyValueRow(label: t.minifluxCategories, value: count(snapshot.categories.value?.count))
                    KeyValueRow(label: t.minifluxUnread, value: count(snapshot.counters.value?.unread))
                    KeyValueRow(label: t.minifluxRead, value: count(snapshot.counters.value?.read))
                }
                card(t.minifluxFeeds, icon: "dot.radiowaves.left.and.right") {
                    panelContent(snapshot.feeds) { feeds in
                        if feeds.isEmpty { PanelNote(t.minifluxEmpty) }
                        ForEach(feeds) { feed in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(feed.title).font(.headline)
                                if let category = feed.category { PanelNote(category.title) }
                                let unread = snapshot.counters.value.map { $0.unreads[String(feed.id)] ?? 0 }
                                KeyValueRow(label: t.minifluxUnread, value: count(unread))
                                if let errors = feed.parsingErrorCount, errors > 0 {
                                    PanelNote(String(format: t.minifluxErrors, count(errors)))
                                }
                                if feed.disabled == true { PanelNote(t.minifluxDisabled) }
                            }
                        }
                    }
                }
                card(t.minifluxEntries, icon: "newspaper") {
                    panelContent(snapshot.entries) { page in
                        if page.entries.isEmpty { PanelNote(t.minifluxEmpty) }
                        ForEach(page.entries) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.title).font(.headline)
                                if let feed = entry.feed { PanelNote(feed.title) }
                                PanelNote(entry.publishedAt?.formatted(date: .abbreviated, time: .standard) ?? "—")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(ServiceType.miniflux.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    private func card<Content: View>(_ title: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.miniflux.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    @ViewBuilder
    private func panelContent<Value: Sendable, Content: View>(
        _ panel: MinifluxPanel<Value>,
        @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch panel {
        case .available(let value):
            content(value)
        case .forbidden:
            unavailable(t.minifluxForbidden)
        case .failed:
            unavailable(t.minifluxFailed)
        }
    }

    private func unavailable(_ message: String) -> some View {
        PanelNote(message)
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .miniflux)
        snapshot = nil
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        guard let client = await servicesStore.minifluxClient(instanceId: id) else {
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
