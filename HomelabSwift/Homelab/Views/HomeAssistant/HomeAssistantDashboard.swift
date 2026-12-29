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
                    Text(t.haEmpty)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                        .padding(.vertical, 24)
                }
                ForEach(groups) { group in
                    Text("\(group.domain) · \(group.entities.count)")
                        .font(.headline)
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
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
        VStack(alignment: .leading, spacing: 8) {
            Text(snapshot.name).font(.title3.weight(.semibold).monospacedDigit())
            Text("\(snapshot.version) · \(snapshot.config.timeZone ?? "—")")
            if !snapshot.config.units.isEmpty {
                Text(String(format: t.haUnits, snapshot.config.units.joined(separator: " · ")))
            }
            if let count = snapshot.config.componentCount {
                Text(String(format: t.haComponents, "\(count)"))
            }
            Text(String(format: t.haCount, "\(snapshot.entities.count)"))
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.padding)
        .panelSurface()
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(AppTheme.textMuted)
            TextField(t.haSearch, text: $searchQuery)
                .font(.subheadline)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
        }
        .padding(AppTheme.innerPadding)
        .panelSurface()
    }

    private func entityRow(_ entity: HomeAssistantEntity) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entity.name).font(.subheadline.weight(.semibold))
            if entity.name != entity.id {
                Text(entity.id)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
            Text(entity.displayState).font(.headline)
            if let changed = entity.lastChanged {
                Text(String(format: t.haChanged, Formatters.formatDate(changed)))
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.padding)
        .panelSurface()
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
