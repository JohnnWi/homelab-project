import SwiftUI

struct HomeAssistantDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: HomeAssistantDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle
    @State private var searchQuery = ""

    @State private var busyEntities: Set<String> = []
    @State private var actionError: String?
    @State private var refreshID = UUID()

    private let accent = ServiceType.homeAssistant.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .homeAssistant,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                let groups = snapshot.groups(matching: searchQuery)
                infoCard(snapshot)
                searchField
                if groups.isEmpty {
                    StateMessage(icon: "magnifyingglass", title: t.haEmpty)
                }
                ForEach(groups) { group in
                    HStack {
                        Text(group.domain)
                            .sectionLabel()
                        Spacer()
                        HeaderCount(value: group.entities.count)
                    }
                    .padding(.top, 4)

                    // Every row is its own lazy cell: a domain can hold hundreds of entities.
                    ForEach(group.entities) { entity in
                        entityRow(entity)
                    }
                }
            }
        }
        .navigationTitle(ServiceType.homeAssistant.displayName)
        .alert(t.error, isPresented: Binding(
            get: { actionError != nil },
            set: { if !$0 { actionError = nil } }
        )) {
            Button(t.close, role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func infoCard(_ snapshot: HomeAssistantDashboardSnapshot) -> some View {
        HomelabPanel(title: snapshot.name, icon: "house", accent: ServiceType.homeAssistant.colors.primary) {
            Tag(snapshot.version)
        } content: {
            Text(snapshot.config.timeZone ?? "—")
            if !snapshot.config.units.isEmpty {
                Text(String(format: t.haUnits, snapshot.config.units.joined(separator: " · ")))
            }
            if let count = snapshot.config.componentCount {
                Text(String(format: t.haComponents, "\(count)"))
            }
            Text(String(format: t.haCount, "\(snapshot.entities.count)"))
        }
        .font(.subheadline.monospacedDigit())
        .foregroundStyle(AppTheme.textMuted)
    }

    private var searchField: some View {
        SearchField(prompt: t.haSearch, text: $searchQuery)
    }

    private func entityRow(_ entity: HomeAssistantEntity) -> some View {
        let changed = entity.lastChanged.map { String(format: t.haChanged, Formatters.formatDate($0)) }
        return HStack(alignment: .firstTextBaseline, spacing: AppTheme.innerPadding) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entity.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                ForEach([entity.name == entity.id ? nil : entity.id, changed].compactMap { $0 }, id: \.self) { line in
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(entity.displayState)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppTheme.text)
                .multilineTextAlignment(.trailing)
            control(for: entity)
                .disabled(busyEntities.contains(entity.id))
                .tint(accent)
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(AppTheme.innerPadding)
        .panelSurface(cornerRadius: AppTheme.smallRadius)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func control(for entity: HomeAssistantEntity) -> some View {
        switch entity.domain {
        case "switch", "light", "input_boolean":
            Toggle(entity.name, isOn: Binding(
                get: { entity.state == "on" },
                set: { perform($0 ? "turn_on" : "turn_off", for: entity) }
            ))
            .labelsHidden()
        case "scene":
            Button(t.haActivate) { perform("turn_on", for: entity) }
        case "automation":
            Button(t.actionStart) { perform("trigger", for: entity) }
        case "script":
            Button(t.haRun) { perform("turn_on", for: entity) }
        default:
            EmptyView()
        }
    }

    private func perform(_ service: String, for entity: HomeAssistantEntity) {
        guard busyEntities.insert(entity.id).inserted else { return }
        let id = selectedInstanceId
        Task {
            defer { if id == selectedInstanceId { busyEntities.remove(entity.id) } }
            do {
                guard let client = await servicesStore.homeAssistantClient(instanceId: id) else {
                    throw APIError.notConfigured
                }
                guard id == selectedInstanceId else { return }
                try await client.callService(domain: entity.domain, service: service, entityId: entity.id)
                guard id == selectedInstanceId else { return }
                await fetchDashboard()
            } catch {
                guard id == selectedInstanceId else { return }
                actionError = "\(entity.name) — \(error.localizedDescription)"
            }
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .homeAssistant)
        busyEntities.removeAll()
        actionError = nil
        snapshot = nil
        searchQuery = ""
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let requestID = UUID()
        refreshID = requestID
        guard let client = await servicesStore.homeAssistantClient(instanceId: id) else {
            guard refreshID == requestID else { return }
            state = .error(.notConfigured)
            return
        }
        // Keep the list on screen while refreshing: replacing it would cancel pull-to-refresh.
        if case .loaded = state {} else { state = .loading }
        do {
            let result = try await client.getDashboardSnapshot()
            guard refreshID == requestID, id == selectedInstanceId, !Task.isCancelled else { return }
            snapshot = result
            state = .loaded(Void())
        } catch {
            guard refreshID == requestID, id == selectedInstanceId, !Task.isCancelled else { return }
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
