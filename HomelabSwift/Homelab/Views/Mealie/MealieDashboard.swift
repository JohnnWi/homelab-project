import SwiftUI

struct MealieDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: MealieDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var refreshId = UUID()

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .mealie,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                card(t.mealieStatistics, icon: "chart.bar") {
                    panelContent(snapshot.statistics) { stats in
                        KeyValueRow(label: t.mealieRecipes, value: count(stats.totalRecipes))
                        KeyValueRow(label: t.mealieUsers, value: count(stats.totalUsers))
                        KeyValueRow(label: t.mealieCategories, value: count(stats.totalCategories))
                        KeyValueRow(label: t.mealieTags, value: count(stats.totalTags))
                        KeyValueRow(label: t.mealieTools, value: count(stats.totalTools))
                    }
                }
                card(t.mealieRecent, icon: "book") {
                    panelContent(snapshot.recent) { recipes in
                        if recipes.isEmpty { PanelNote(t.mealieEmpty) }
                        ForEach(recipes.indices, id: \.self) { index in
                            let recipe = recipes[index]
                            let rating = recipe.rating.map { "★ " + $0.formatted(.number.precision(.fractionLength(0...3))) }
                            let details = [recipe.category, rating].compactMap { $0 }.joined(separator: " · ")
                            KeyValueRow(label: recipe.name, value: details)
                        }
                    }
                }
                card(t.mealieToday, icon: "calendar") {
                    panelContent(snapshot.today) { meals in
                        if meals.isEmpty { PanelNote(t.mealieNoMeals) }
                        ForEach(meals.indices, id: \.self) { index in
                            Text(meals[index])
                        }
                    }
                }
            }
        }
        .navigationTitle(ServiceType.mealie.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    private func card<Content: View>(_ title: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.mealie.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    @ViewBuilder
    private func panelContent<Value: Sendable, Content: View>(
        _ panel: MealiePanel<Value>,
        @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch panel {
        case .available(let value):
            content(value)
        case .forbidden:
            unavailable(t.mealieForbidden)
        case .failed:
            unavailable(t.mealieFailed)
        }
    }

    private func unavailable(_ message: String) -> some View {
        PanelNote(message)
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .mealie)
        snapshot = nil
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        guard let client = await servicesStore.mealieClient(instanceId: id) else {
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
