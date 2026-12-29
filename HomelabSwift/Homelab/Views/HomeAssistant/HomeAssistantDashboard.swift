import SwiftUI

struct HomeAssistantDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: HomeAssistantDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle
    @State private var searchQuery = ""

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
        }
        .padding(AppTheme.innerPadding)
        .panelSurface(cornerRadius: AppTheme.smallRadius)
        .accessibilityElement(children: .combine)
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .homeAssistant)
        snapshot = nil
        searchQuery = ""
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        guard let client = await servicesStore.homeAssistantClient(instanceId: id) else {
            state = .error(.notConfigured)
            return
        }
        // Keep the list on screen while refreshing: replacing it would cancel pull-to-refresh.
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
