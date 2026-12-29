import SwiftUI
import Charts

private enum TechnitiumPanel: String, CaseIterable, Identifiable {
    case clients
    case domains
    case blocked
    case zones

    var id: String { rawValue }
}

private struct TechnitiumChartPoint: Identifiable {
    let index: Int
    let value: Double
    var id: Int { index }
}

private struct TechnitiumChartSnapshot {
    let labels: [String]
    let allowedLabel: String
    let blockedLabel: String?
    let allowedValues: [Double]
    let blockedValues: [Double]
    let count: Int
    let yValues: [Int]
    let xValues: [Int]
}

struct TechnitiumDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var state: LoadableState<Void> = .idle
    @State private var dashboard: TechnitiumDashboardData?
    @State private var selectedRange: TechnitiumStatsRange = .lastHour
    @State private var selectedPanel: TechnitiumPanel = .clients
    @State private var isRunningAction = false
    @State private var actionMessage: String?

    @State private var showDisableOptions = false
    @State private var showCustomDisablePrompt = false
    @State private var customDisableMinutes = "15"
    @State private var showAddDomainPrompt = false
    @State private var domainToBlock = ""

    private let technitiumColor = ServiceType.technitium.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .technitium,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchDashboard(forceLoading: false) }
        ) {
            rangeSelector
            blockingCard
            summarySection
            chartSection
            panelSelector
            panelContent
        }
        .navigationTitle(ServiceType.technitium.displayName)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    Task { await fetchDashboard(forceLoading: false) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(state.isLoading || isRunningAction)

                Menu {
                    Button {
                        Task { await runForceUpdate() }
                    } label: {
                        Label(localizer.t.technitiumUpdateBlockLists, systemImage: "arrow.triangle.2.circlepath")
                    }

                    Button {
                        showDisableOptions = true
                    } label: {
                        Label(localizer.t.technitiumDisableBlocking, systemImage: "shield.slash")
                    }

                    Button {
                        showAddDomainPrompt = true
                    } label: {
                        Label(localizer.t.technitiumBlockDomain, systemImage: "hand.raised.fill")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .disabled(isRunningAction)
            }
        }
        .task(id: fetchTaskKey) {
            await fetchDashboard(forceLoading: true)
        }
        .confirmationDialog(localizer.t.technitiumDisableBlocking, isPresented: $showDisableOptions, titleVisibility: .visible) {
            Button(localizer.t.technitiumDisableFor5Minutes) {
                Task { await runTemporaryDisable(minutes: 5) }
            }
            Button(localizer.t.technitiumDisableFor30Minutes) {
                Task { await runTemporaryDisable(minutes: 30) }
            }
            Button(localizer.t.piholeDisableCustom) {
                showCustomDisablePrompt = true
            }
            Button(localizer.t.technitiumDisableUntilManual, role: .destructive) {
                Task { await runSetBlocking(enabled: false) }
            }
            Button(localizer.t.cancel, role: .cancel) { }
        }
        .alert(localizer.t.technitiumCustomDisableTimer, isPresented: $showCustomDisablePrompt) {
            TextField(localizer.t.technitiumMinutes, text: $customDisableMinutes)
                .keyboardType(.numberPad)
            Button(localizer.t.cancel, role: .cancel) { }
            Button(localizer.t.confirm) {
                if let minutes = Int(customDisableMinutes.trimmingCharacters(in: .whitespacesAndNewlines)), minutes > 0 {
                    Task { await runTemporaryDisable(minutes: minutes) }
                }
            }
        } message: {
            Text(localizer.t.technitiumCustomDisableDescription)
        }
        .alert(localizer.t.technitiumBlockDomain, isPresented: $showAddDomainPrompt) {
            TextField("example.com", text: $domainToBlock)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button(localizer.t.cancel, role: .cancel) { domainToBlock = "" }
            Button(localizer.t.confirm) {
                let trimmed = domainToBlock.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                domainToBlock = ""
                Task { await runAddBlockedDomain(trimmed) }
            }
        } message: {
            Text(localizer.t.technitiumBlockDomainDescription)
        }
        .alert(
            ServiceType.technitium.displayName,
            isPresented: Binding(
                get: { actionMessage != nil },
                set: { isPresented in if !isPresented { actionMessage = nil } }
            )
        ) {
            Button(localizer.t.done) { actionMessage = nil }
        } message: {
            Text(actionMessage ?? "")
        }
    }

    private var fetchTaskKey: String {
        "\(selectedInstanceId.uuidString)-\(selectedRange.rawValue)"
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .technitium)
        dashboard = nil
        selectedPanel = .clients
    }

    private var rangeSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing) {
                ForEach(TechnitiumStatsRange.allCases, id: \.rawValue) { range in
                    FilterChip(title: rangeTitle(range), selected: selectedRange == range, tint: technitiumColor) {
                        guard selectedRange != range else { return }
                        HapticManager.light()
                        selectedRange = range
                    }
                }
            }
        }
        .accessibilityLabel(localizer.t.technitiumRange)
    }

    private var blockingCard: some View {
        let enabled = dashboard?.settings.enableBlocking ?? true
        let until = dashboard?.settings.temporaryDisableBlockingTill ?? ""
        return BlockingCard(
            title: localizer.t.technitiumDnsBlocking,
            isEnabled: enabled,
            stateLabel: enabled ? localizer.t.technitiumEnabled : localizer.t.technitiumDisabled,
            detail: until.isEmpty ? nil : String(format: localizer.t.technitiumDisabledUntil, until),
            isBusy: isRunningAction
        ) {
            if enabled {
                showDisableOptions = true
            } else {
                Task { await runSetBlocking(enabled: true) }
            }
        }
    }

    private var summarySection: some View {
        let summary = dashboard?.summary ?? .init(
            totalQueries: 0,
            totalBlocked: 0,
            totalClients: 0,
            blockedZones: 0,
            cacheEntries: 0,
            zones: 0,
            blockListZones: 0,
            totalNoError: 0,
            totalNxDomain: 0,
            totalServerFailure: 0
        )

        return VStack(alignment: .leading, spacing: 10) {
            Text(localizer.t.summaryTitle.sentenceCased())
                .sectionLabel()

            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                summaryCard(
                    icon: "magnifyingglass",
                    tint: technitiumColor,
                    title: localizer.t.summaryQueryTotal,
                    value: Formatters.formatNumber(summary.totalQueries)
                )

                summaryCard(
                    icon: "hand.raised.fill",
                    tint: AppTheme.danger,
                    title: localizer.t.technitiumBlockedQueries,
                    value: Formatters.formatNumber(summary.totalBlocked)
                )

                summaryCard(
                    icon: "person.3.fill",
                    tint: AppTheme.running,
                    title: localizer.t.piholeClients,
                    value: Formatters.formatNumber(summary.totalClients)
                )

                summaryCard(
                    icon: "globe.badge.chevron.backward",
                    tint: AppTheme.warning,
                    title: localizer.t.technitiumBlockedZones,
                    value: Formatters.formatNumber(summary.blockedZones)
                )
            }
        }
    }

    private func summaryCard(
        icon: String,
        tint: Color,
        title: String,
        value: String
    ) -> some View {
        MetricTile(label: title, value: value, icon: icon, tint: tint)
    }

    @ViewBuilder
    private var chartSection: some View {
        if let dashboard, let chart = makeChartSnapshot(from: dashboard) {
            VStack(alignment: .leading, spacing: 10) {
                Text(localizer.t.piholeQueryActivity.sentenceCased())
                    .sectionLabel()

                VStack(spacing: 12) {
                    if chart.count > 1 {
                        Chart {
                            ForEach(0..<chart.count, id: \.self) { idx in
                                let allowed = chart.allowedValues[idx]
                                let blocked = chart.blockedValues[idx]

                                // Allowed bar (bottom)
                                BarMark(
                                    x: .value("Time", idx),
                                    y: .value("Queries", allowed),
                                    width: .fixed(8)
                                )
                                .foregroundStyle(AppTheme.running)

                                // Blocked bar stacked on top
                                if blocked > 0 {
                                    BarMark(
                                        x: .value("Time", idx),
                                        yStart: .value("Allowed", allowed),
                                        yEnd: .value("Total", allowed + blocked),
                                        width: .fixed(8)
                                    )
                                    .foregroundStyle(AppTheme.danger)
                                }
                            }
                        }
                        .chartXAxis {
                            AxisMarks(values: chart.xValues) { value in
                                AxisValueLabel {
                                    if let idx = value.as(Int.self),
                                       idx >= 0,
                                       idx < chart.labels.count {
                                        Text(chart.labels[idx])
                                            .font(.caption2)
                                            .foregroundStyle(AppTheme.textMuted)
                                    }
                                }
                                AxisGridLine().foregroundStyle(AppTheme.surfaceHigh)
                            }
                        }
                        .chartYAxis {
                            AxisMarks(position: .leading, values: chart.yValues) { value in
                                AxisGridLine().foregroundStyle(AppTheme.surfaceHigh)
                                AxisValueLabel {
                                    if let number = value.as(Int.self) {
                                        Text(Formatters.formatNumber(number))
                                            .font(.caption2)
                                            .foregroundStyle(AppTheme.textMuted)
                                    }
                                }
                            }
                        }
                        .frame(height: 140)
                    } else {
                        Text(localizer.t.noData)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 22)
                    }

                    ChartLegend(items: [(chart.allowedLabel, AppTheme.running)] + (chart.blockedLabel.map { [($0, AppTheme.danger)] } ?? []))
                }
                .padding(AppTheme.padding)
                .panelSurface()
            }
        }
    }

    private func makeChartSnapshot(from dashboard: TechnitiumDashboardData) -> TechnitiumChartSnapshot? {
        guard let allowedSeries = dashboard.chartSeries.first else { return nil }
        let blockedSeries = dashboard.chartSeries.dropFirst().first
        let count = min(
            allowedSeries.values.count,
            blockedSeries?.values.count ?? allowedSeries.values.count
        )
        guard count > 0 else { return nil }

        let allowedValues = Array(allowedSeries.values.prefix(count))
        let blockedValues: [Double]
        if let blockedSeries {
            blockedValues = Array(blockedSeries.values.prefix(count))
        } else {
            blockedValues = Array(repeating: 0, count: count)
        }
        let stackedValues = zip(allowedValues, blockedValues).map { Int($0 + $1) }
        let fallbackMax = Int(allowedValues.max() ?? 0)
        let maxValue = max(1, stackedValues.max() ?? fallbackMax)

        return TechnitiumChartSnapshot(
            labels: dashboard.chartLabels,
            allowedLabel: allowedSeries.label,
            blockedLabel: blockedSeries?.label,
            allowedValues: allowedValues,
            blockedValues: blockedValues,
            count: count,
            yValues: Array(Set([0, maxValue / 2, maxValue])).sorted(),
            xValues: Array(Set([0, count / 2, max(0, count - 1)])).sorted()
        )
    }

    private var panelSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing) {
                ForEach(TechnitiumPanel.allCases) { panel in
                    FilterChip(title: panelTitle(panel), selected: selectedPanel == panel, tint: technitiumColor) {
                        HapticManager.light()
                        selectedPanel = panel
                    }
                }
            }
        }
        .accessibilityLabel(localizer.t.detailInfo)
    }

    @ViewBuilder
    private var panelContent: some View {
        if let dashboard {
            switch selectedPanel {
            case .clients:
                if dashboard.topClients.isEmpty {
                    placeholderCard(localizer.t.technitiumNoClients)
                } else {
                    let maxHits = max(1, dashboard.topClients.map(\.hits).max() ?? 1)
                    HomelabPanel {
                        ForEach(dashboard.topClients.prefix(20)) { client in
                            clientRow(client, maxHits: maxHits)
                        }
                    }
                }
            case .domains:
                if dashboard.topDomains.isEmpty {
                    placeholderCard(localizer.t.technitiumNoDomains)
                } else {
                    let maxHits = max(1, dashboard.topDomains.map(\.hits).max() ?? 1)
                    HomelabPanel {
                        ForEach(dashboard.topDomains.prefix(20)) { domain in
                            domainRow(domain, maxHits: maxHits, accent: technitiumColor)
                        }
                    }
                }
            case .blocked:
                if dashboard.topBlockedDomains.isEmpty && dashboard.blockedDomains.isEmpty {
                    placeholderCard(localizer.t.technitiumNoBlockedDomains)
                } else {
                    if !dashboard.topBlockedDomains.isEmpty {
                        let maxHits = max(1, dashboard.topBlockedDomains.map(\.hits).max() ?? 1)
                        HomelabPanel {
                            ForEach(dashboard.topBlockedDomains.prefix(12)) { domain in
                                domainRow(domain, maxHits: maxHits, accent: AppTheme.danger)
                            }
                        }
                    }
                    if !dashboard.blockedDomains.isEmpty {
                        HomelabPanel {
                            PanelRows(Array(dashboard.blockedDomains.prefix(60))) { domain in
                                PanelRow(title: domain) {
                                    Button(role: .destructive) {
                                        Task { await runRemoveBlockedDomain(domain) }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.subheadline)
                                            .foregroundStyle(AppTheme.danger)
                                            .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isRunningAction)
                                    .accessibilityLabel("\(localizer.t.delete) \(domain)")
                                }
                            }
                        }
                    }
                }
            case .zones:
                zoneOverviewCard(dashboard)
                if dashboard.logFiles.isEmpty {
                    placeholderCard(localizer.t.detailNoLogs)
                } else {
                    HomelabPanel {
                        PanelRows(Array(dashboard.logFiles.prefix(30))) { log in
                            PanelRow(title: log.fileName, detail: log.size) {
                                IconTile(icon: "doc.text", tint: technitiumColor)
                            } trailing: {
                                EmptyView()
                            }
                        }
                    }
                }
            }
        }
    }

    private func zoneOverviewCard(_ dashboard: TechnitiumDashboardData) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            KeyValueRow(label: localizer.t.technitiumZones, value: Formatters.formatNumber(dashboard.zoneCount))
            KeyValueRow(label: localizer.t.technitiumCacheEntries, value: Formatters.formatNumber(dashboard.cacheRecordCount))
            KeyValueRow(label: localizer.t.technitiumBlocklistZones, value: Formatters.formatNumber(dashboard.summary.blockListZones))
            KeyValueRow(label: localizer.t.technitiumVersion, value: dashboard.settings.version ?? "—")
            Text(String(format: localizer.t.technitiumBlocklistSources, dashboard.settings.blockListUrls.count))
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
                .padding(.top, AppTheme.tileSpacing)
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    private func clientRow(_ client: TechnitiumTopClient, maxHits: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ShareRow(
                label: client.name,
                value: Formatters.formatNumber(client.hits),
                percent: Double(client.hits) / Double(maxHits) * 100,
                detail: client.domain,
                tint: technitiumColor
            )
            if client.rateLimited {
                ToneBadge(tone: .warning, label: localizer.t.technitiumRateLimited)
            }
        }
    }

    private func domainRow(_ domain: TechnitiumTopDomain, maxHits: Int, accent: Color) -> some View {
        ShareRow(
            label: domain.name,
            value: Formatters.formatNumber(domain.hits),
            percent: Double(domain.hits) / Double(maxHits) * 100,
            tint: accent
        )
    }

    private func placeholderCard(_ text: String) -> some View {
        PanelNote(text)
            .padding(AppTheme.padding)
            .panelSurface()
    }

    private func rangeTitle(_ range: TechnitiumStatsRange) -> String {
        switch range {
        case .lastHour: return "1H"
        case .lastDay: return "24H"
        case .lastWeek: return "7D"
        case .lastMonth: return "30D"
        }
    }

    private func panelTitle(_ panel: TechnitiumPanel) -> String {
        switch panel {
        case .clients: return localizer.t.piholeClients
        case .domains: return localizer.t.piholeDomains
        case .blocked: return localizer.t.piholeBlocked
        case .zones: return localizer.t.technitiumZones
        }
    }

    private func buildSeriesPoints(from values: [Double]) -> [TechnitiumChartPoint] {
        values.enumerated().map { index, value in
            TechnitiumChartPoint(index: index, value: value)
        }
    }

    private func fetchDashboard(forceLoading: Bool) async {
        if forceLoading || dashboard == nil {
            state = .loading
        }

        do {
            guard let client = await servicesStore.technitiumClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }
            let data = try await client.getDashboard(range: selectedRange)
            dashboard = data
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }

    private func runSetBlocking(enabled: Bool) async {
        guard let client = await servicesStore.technitiumClient(instanceId: selectedInstanceId) else {
            actionMessage = APIError.notConfigured.localizedDescription
            return
        }

        isRunningAction = true
        defer { isRunningAction = false }

        do {
            let result = try await client.setBlockingEnabled(enabled)
            actionMessage = result.message
            await fetchDashboard(forceLoading: false)
            HapticManager.success()
        } catch {
            actionMessage = error.localizedDescription
            HapticManager.error()
        }
    }

    private func runTemporaryDisable(minutes: Int) async {
        guard let client = await servicesStore.technitiumClient(instanceId: selectedInstanceId) else {
            actionMessage = APIError.notConfigured.localizedDescription
            return
        }

        isRunningAction = true
        defer { isRunningAction = false }

        do {
            let result = try await client.temporaryDisableBlocking(minutes: minutes)
            actionMessage = result.message
            await fetchDashboard(forceLoading: false)
            HapticManager.success()
        } catch {
            actionMessage = error.localizedDescription
            HapticManager.error()
        }
    }

    private func runForceUpdate() async {
        guard let client = await servicesStore.technitiumClient(instanceId: selectedInstanceId) else {
            actionMessage = APIError.notConfigured.localizedDescription
            return
        }

        isRunningAction = true
        defer { isRunningAction = false }

        do {
            let result = try await client.forceUpdateBlockLists()
            actionMessage = result.message
            await fetchDashboard(forceLoading: false)
            HapticManager.success()
        } catch {
            actionMessage = error.localizedDescription
            HapticManager.error()
        }
    }

    private func runAddBlockedDomain(_ domain: String) async {
        guard let client = await servicesStore.technitiumClient(instanceId: selectedInstanceId) else {
            actionMessage = APIError.notConfigured.localizedDescription
            return
        }

        isRunningAction = true
        defer { isRunningAction = false }

        do {
            let result = try await client.addBlockedDomain(domain)
            actionMessage = result.message
            selectedPanel = .blocked
            await fetchDashboard(forceLoading: false)
            HapticManager.success()
        } catch {
            actionMessage = error.localizedDescription
            HapticManager.error()
        }
    }

    private func runRemoveBlockedDomain(_ domain: String) async {
        guard let client = await servicesStore.technitiumClient(instanceId: selectedInstanceId) else {
            actionMessage = APIError.notConfigured.localizedDescription
            return
        }

        isRunningAction = true
        defer { isRunningAction = false }

        do {
            let result = try await client.removeBlockedDomain(domain)
            actionMessage = result.message
            await fetchDashboard(forceLoading: false)
            HapticManager.success()
        } catch {
            actionMessage = error.localizedDescription
            HapticManager.error()
        }
    }
}
