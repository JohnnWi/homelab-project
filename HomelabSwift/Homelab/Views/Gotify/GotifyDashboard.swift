import SwiftUI

struct GotifyDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: GotifyDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var refreshId = UUID()

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .gotify,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                card(t.gotifyServer, icon: "server.rack") {
                    panelContent(snapshot.server) { status in
                        KeyValueRow(label: t.gotifyVersion, value: status.version)
                        KeyValueRow(label: t.gotifyHealth, value: status.health.health)
                        KeyValueRow(label: t.gotifyDatabase, value: status.health.database)
                        KeyValueRow(label: t.gotifyUser, value: status.user)
                    }
                }
                card(t.gotifyApps, icon: "square.grid.2x2") {
                    panelContent(snapshot.applications) { apps in
                        if apps.isEmpty { PanelNote(t.gotifyEmpty) }
                        ForEach(apps) { app in
                            Text(app.name).bold()
                            if let text = app.description, !text.isEmpty { Text(text) }
                            KeyValueRow(label: t.gotifyDefault, value: count(app.defaultPriority))
                        }
                    }
                }
                card(t.gotifyClients, icon: "desktopcomputer") {
                    panelContent(snapshot.clients) { clients in
                        if clients.isEmpty { PanelNote(t.gotifyEmpty) }
                        ForEach(clients) { client in
                            Text(client.name).bold()
                            KeyValueRow(label: t.gotifyUsed, value: client.lastUsedDate?.formatted() ?? "—")
                        }
                    }
                }
                card(t.gotifyMessages, icon: "bell") {
                    panelContent(snapshot.messages) { messages in
                        if messages.isEmpty { PanelNote(t.gotifyEmpty) }
                        ForEach(messages) { item in
                            Text(item.applicationName(in: snapshot.apps)).bold()
                            if let title = item.title, !title.isEmpty { Text(title).font(.headline) }
                            Text(item.message)
                            KeyValueRow(label: t.gotifyPriority, value: count(item.priority))
                            PanelNote(item.sentAt?.formatted() ?? "—")
                        }
                    }
                }
            }
        }
        .navigationTitle(ServiceType.gotify.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    private func card<Content: View>(_ title: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.gotify.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    @ViewBuilder
    private func panelContent<Value: Sendable, Content: View>(
        _ panel: GotifyPanel<Value>,
        @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch panel {
        case .available(let value):
            content(value)
        case .forbidden:
            unavailable(t.gotifyForbidden)
        case .failed:
            unavailable(t.gotifyFailed)
        }
    }

    private func unavailable(_ message: String) -> some View {
        PanelNote(message)
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .gotify)
        snapshot = nil
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        guard let client = await servicesStore.gotifyClient(instanceId: id) else {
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
