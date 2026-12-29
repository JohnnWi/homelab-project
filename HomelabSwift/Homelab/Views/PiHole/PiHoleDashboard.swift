import SwiftUI
import Charts

// Maps to app/pihole/index.tsx

struct PiHoleDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var activeFetch: UUID?
    @State private var stats: PiholeStats?
    @State private var blocking: PiholeBlockingStatus?
    @State private var topBlocked: [PiholeTopItem] = []
    @State private var topDomains: [PiholeTopItem] = []
    @State private var topClients: [PiholeTopClient] = []
    @State private var history: [PiholeHistoryEntry] = []
    @State private var state: LoadableState<Void> = .idle
    @State private var isToggling = false
    @State private var toggleError: String?
    @State private var showToggleError = false
    @State private var showDisableOptions = false
    @State private var showCustomDisablePrompt = false
    @State private var customDisableMinutes = ""

    private let piholeColor = ServiceType.pihole.colors.primary
    private var isBlocking: Bool { blocking?.isEnabled ?? false }

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .pihole,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchAll
        ) {

            // Blocking toggle card
            blockingCard

            if let stats {
                // Stats overview
                statsOverview(stats)

                // Query activity bars
                queryActivitySection(stats)

                // Query history chart
                if !history.isEmpty {
                    queryHistoryChart
                }

                toolsCard(stats)
            }

            // Top blocked
            if !topBlocked.isEmpty {
                topListSection(
                    title: localizer.t.piholeTopBlocked,
                    items: topBlocked,
                    rankColor: piholeColor
                )
            }

            // Top domains
            if !topDomains.isEmpty {
                topDomainsSection
            }

            // Top clients
            if !topClients.isEmpty {
                topClientsSection
            }
        }
        .navigationTitle(localizer.t.servicePihole)
        .task(id: selectedInstanceId) { await fetchAll() }
        .onDisappear { activeFetch = nil }
        .alert(localizer.t.error, isPresented: $showToggleError) {
            Button(localizer.t.confirm, role: .cancel) { }
        } message: {
            Text(toggleError ?? localizer.t.errorUnknown)
        }
        .confirmationDialog(localizer.t.piholeDisableDesc, isPresented: $showDisableOptions, titleVisibility: .visible) {
            Button(localizer.t.piholeDisablePermanently, role: .destructive) { handleToggle(timer: nil) }
            Button(localizer.t.piholeDisable1h) { handleToggle(timer: 3600) }
            Button(localizer.t.piholeDisable5m) { handleToggle(timer: 300) }
            Button(localizer.t.piholeDisable1m) { handleToggle(timer: 60) }
            Button(localizer.t.piholeDisableCustom) {
                customDisableMinutes = ""
                showCustomDisablePrompt = true
            }
            Button(localizer.t.cancel, role: .cancel) { }
        }
        .alert(localizer.t.piholeCustomDisableTitle, isPresented: $showCustomDisablePrompt) {
            TextField(localizer.t.piholeCustomDisableMinutes, text: $customDisableMinutes)
                .keyboardType(.numberPad)
            Button(localizer.t.cancel, role: .cancel) { }
            Button(localizer.t.confirm) {
                if let minutes = Int(customDisableMinutes.trimmingCharacters(in: .whitespaces)), minutes > 0 {
                    handleToggle(timer: minutes * 60)
                }
            }
        } message: {
            Text(localizer.t.piholeCustomDisableDesc)
        }
    }

    private func selectInstance(_ id: UUID) {
        activeFetch = nil
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .pihole)
        stats = nil
        blocking = nil
        topBlocked = []
        topDomains = []
        topClients = []
        history = []
    }

    // MARK: - Blocking Card

    private var blockingCard: some View {
        BlockingCard(
            title: localizer.t.piholeBlocking,
            isEnabled: isBlocking,
            stateLabel: isBlocking ? localizer.t.piholeEnabled : localizer.t.piholeDisabled,
            detail: isBlocking ? localizer.t.piholeBlockingDesc : localizer.t.piholeDisableDesc,
            isBusy: isToggling
        ) {
            if isBlocking {
                showDisableOptions = true
            } else {
                handleToggle(timer: nil)
            }
        }
    }

    // MARK: - Stats Overview

    private func statsOverview(_ stats: PiholeStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localizer.t.piholeOverview.sentenceCased())
                .sectionLabel()

            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                statCard(icon: "magnifyingglass", iconBg: piholeColor, value: Formatters.formatNumber(stats.queries.total), label: localizer.t.piholeTotalQueries)
                statCard(icon: "hand.raised.fill", iconBg: AppTheme.danger, value: Formatters.formatNumber(stats.queries.blocked), label: localizer.t.piholeBlockedQueries)
                statCard(icon: "chart.bar.fill", iconBg: AppTheme.warning, value: String(format: "%.1f%%", stats.queries.percent_blocked), label: localizer.t.piholePercentBlocked)
                statCard(icon: "globe", iconBg: AppTheme.info, value: Formatters.formatNumber(stats.queries.unique_domains), label: localizer.t.piholeUniqueDomains)
            }
        }
    }

    private func statCard(icon: String, iconBg: Color, value: String, label: String) -> some View {
        MetricTile(label: label, value: value, icon: icon, tint: iconBg)
    }

    // MARK: - Query Activity

    private func queryActivitySection(_ stats: PiholeStats) -> some View {
        let maxQuery = max(stats.queries.total, 1)

        return HomelabPanel(title: localizer.t.piholeQueryActivity.sentenceCased(), icon: "waveform.path.ecg", accent: piholeColor) {
            activityBar(label: localizer.t.piholeBlockedQueries, value: stats.queries.blocked, max: maxQuery, color: AppTheme.danger)
            activityBar(label: localizer.t.piholeCached, value: stats.queries.cached, max: maxQuery, color: AppTheme.running)
            activityBar(label: localizer.t.piholeForwarded, value: stats.queries.forwarded, max: maxQuery, color: AppTheme.info)
        }
    }

    private func activityBar(label: String, value: Int, max: Int, color: Color) -> some View {
        ShareRow(
            label: label,
            value: Formatters.formatNumber(value),
            percent: Double(value) / Double(max) * 100,
            tint: color
        )
    }

    // MARK: - Query History Chart (Swift Charts)

    private var queryHistoryChart: some View {
        let recent = Array(history.suffix(24))
        return HomelabPanel(title: localizer.t.piholeQueriesOverTime.sentenceCased(), icon: "chart.bar.xaxis", accent: piholeColor, spacing: AppTheme.innerPadding) {
            Chart {
                ForEach(Array(recent.enumerated()), id: \.offset) { idx, entry in
                    BarMark(
                        x: .value("Time", idx),
                        y: .value("Allowed", entry.total - entry.blocked)
                    )
                    .foregroundStyle(AppTheme.running)
                    BarMark(
                        x: .value("Time", idx),
                        y: .value("Blocked", entry.blocked)
                    )
                    .foregroundStyle(AppTheme.danger)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3))
            }
            .frame(height: 140)

            ChartLegend(items: [
                (localizer.t.piholeFilterAllowed, AppTheme.running),
                (localizer.t.piholeFilterBlocked, AppTheme.danger)
            ])
        }
    }

    // MARK: - Tools Card

    private func toolsCard(_ stats: PiholeStats) -> some View {
        VStack(spacing: 0) {
            gravityRow(stats)
            Hairline()
            NavigationLink(destination: PiholeDomainListView(instanceId: selectedInstanceId)) {
                NavigationRow(icon: "list.bullet.rectangle.portrait", title: localizer.t.piholeDomainManagement, tint: piholeColor)
            }
            .buttonStyle(.plain)
            Hairline()
            NavigationLink(destination: PiholeQueryLogView(instanceId: selectedInstanceId)) {
                NavigationRow(icon: "text.append", title: localizer.t.piholeQueryLog, tint: piholeColor)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AppTheme.padding)
        .padding(.vertical, 4)
        .panelSurface()
    }

    private func gravityRow(_ stats: PiholeStats) -> some View {
        PanelRow(
            title: localizer.t.piholeGravity,
            detail: stats.gravity.last_update > 0 ? Formatters.formatUnixDate(stats.gravity.last_update) : nil
        ) {
            IconTile(icon: "cylinder.split.1x2", tint: piholeColor)
        } trailing: {
            Text(Formatters.formatNumber(stats.gravity.domains_being_blocked))
                .font(.headline.monospacedDigit())
                .foregroundStyle(AppTheme.text)
        }
    }

    // MARK: - Top Lists

    private func topListSection(title: String, items: [PiholeTopItem], rankColor: Color) -> some View {
        let maxCount = max(1, items.map(\.count).max() ?? 1)
        return HomelabPanel(title: title.sentenceCased()) {
            ForEach(items) { item in
                ShareRow(
                    label: item.domain,
                    value: Formatters.formatNumber(item.count),
                    percent: Double(item.count) / Double(maxCount) * 100,
                    tint: rankColor
                )
            }
        }
    }

    private var topDomainsSection: some View {
        topListSection(title: localizer.t.piholeTopDomains, items: topDomains, rankColor: AppTheme.info)
    }

    private var topClientsSection: some View {
        let maxCount = max(1, topClients.map(\.count).max() ?? 1)
        return HomelabPanel(title: localizer.t.piholeClients.sentenceCased()) {
            ForEach(topClients) { client in
                ShareRow(
                    label: client.name.isEmpty ? client.ip : client.name,
                    value: Formatters.formatNumber(client.count),
                    percent: Double(client.count) / Double(maxCount) * 100,
                    detail: client.name.isEmpty ? nil : client.ip,
                    tint: piholeColor
                )
            }
        }
    }

    // MARK: - Toggle Blocking

    private func handleToggle(timer: Int? = nil) {
        HapticManager.medium()
        isToggling = true
        Task {
            do {
                guard let client = await servicesStore.piholeClient(instanceId: selectedInstanceId) else {
                    throw APIError.notConfigured
                }
                if let timer = timer {
                    try await client.setBlocking(enabled: false, timer: timer)
                } else {
                    try await client.setBlocking(enabled: !isBlocking)
                }
                HapticManager.success()
                blocking = try? await client.getBlockingStatus()
                stats = try? await client.getStats()
            } catch {
                HapticManager.error()
                toggleError = error.localizedDescription
                showToggleError = true
            }
            isToggling = false
        }
    }

    // MARK: - Data Fetching

    private func fetchAll() async {
        guard !Task.isCancelled else { return }
        let requestedId = selectedInstanceId
        let fetchId = UUID()
        activeFetch = fetchId
        var isCurrent: Bool {
            !Task.isCancelled && selectedInstanceId == requestedId && activeFetch == fetchId
        }

        state = .loading
        let resolvedClient = await servicesStore.piholeClient(instanceId: requestedId)
        guard isCurrent else { return }
        guard let client = resolvedClient else {
            state = .error(.notConfigured)
            return
        }

        do {
            async let s = client.getStats()
            async let b = client.getBlockingStatus()
            let result = try await (s, b)
            guard isCurrent else { return }
            stats = result.0
            blocking = result.1
            state = .loaded(())
        } catch {
            guard isCurrent else { return }
            state = .error((error as? APIError) ?? .custom(error.localizedDescription))
            return
        }

        async let tb = { (try? await client.getTopBlocked(count: 8)) ?? [] }()
        async let td = { (try? await client.getTopDomains(count: 10)) ?? [] }()
        async let tc = { (try? await client.getTopClients(count: 10)) ?? [] }()
        async let qh = { try? await client.getQueryHistory() }()

        let (blocked, domains, clients, queryHistory) = await (tb, td, tc, qh)
        guard isCurrent else { return }
        topBlocked = blocked
        topDomains = domains
        topClients = clients
        if let queryHistory { history = queryHistory.history }
    }
}

