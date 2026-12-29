import SwiftUI

struct HealthchecksDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedInstanceId: UUID
    @State private var state: LoadableState<Void> = .idle
    @State private var checks: [HealthchecksCheck] = []
    @State private var channels: [HealthchecksChannel] = []
    @State private var showBadges = false
    @State private var showChannels = false
    @State private var showEditor = false
    @State private var editingCheck: HealthchecksCheck?

    private let healthchecksColor = ServiceType.healthchecks.colors.primary
    private let smoothAnimation = AppTheme.motion

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .healthchecks,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchDashboard(force: true) }
        ) {
            overviewCard
            if isReadOnlyKey {
                readOnlyBanner
            }
        }
        .animation(smoothAnimation, value: isReadOnlyKey)
        .animation(smoothAnimation, value: checks.count)
        .navigationTitle(localizer.t.serviceHealthchecks)
        .navigationDestination(for: HealthchecksListRoute.self) { route in
            HealthchecksChecksList(instanceId: route.instanceId, filter: route.filter)
        }
        .navigationDestination(for: HealthchecksCheckRoute.self) { route in
            HealthchecksCheckDetail(instanceId: route.instanceId, check: route.check, channels: channels)
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !isReadOnlyKey {
                    Button {
                        editingCheck = nil
                        showEditor = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }

                Menu {
                    Button(localizer.t.healthchecksIntegrations) {
                        showChannels = true
                    }
                    Button(localizer.t.healthchecksBadges) {
                        showBadges = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showBadges) {
            HealthchecksBadgesView(instanceId: selectedInstanceId)
        }
        .sheet(isPresented: $showChannels) {
            HealthchecksChannelsView(instanceId: selectedInstanceId)
        }
        .sheet(isPresented: $showEditor) {
            HealthchecksCheckEditor(instanceId: selectedInstanceId, existing: editingCheck) {
                await fetchDashboard(force: true)
            }
        }
        .task(id: selectedInstanceId) {
            state = .idle
            await fetchDashboard(force: true)
        }
    }

    private func selectInstance(_ id: UUID) {
        withAnimation(AppTheme.motion) {
            selectedInstanceId = id
            servicesStore.setPreferredInstance(id: id, for: .healthchecks)
            checks = []
            channels = []
            state = .idle
        }
    }

    private var overviewCard: some View {
        func count(_ status: String) -> String {
            "\(checks.filter { $0.status == status }.count)"
        }
        return LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
            summaryTile(title: localizer.t.healthchecksChecks, value: "\(checks.count)", icon: "checkmark.seal", filter: .all)
            summaryTile(title: localizer.t.healthchecksUp, value: count("up"), icon: "checkmark.circle", filter: .up)
            summaryTile(title: localizer.t.healthchecksGrace, value: count("grace"), icon: "clock", filter: .grace)
            summaryTile(title: localizer.t.healthchecksDown, value: count("down"), icon: "xmark.octagon", filter: .down)
            summaryTile(title: localizer.t.healthchecksPaused, value: count("paused"), icon: "pause.circle", filter: .paused)
            summaryTile(title: localizer.t.healthchecksNew, value: count("new"), icon: "sparkles", filter: .new)
        }
    }

    private var readOnlyBanner: some View {
        HealthchecksReadOnlyBanner()
            .transition(.opacity)
    }

    /// A key is considered read-only when NO check has a writable identifier.
    /// This covers both `uuid` (standard key) and `unique_key` (read-only API key response).
    private var isReadOnlyKey: Bool {
        !checks.isEmpty && checks.allSatisfy { $0.uuid == nil && $0.uniqueKey == nil }
    }

    private func fetchDashboard(force: Bool) async {
        if state.isLoading { return }
        if case .loaded = state, !force { return }
        state = .loading
        do {
            guard let client = await servicesStore.healthchecksClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }
            async let checksTask = client.listChecks()
            async let channelsTask = client.listChannels()

            let loadedChecks = try await checksTask
            let loadedChannels: [HealthchecksChannel]
            do {
                loadedChannels = try await channelsTask
            } catch {
                loadedChannels = []
            }

            checks = loadedChecks
            channels = loadedChannels
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}

private struct HealthchecksChecksList: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var state: LoadableState<Void> = .idle
    @State private var checks: [HealthchecksCheck] = []
    @State private var channels: [HealthchecksChannel] = []
    @State private var searchText: String = ""
    @State private var filter: HealthchecksStatusFilter


    @State private var showEditor = false
    @State private var editingCheck: HealthchecksCheck?
    @State private var showBadges = false
    @State private var showChannels = false

    private let healthchecksColor = ServiceType.healthchecks.colors.primary
    private let smoothAnimation = AppTheme.motion

    init(instanceId: UUID, filter: HealthchecksStatusFilter) {
        self.instanceId = instanceId
        _filter = State(initialValue: filter)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .healthchecks,
            instanceId: instanceId,
            state: state,
            onRefresh: { await fetchChecks(force: true) }
        ) {
            if isReadOnlyKey {
                HealthchecksReadOnlyBanner()
            }
            searchBar
            filterChips
            checksList
        }
        .animation(smoothAnimation, value: filter)
        .animation(smoothAnimation, value: searchText)
        .animation(smoothAnimation, value: checks.count)
        .navigationTitle(localizer.t.healthchecksChecks)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !isReadOnlyKey {
                    Button {
                        editingCheck = nil
                        showEditor = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }

                Menu {
                    Button(localizer.t.healthchecksIntegrations) {
                        showChannels = true
                    }
                    Button(localizer.t.healthchecksBadges) {
                        showBadges = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showBadges) {
            HealthchecksBadgesView(instanceId: instanceId)
        }
        .sheet(isPresented: $showChannels) {
            HealthchecksChannelsView(instanceId: instanceId)
        }
        .sheet(isPresented: $showEditor) {
            HealthchecksCheckEditor(instanceId: instanceId, existing: editingCheck) {
                await fetchChecks(force: true)
            }
        }
        .task { await fetchChecks(force: false) }
    }

    private var searchBar: some View {
        SearchField(prompt: localizer.t.healthchecksSearch, text: $searchText)
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing) {
                ForEach(HealthchecksStatusFilter.allCases, id: \.self) { item in
                    FilterChip(title: item.title(localizer), selected: filter == item, tint: healthchecksColor) {
                        HapticManager.light()
                        withAnimation(AppTheme.motion) {
                            filter = item
                        }
                    }
                }
            }
        }
    }

    private var checksList: some View {
        let filtered = filteredChecks
        return Group {
            if filtered.isEmpty && !state.isLoading {
                emptyState
            } else {
                ForEach(filtered) { check in
                    if let apiId = check.apiIdentifier {
                        NavigationLink(value: HealthchecksCheckRoute(instanceId: instanceId, checkId: apiId, check: check)) {
                            HealthchecksCheckCard(check: check)
                        }
                        .buttonStyle(PressableCardButtonStyle())
                        .hoverEffect(.highlight)
                        .contextMenu {
                            if let pingUrl = check.pingUrl {
                                Button(localizer.t.healthchecksCopyPingUrl) {
                                    UIPasteboard.general.string = pingUrl
                                }
                            }
                        }
                    } else {
                        // Read-only check: show card with a subtle visual hint.
                        HealthchecksCheckCard(check: check, isLocked: true)
                            .overlay (alignment: .topTrailing) {
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.textMuted)
                                    .padding(AppTheme.padding)
                                    .accessibilityHidden(true)
                            }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        StateMessage(icon: "checkmark.seal", title: localizer.t.healthchecksNoChecks)
    }

    private var filteredChecks: [HealthchecksCheck] {
        var items = checks
        if filter != .all {
            items = items.filter { $0.status == filter.rawValue }
        }
        if !searchText.isEmpty {
            let needle = searchText.lowercased()
            items = items.filter { check in
                check.name.lowercased().contains(needle)
                || (check.desc?.lowercased().contains(needle) ?? false)
                || check.tagsList.contains(where: { $0.lowercased().contains(needle) })
            }
        }
        return items.sorted { lhs, rhs in
            let order = HealthchecksStatusFilter.sortOrder
            let lIndex = order.firstIndex(of: lhs.status) ?? order.count
            let rIndex = order.firstIndex(of: rhs.status) ?? order.count
            if lIndex != rIndex { return lIndex < rIndex }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private var isReadOnlyKey: Bool {
        !checks.isEmpty && checks.allSatisfy { $0.uuid == nil }
    }

    private func fetchChecks(force: Bool) async {
        if state.isLoading { return }
        if case .loaded = state, !force { return }
        state = .loading
        do {
            guard let client = await servicesStore.healthchecksClient(instanceId: instanceId) else {
                state = .error(.notConfigured)
                return
            }
            async let checksTask = client.listChecks()
            async let channelsTask = client.listChannels()

            let loadedChecks = try await checksTask
            let loadedChannels: [HealthchecksChannel]
            do {
                loadedChannels = try await channelsTask
            } catch {
                loadedChannels = []
            }

            checks = loadedChecks
            channels = loadedChannels
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}

private struct HealthchecksListRoute: Hashable {
    let instanceId: UUID
    let filter: HealthchecksStatusFilter
}

private enum HealthchecksStatusFilter: String, CaseIterable {
    case all
    case up
    case grace
    case down
    case paused
    case new

    static let sortOrder: [String] = [
        "down",
        "grace",
        "new",
        "paused",
        "up"
    ]

    @MainActor func title(_ localizer: Localizer) -> String {
        switch self {
        case .all: return localizer.t.healthchecksAll
        case .up: return localizer.t.healthchecksUp
        case .grace: return localizer.t.healthchecksGrace
        case .down: return localizer.t.healthchecksDown
        case .paused: return localizer.t.healthchecksPaused
        case .new: return localizer.t.healthchecksNew
        }
    }
}

private struct HealthchecksCheckRoute: Hashable {
    let instanceId: UUID
    let checkId: String
    let check: HealthchecksCheck
}

private extension HealthchecksDashboard {
    func summaryTile(title: String, value: String, icon: String, filter: HealthchecksStatusFilter) -> some View {
        NavigationLink(value: HealthchecksListRoute(instanceId: selectedInstanceId, filter: filter)) {
            MetricTile(
                label: title,
                value: value,
                icon: icon,
                tint: filter == .all ? healthchecksColor : AppTheme.statusColor(for: filter.rawValue)
            )
        }
        .buttonStyle(PressableCardButtonStyle())
    }
}

private struct HealthchecksCheckCard: View {
    let check: HealthchecksCheck
    var isLocked = false
    @Environment(Localizer.self) private var localizer

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(spacing: AppTheme.tileSpacing) {
                Text(check.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                StatusBadge(status: check.status, compact: true)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .opacity(isLocked ? 0 : 1)
                    .accessibilityHidden(true)
            }
            if let desc = check.desc, !desc.isEmpty {
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            if !check.tagsList.isEmpty {
                FlexibleTagRow(tags: check.tagsList)
            }
            Hairline().padding(.vertical, 4)
            LazyVGrid(columns: twoColumnGrid, alignment: .leading, spacing: AppTheme.innerPadding) {
                figure(localizer.t.healthchecksLastPing, formattedDate(check.lastPing))
                figure(localizer.t.healthchecksNextPing, formattedDate(check.nextPing))
                figure(scheduleLabel, scheduleValue)
                figure(localizer.t.healthchecksGracePeriod, graceValue)
            }
        }
        .padding(AppTheme.padding)
        .panelSurface(highlight: check.status == "down" ? AppTheme.danger.opacity(0.45) : nil)
    }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
            Text(value)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppTheme.text)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var scheduleLabel: String {
        if check.schedule != nil { return localizer.t.healthchecksSchedule }
        return localizer.t.healthchecksTimeout
    }

    private var scheduleValue: String {
        if let schedule = check.schedule, !schedule.isEmpty {
            return schedule
        }
        if let timeout = check.timeout { return "\(timeout)s" }
        return localizer.t.notAvailable
    }

    private var graceValue: String {
        guard let grace = check.grace else { return localizer.t.notAvailable }
        return "\(grace)s"
    }

    private func formattedDate(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return localizer.t.notAvailable }
        return Formatters.formatDate(value)
    }
}

struct HealthchecksReadOnlyBanner: View {
    @Environment(Localizer.self) private var localizer

    var body: some View {
        Notice(tone: .info, text: "\(localizer.t.healthchecksReadOnlyTitle). \(localizer.t.healthchecksReadOnlyMessage)")
    }
}
