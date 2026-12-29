import SwiftUI

struct LinkdingDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: LinkdingDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var refreshId = UUID()

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .linkding,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                card(t.linkdingOverview, icon: "bookmark") {
                    KeyValueRow(label: t.linkdingUser, value: snapshot.username ?? "—")
                    KeyValueRow(label: t.linkdingActive, value: count(snapshot.bookmarks.value?.count))
                    KeyValueRow(label: t.linkdingArchived, value: count(snapshot.archived.value))
                    KeyValueRow(label: t.linkdingTags, value: count(snapshot.tags.value?.count))
                }
                card(t.linkdingRecent, icon: "clock") {
                    panelContent(snapshot.bookmarks) { page in
                        if page.results.isEmpty { PanelNote(t.linkdingEmpty) }
                        ForEach(page.results) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: item.title).font(.headline)
                                if item.title != item.url { Text(verbatim: item.url) }
                                if !item.tags.isEmpty { Text(verbatim: item.tags.joined(separator: " · ")) }
                                if item.unread { PanelNote(t.linkdingUnread) }
                                if item.archived { PanelNote(t.linkdingMarker) }
                                PanelNote(item.added?.formatted() ?? "—")
                            }
                        }
                    }
                }
                card(t.linkdingTags, icon: "tag") {
                    panelContent(snapshot.tags) { page in
                        if page.results.isEmpty {
                            PanelNote(t.linkdingEmpty)
                        } else {
                            Text(verbatim: page.results.map(\.name).joined(separator: " · "))
                        }
                    }
                }
            }
        }
        .navigationTitle(ServiceType.linkding.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    private func card<Content: View>(_ title: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.linkding.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    @ViewBuilder
    private func panelContent<Value: Sendable, Content: View>(
        _ panel: LinkdingPanel<Value>,
        @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch panel {
        case .available(let value):
            content(value)
        case .forbidden:
            unavailable(t.linkdingForbidden)
        case .failed:
            unavailable(t.linkdingFailed)
        }
    }

    private func unavailable(_ message: String) -> some View {
        PanelNote(message)
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .linkding)
        snapshot = nil
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        guard let client = await servicesStore.linkdingClient(instanceId: id) else {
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