private enum PiholeQueryStatusFilter: CaseIterable, Identifiable {
    case all
    case blocked
    case allowed

    var id: Self { self }
}

private let piholeAllClientFilter = "__all__"

struct PiholeQueryLogView: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.scenePhase) private var scenePhase

    @State private var entries: [PiholeQueryLogEntry] = []
    @State private var searchText = ""
    @State private var statusFilter: PiholeQueryStatusFilter = .all
    @State private var clientFilter = piholeAllClientFilter
    @State private var pollingTask: Task<Void, Never>?
    @State private var state: LoadableState<Void> = .idle
    @State private var isVisible = false

    private var availableClients: [String] {
        let clients = Set(entries.map(\.client).filter { !$0.isEmpty && $0 != "unknown" })
        return [piholeAllClientFilter] + clients.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending })
    }

    private var filteredEntries: [PiholeQueryLogEntry] {
        entries.filter { entry in
            let matchesStatus: Bool = {
                switch statusFilter {
                case .all: return true
                case .blocked: return entry.isBlocked
                case .allowed: return !entry.isBlocked
                }
            }()

            let matchesClient = clientFilter == piholeAllClientFilter || entry.client == clientFilter
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchesSearch = query.isEmpty || entry.domain.lowercased().contains(query) || entry.client.lowercased().contains(query)
            return matchesStatus && matchesClient && matchesSearch
        }
    }

    var body: some View {
        Group {
            switch state {
            case .idle, .loading:
                SkeletonList()
            case .offline:
                ServiceErrorView(error: .networkError(NSError(domain: "Network", code: -1009))) {
                    await loadRecent(showLoading: true)
                }
            case .error(let apiError):
                ServiceErrorView(error: apiError) {
                    await loadRecent(showLoading: true)
                }
            case .loaded:
                VStack(spacing: 12) {
                    ViewThatFits(in: .horizontal) {
                        Picker(localizer.t.piholeQueries, selection: $statusFilter) {
                            ForEach(PiholeQueryStatusFilter.allCases) { filter in
                                switch filter {
                                case .all:
                                    Text(localizer.t.piholeFilterAll).tag(filter)
                                case .blocked:
                                    Text(localizer.t.piholeFilterBlocked).tag(filter)
                                case .allowed:
                                    Text(localizer.t.piholeFilterAllowed).tag(filter)
                                }
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker(localizer.t.piholeQueries, selection: $statusFilter) {
                            ForEach(PiholeQueryStatusFilter.allCases) { filter in
                                switch filter {
                                case .all:
                                    Text(localizer.t.piholeFilterAll).tag(filter)
                                case .blocked:
                                    Text(localizer.t.piholeFilterBlocked).tag(filter)
                                case .allowed:
                                    Text(localizer.t.piholeFilterAllowed).tag(filter)
                                }
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    HStack {
                        Menu {
                            ForEach(availableClients, id: \.self) { client in
                                Button(client == piholeAllClientFilter ? localizer.t.piholeFilterAll : client) { clientFilter = client }
                            }
                        } label: {
                            Label(String(format: localizer.t.piholeFilterClient, clientFilter == piholeAllClientFilter ? localizer.t.piholeFilterAll : clientFilter), systemImage: "desktopcomputer")
                                .font(.subheadline.weight(.medium))
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Text("\(filteredEntries.count)")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }

                    if filteredEntries.isEmpty {
                        StateMessage(icon: "tray", title: localizer.t.piholeNoQueryResults)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        List(filteredEntries) { entry in
                            PanelRow(title: entry.domain, detail: "\(entry.client) · \(Formatters.formatUnixDate(Int(entry.timestamp)))", detailLines: 1) {
                                StatusMark(
                                    tone: entry.isBlocked ? .error : .ok,
                                    label: localizedStatus(entry.status)
                                )
                            }
                            .padding(.vertical, 4)
                        }
                        .listStyle(.insetGrouped)
                        .pageBackground()
                        .padding(.horizontal, -16)
                    }
                }
                .padding(.horizontal)
            }
        }
        .background(AppTheme.background)
        .navigationTitle(localizer.t.piholeQueryLog)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: localizer.t.piholeFilterSearch)
        .onAppear {
            isVisible = true
            startPolling()
        }
        .onDisappear {
            isVisible = false
            stopPolling()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                if isVisible { startPolling() }
            case .background:
                stopPolling()
            default:
                break
            }
        }
    }

    private func startPolling() {
        stopPolling()
        pollingTask = Task {
            await loadRecent(showLoading: true)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled else { break }
                await loadRecent(showLoading: false)
            }
        }
    }

    private func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    private func loadRecent(showLoading: Bool) async {
        if showLoading { state = .loading }

        let until = Date()
        let from: Date = {
            if let latestTs = entries.first?.timestamp, latestTs > 0 {
                // Delta polling: only request a small overlap window near latest known entry.
                return Date(timeIntervalSince1970: TimeInterval(max(0, latestTs - 20)))
            }
            return until.addingTimeInterval(-15 * 60)
        }()

        do {
            guard let client = await servicesStore.piholeClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            let fetched = try await client.getQueries(from: from, until: until)
            var merged: [String: PiholeQueryLogEntry] = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
            for item in fetched {
                merged[item.id] = item
            }
            entries = merged.values.sorted { $0.timestamp > $1.timestamp }
            if entries.count > 500 {
                entries = Array(entries.prefix(500))
            }
            state = .loaded(())
        } catch let apiError as APIError {
            if entries.isEmpty { state = .error(apiError) }
        } catch {
            if entries.isEmpty { state = .error(.custom(error.localizedDescription)) }
        }
    }

    private func localizedStatus(_ raw: String) -> String {
        switch raw.lowercased() {
        case "blocked":
            return localizer.t.piholeFilterBlocked
        case "allowed":
            return localizer.t.piholeFilterAllowed
        case "cached":
            return localizer.t.piholeCached
        default:
            return raw.capitalized
        }
    }
}
