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
            onRefresh: fetchAll
        ) {
            instancePicker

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

    private var instancePicker: some View {
        let instances = servicesStore.instances(for: .pihole)
        return Group {
            if instances.count > 1 {
                VStack(alignment: .leading, spacing: 12) {
                    Text(localizer.t.dashboardInstances.sentenceCased())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)

                    ForEach(instances) { instance in
                        Button {
                            HapticManager.light()
                            guard selectedInstanceId != instance.id else { return }
                            activeFetch = nil
                            selectedInstanceId = instance.id
                            servicesStore.setPreferredInstance(id: instance.id, for: .pihole)
                            stats = nil
                            blocking = nil
                            topBlocked = []
                            topDomains = []
                            topClients = []
                            history = []
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(instance.id == selectedInstanceId ? piholeColor : AppTheme.textMuted.opacity(0.4))
                                    .frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(instance.displayLabel)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(instance.url)
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(14)
                            .glassCard(tint: instance.id == selectedInstanceId ? piholeColor.opacity(0.1) : nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Blocking Card

    private var blockingCard: some View {
        Button {
            if isBlocking {
                showDisableOptions = true
            } else {
                handleToggle(timer: nil)
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: isBlocking ? "shield.fill" : "shield.slash.fill")
                    .font(.title2)
                    .foregroundStyle(isBlocking ? AppTheme.running : AppTheme.stopped)
                    .frame(width: 56, height: 56)
                    .background(
                        (isBlocking ? AppTheme.running : AppTheme.stopped).opacity(0.1),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(localizer.t.piholeBlocking)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(isBlocking ? localizer.t.piholeEnabled : localizer.t.piholeDisabled)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isBlocking ? AppTheme.running : AppTheme.stopped)
                    Text(isBlocking ? localizer.t.piholeBlockingDesc : localizer.t.piholeDisableDesc)
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(2)
                }

                Spacer()

                Text(isBlocking ? localizer.t.statusOn : localizer.t.statusOff)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        isBlocking ? AppTheme.running : AppTheme.stopped,
                        in: Capsule()
                    )
            }
            .padding(18)
            .glassCard(tint: (isBlocking ? AppTheme.running : AppTheme.stopped).opacity(0.05))
        }
        .buttonStyle(.plain)
        .disabled(isToggling)
    }

    // MARK: - Stats Overview

    private func statsOverview(_ stats: PiholeStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localizer.t.piholeOverview.sentenceCased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                statCard(icon: "magnifyingglass", iconBg: piholeColor, value: Formatters.formatNumber(stats.queries.total), label: localizer.t.piholeTotalQueries)
                statCard(icon: "hand.raised.fill", iconBg: AppTheme.stopped, value: Formatters.formatNumber(stats.queries.blocked), label: localizer.t.piholeBlockedQueries)
                statCard(icon: "chart.bar.fill", iconBg: AppTheme.warning, value: String(format: "%.1f%%", stats.queries.percent_blocked), label: localizer.t.piholePercentBlocked)
                statCard(icon: "globe", iconBg: AppTheme.info, value: Formatters.formatNumber(stats.queries.unique_domains), label: localizer.t.piholeUniqueDomains)
            }
        }
    }

    private func statCard(icon: String, iconBg: Color, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(iconBg)
                .frame(width: 36, height: 36)
                .background(iconBg.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            Text(value)
                .font(.title3.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(AppTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard()
    }

    // MARK: - Query Activity

    private func queryActivitySection(_ stats: PiholeStats) -> some View {
        let total = stats.queries.total
        let blocked = stats.queries.blocked
        let cached = stats.queries.cached
        let forwarded = stats.queries.forwarded
        let maxQuery = max(total, 1)

        return VStack(alignment: .leading, spacing: 10) {
            Text(localizer.t.piholeQueryActivity.sentenceCased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)

            VStack(spacing: 10) {
                activityBar(label: localizer.t.piholeBlockedQueries, value: blocked, max: maxQuery, color: AppTheme.stopped)
                activityBar(label: localizer.t.piholeCached, value: cached, max: maxQuery, color: AppTheme.running)
                activityBar(label: localizer.t.piholeForwarded, value: forwarded, max: maxQuery, color: AppTheme.info)
            }
            .padding(16)
            .glassCard()
        }
    }

    private func activityBar(label: String, value: Int, max: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            HStack {
                HStack(spacing: 8) {
                    Circle().fill(color).frame(width: 8, height: 8)
                    Text(label)
                        .font(.caption.weight(.medium))
                }
                Spacer()
                Text(Formatters.formatNumber(value))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(.tertiarySystemFill))
                        .frame(height: 6)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color)
                        .frame(width: geo.size.width * CGFloat(value) / CGFloat(max), height: 6)
                }
            }
            .frame(height: 6)
        }
    }

    // MARK: - Query History Chart (Swift Charts)

    private var queryHistoryChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.piholeQueriesOverTime.sentenceCased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)

            VStack(spacing: 12) {
                let recent = Array(history.suffix(24))
                Chart {
                    ForEach(Array(recent.enumerated()), id: \.offset) { idx, entry in
                        let allowed = entry.total - entry.blocked
                        BarMark(
                            x: .value("Time", idx),
                            y: .value("Allowed", allowed)
                        )
                        .foregroundStyle(AppTheme.running.opacity(0.7))

                        BarMark(
                            x: .value("Time", idx),
                            y: .value("Blocked", entry.blocked)
                        )
                        .foregroundStyle(piholeColor.opacity(0.8))
                    }
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 100)

                // Legend
                HStack(spacing: 16) {
                    Spacer()
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(AppTheme.running.opacity(0.7)).frame(width: 8, height: 8)
                        Text(localizer.t.piholeFilterAllowed)
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(piholeColor.opacity(0.8)).frame(width: 8, height: 8)
                        Text(localizer.t.piholeFilterBlocked)
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    Spacer()
                }
            }
            .padding(16)
            .glassCard()
        }
    }

    // MARK: - Tools Card

    private func toolsCard(_ stats: PiholeStats) -> some View {
        VStack(spacing: 0) {
            gravityRow(stats)

            Divider().padding(.leading, 68)

            NavigationLink(destination: PiholeDomainListView(instanceId: selectedInstanceId)) {
                HStack(spacing: 14) {
                    Image(systemName: "list.bullet.rectangle.portrait.fill")
                        .font(.body)
                        .foregroundStyle(piholeColor)
                        .frame(width: 44, height: 44)
                        .background(piholeColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Text(localizer.t.piholeDomainManagement)
                        .font(.headline)

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(.tertiaryLabel))
                        .accessibilityHidden(true)
                }
                .padding(16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Divider().padding(.leading, 68)

            NavigationLink(destination: PiholeQueryLogView(instanceId: selectedInstanceId)) {
                HStack(spacing: 14) {
                    Image(systemName: "text.append")
                        .font(.body)
                        .foregroundStyle(AppTheme.info)
                        .frame(width: 44, height: 44)
                        .background(AppTheme.info.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Text(localizer.t.piholeQueryLog)
                        .font(.headline)

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(.tertiaryLabel))
                        .accessibilityHidden(true)
                }
                .padding(16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .glassCard()
    }

    private func gravityRow(_ stats: PiholeStats) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "cylinder.fill")
                .font(.body)
                .foregroundStyle(piholeColor)
                .frame(width: 44, height: 44)
                .background(piholeColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(localizer.t.piholeGravity)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)
                Text(Formatters.formatNumber(stats.gravity.domains_being_blocked))
                    .font(.title3.bold())
            }

            Spacer()

            if stats.gravity.last_update > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                        .accessibilityHidden(true)
                    Text(Formatters.formatUnixDate(stats.gravity.last_update))
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
        }
        .padding(16)
    }

    // MARK: - Top Lists

    private func topListSection(title: String, items: [PiholeTopItem], rankColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.sentenceCased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    HStack(spacing: 12) {
                        Text("\(idx + 1)")
                            .font(.caption2.bold())
                            .foregroundStyle(rankColor)
                            .frame(width: 28, height: 28)
                            .background(rankColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Text(item.domain)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Text(Formatters.formatNumber(item.count))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    if idx < items.count - 1 { Divider().padding(.leading, 56) }
                }
            }
            .glassCard()
        }
    }

    private var topDomainsSection: some View {
        let maxCount = max(1, topDomains.map(\.count).max() ?? 1)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(localizer.t.piholeTopDomains.sentenceCased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                Spacer()
                Text(Formatters.formatNumber(topDomains.reduce(0) { $0 + $1.count }))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            VStack(spacing: 0) {
                ForEach(Array(topDomains.enumerated()), id: \.element.id) { idx, item in
                    HStack(spacing: 12) {
                        Text("\(idx + 1)")
                            .font(.caption2.bold())
                            .foregroundStyle(AppTheme.running)
                            .frame(width: 28, height: 28)
                            .background(AppTheme.running.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                        ZStack(alignment: .leading) {
                            GeometryReader { geo in
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(AppTheme.running.opacity(0.1))
                                    .frame(width: geo.size.width * CGFloat(item.count) / CGFloat(maxCount))
                            }
                            Text(item.domain)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                        }

                        Text(Formatters.formatNumber(item.count))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    if idx < topDomains.count - 1 { Divider().padding(.leading, 56) }
                }
            }
            .glassCard()
        }
    }

    private var topClientsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.piholeClients.sentenceCased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)

            VStack(spacing: 0) {
                ForEach(Array(topClients.enumerated()), id: \.element.id) { idx, client in
                    HStack(spacing: 12) {
                        Image(systemName: "person.fill")
                            .font(.caption)
                            .foregroundStyle(AppTheme.info)
                            .frame(width: 28, height: 28)
                            .background(AppTheme.info.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(client.name.isEmpty ? client.ip : client.name)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            if !client.name.isEmpty {
                                Text(client.ip)
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                        }
                        Spacer()
                        Text(Formatters.formatNumber(client.count))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    if idx < topClients.count - 1 { Divider().padding(.leading, 56) }
                }
            }
            .glassCard()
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
        return [piholeAllClientFilter] + clients.sorted()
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
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                            .foregroundStyle(AppTheme.textSecondary)
                    }

                    if filteredEntries.isEmpty {
                        ContentUnavailableView(
                            localizer.t.piholeNoQueryResults,
                            systemImage: "tray"
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        List(filteredEntries) { entry in
                            HStack(alignment: .top, spacing: 12) {
                                Circle()
                                    .fill(entry.isBlocked ? AppTheme.stopped : AppTheme.running)
                                    .frame(width: 8, height: 8)
                                    .padding(.top, 6)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.domain)
                                        .font(.body.weight(.medium))
                                        .lineLimit(1)
                                    Text(entry.client)
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.textSecondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(localizedStatus(entry.status))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(entry.isBlocked ? AppTheme.stopped : AppTheme.running)
                                    Text(Formatters.formatUnixDate(Int(entry.timestamp)))
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .listStyle(.insetGrouped)
                    }
                }
                .padding(.horizontal)
            }
        }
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
