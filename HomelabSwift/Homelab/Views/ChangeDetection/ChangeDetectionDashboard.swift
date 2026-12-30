import SwiftUI

struct ChangeDetectionDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: ChangeDetectionDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var refreshId = UUID()

    @State private var writing = false
    @State private var confirmation: String?

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .changedetection,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                card(t.changedetectionInstance, icon: "eye") {
                    KeyValueRow(label: t.changedetectionVersion, value: snapshot.info.version)
                    KeyValueRow(label: t.changedetectionSites, value: count(snapshot.info.watchCount))
                    if let size = snapshot.info.queueSize {
                        KeyValueRow(label: t.changedetectionQueue, value: count(size))
                    }
                    if snapshot.watches.isEmpty { PanelNote(t.changedetectionEmpty) }
                }
                ForEach(snapshot.watches) { watch in
                    card(watch.title, icon: "globe") {
                        HStack {
                            if watch.lastError != nil {
                                ToneBadge(tone: .error, label: t.changedetectionError)
                            }
                            if watch.paused {
                                ToneBadge(tone: .warning, label: t.changedetectionPaused)
                            }
                        }
                        KeyValueRow(label: t.changedetectionChecked, value: watch.lastChecked.map(timestamp) ?? "—")
                        if let changed = watch.lastChanged {
                            KeyValueRow(label: t.changedetectionChanged, value: timestamp(changed))
                        }
                        if !watch.paused {
                            Button {
                                submit(snapshot, watch, .recheck)
                            } label: {
                                Label(t.changedetectionRecheck, systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(.filled)
                            .disabled(writing)
                        }
                        Button {
                            submit(snapshot, watch, .pause(!watch.paused))
                        } label: {
                            Label(watch.paused ? t.changedetectionResume : t.changedetectionPause,
                                  systemImage: watch.paused ? "play" : "pause")
                        }
                        .buttonStyle(.bordered)
                        .disabled(writing)
                    }
                }
            }
        }
        .alert(confirmation ?? "", isPresented: Binding(
            get: { confirmation != nil },
            set: { if !$0 { confirmation = nil } }
        )) {
            Button(t.close) { confirmation = nil }
        }
        .navigationTitle(ServiceType.changedetection.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    private func card<Content: View>(_ title: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.changedetection.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    private func timestamp(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    private func submit(_ source: ChangeDetectionDashboardSnapshot, _ watch: ChangeDetectionWatch,
                        _ action: ChangeDetectionAPIClient.Action) {
        guard !writing, source.base == snapshot?.base else { return }
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        writing = true
        Task {
            defer { writing = false }
            do {
                guard let client = await servicesStore.changedetectionClient(instanceId: id) else {
                    throw APIError.notConfigured
                }
                try await client.perform(action, watch: watch, base: source.base)
                guard selectedInstanceId == id, refreshId == requestId else { return }
                switch action {
                case .recheck: confirmation = t.changedetectionQueued
                case .pause: confirmation = t.changedetectionUpdated
                }
                let result = try await client.reload(base: source.base)
                guard selectedInstanceId == id, refreshId == requestId else { return }
                snapshot = result
                state = .loaded(Void())
            } catch {
                guard selectedInstanceId == id, refreshId == requestId else { return }
                state = .error(error as? APIError ?? .networkError(error))
            }
        }
    }

    private func selectInstance(_ id: UUID) {
        guard id != selectedInstanceId else { return }
        confirmation = nil
        snapshot = nil
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .changedetection)
        state = .loading
    }

    private func fetchDashboard() async {
        guard !writing || snapshot == nil else { return }
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        guard let client = await servicesStore.changedetectionClient(instanceId: id) else {
            guard refreshId == requestId else { return }
            state = .error(.notConfigured)
            return
        }
        // Keep the content on screen while refreshing: replacing it would cancel pull-to-refresh.
        if case .loaded = state {} else { state = .loading }
        do {
            let result = try await client.getSummary()
            guard refreshId == requestId, id == selectedInstanceId, !Task.isCancelled else { return }
            snapshot = result
            state = .loaded(Void())
        } catch {
            guard refreshId == requestId, id == selectedInstanceId, !Task.isCancelled else { return }
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
