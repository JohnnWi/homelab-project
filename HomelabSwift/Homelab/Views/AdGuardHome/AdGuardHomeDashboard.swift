import SwiftUI
import Charts

struct AdGuardHomeDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var status: AdGuardStatus?
    @State private var stats: AdGuardStats?
    @State private var state: LoadableState<Void> = .idle

    @State private var isToggling = false
    @State private var toggleError: String?
    @State private var showToggleError = false
    @State private var showDisableOptions = false
    @State private var showCustomDisablePrompt = false
    @State private var customDisableMinutes = ""
    @State private var lastLoadedInstanceId: UUID?
    @State private var lastLoadedAt: Date?

    private let adguardColor = ServiceType.adguardHome.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    private var isProtectionEnabled: Bool { status?.protection_enabled ?? false }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .adguardHome,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchAll(force: true) }
        ) {
            protectionCard

            if let stats {
                statsOverview(stats)
                queryActivitySection(stats)
                toolsSection
                safetyBreakdownSection(stats)

                if let status {
                    serverInfoSection(status)
                }

                if !stats.topQueried.isEmpty {
                    topListSection(title: localizer.t.adguardTopQueried, items: stats.topQueried, accent: AppTheme.info)
                }
                if !stats.topBlocked.isEmpty {
                    topListSection(title: localizer.t.adguardTopBlocked, items: stats.topBlocked, accent: AppTheme.danger)
                }
                if !stats.topClients.isEmpty {
                    topListSection(title: localizer.t.adguardTopClients, items: stats.topClients, accent: adguardColor)
                }
            }
        }
        .navigationTitle(localizer.t.serviceAdguard)
        .task(id: selectedInstanceId) { await fetchAll() }
        .alert(localizer.t.error, isPresented: $showToggleError) {
            Button(localizer.t.confirm, role: .cancel) { }
        } message: {
            Text(toggleError ?? localizer.t.errorUnknown)
        }
        .confirmationDialog(localizer.t.adguardDisableDesc, isPresented: $showDisableOptions, titleVisibility: .visible) {
            Button(localizer.t.adguardDisablePermanently, role: .destructive) { handleToggle(timer: nil) }
            Button(localizer.t.adguardDisable1h) { handleToggle(timer: 3600) }
            Button(localizer.t.adguardDisable5m) { handleToggle(timer: 300) }
            Button(localizer.t.adguardDisable1m) { handleToggle(timer: 60) }
            Button(localizer.t.adguardDisableCustom) {
                customDisableMinutes = ""
                showCustomDisablePrompt = true
            }
            Button(localizer.t.cancel, role: .cancel) { }
        }
        .alert(localizer.t.adguardCustomDisableTitle, isPresented: $showCustomDisablePrompt) {
            TextField(localizer.t.adguardCustomDisableMinutes, text: $customDisableMinutes)
                .keyboardType(.numberPad)
            Button(localizer.t.cancel, role: .cancel) { }
            Button(localizer.t.confirm) {
                if let minutes = Int(customDisableMinutes.trimmingCharacters(in: .whitespaces)), minutes > 0 {
                    handleToggle(timer: minutes * 60)
                }
            }
        } message: {
            Text(localizer.t.adguardCustomDisableDesc)
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .adguardHome)
        status = nil
        stats = nil
    }

    private var protectionCard: some View {
        BlockingCard(
            title: localizer.t.adguardProtection,
            isEnabled: isProtectionEnabled,
            stateLabel: isProtectionEnabled ? localizer.t.adguardEnabled : localizer.t.adguardDisabled,
            detail: isProtectionEnabled ? localizer.t.adguardProtectionDesc : localizer.t.adguardDisableDesc,
            isBusy: isToggling
        ) {
            if isProtectionEnabled {
                showDisableOptions = true
            } else {
                handleToggle(timer: nil)
            }
        }
    }

    private func statsOverview(_ stats: AdGuardStats) -> some View {
        let total = max(1, stats.totalQueries)
        let percentBlocked = Double(stats.blockedFiltering) / Double(total) * 100
        let avgText = String(format: "%.2f ms", stats.avgProcessingTime * 1000)
        return VStack(alignment: .leading, spacing: 10) {
            Text(localizer.t.adguardOverview.sentenceCased())
                .sectionLabel()

            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                NavigationLink(destination: AdGuardHomeQueryLogView(instanceId: selectedInstanceId, initialStatusFilter: .all)) {
                    statCard(icon: "magnifyingglass", iconBg: adguardColor, value: Formatters.formatNumber(stats.totalQueries), label: localizer.t.adguardTotalQueries)
                }
                .buttonStyle(.plain)

                NavigationLink(destination: AdGuardHomeQueryLogView(instanceId: selectedInstanceId, initialStatusFilter: .blocked)) {
                    statCard(icon: "hand.raised.fill", iconBg: AppTheme.danger, value: Formatters.formatNumber(stats.blockedFiltering), label: localizer.t.adguardBlockedQueries)
                }
                .buttonStyle(.plain)

                statCard(icon: "chart.bar.fill", iconBg: AppTheme.warning, value: Formatters.formatPercent(percentBlocked), label: localizer.t.adguardPercentBlocked)
                statCard(icon: "speedometer", iconBg: AppTheme.info, value: avgText, label: localizer.t.adguardAvgProcessing)
            }
        }
    }

    private func statCard(icon: String, iconBg: Color, value: String, label: String) -> some View {
        MetricTile(label: label, value: value, icon: icon, tint: iconBg)
    }

    @ViewBuilder
    private func queryActivitySection(_ stats: AdGuardStats) -> some View {
        let count = min(stats.dnsQueries.count, stats.blockedSeries.count)
        if count > 0 {
            let maxValue = max(stats.dnsQueries.prefix(count).max() ?? 0, stats.blockedSeries.prefix(count).max() ?? 0)
            let midValue = maxValue / 2
            let yValues = Array(Set([0, midValue, maxValue])).sorted()
            let xValues = Array(Set([0, count / 2, max(0, count - 1)])).sorted()
            let unit = count >= 60 ? "m" : "h"
            VStack(alignment: .leading, spacing: 12) {
                Text(localizer.t.adguardQueryActivity.sentenceCased())
                    .sectionLabel()

                VStack(spacing: 12) {
                    Chart {
                        ForEach(0..<count, id: \.self) { idx in
                            let total = stats.dnsQueries[idx]
                            let blocked = stats.blockedSeries[idx]
                            let allowed = max(0, total - blocked)
                                                       BarMark(
                                x: .value("Time", idx),
                                y: .value("Allowed", allowed),
                                width: .fixed(6)
                            )
                            .foregroundStyle(AppTheme.running)

                            BarMark(
                                x: .value("Time", idx),
                                y: .value("Blocked", blocked),
                                width: .fixed(6)
                            )
                            .foregroundStyle(AppTheme.danger)
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: xValues) { value in
                            AxisValueLabel {
                                if let idx = value.as(Int.self) {
                                    let offset = max(0, count - 1 - idx)
                                    let label = "\(offset)\(unit)"
                                    Text(label)
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                            AxisGridLine().foregroundStyle(AppTheme.surfaceHigh)
                        }
                    }
                    .chartYAxis {
                        AxisMarks(values: yValues) { value in
                            AxisGridLine().foregroundStyle(AppTheme.surfaceHigh)
                            AxisValueLabel {
                                if let y = value.as(Int.self) {
                                    Text(Formatters.formatNumber(y))
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                        }
                    }
                    .frame(height: 140)

                    ChartLegend(items: [
                        (localizer.t.adguardFilterAllowed, AppTheme.running),
                        (localizer.t.adguardFilterBlocked, AppTheme.danger)
                    ])
                }
                .padding(AppTheme.padding)
                .panelSurface()
            }
        }
    }

    @ViewBuilder
    private func safetyBreakdownSection(_ stats: AdGuardStats) -> some View {
        let total = stats.replacedSafebrowsing + stats.replacedSafesearch + stats.replacedParental
        if total > 0 {
            VStack(alignment: .leading, spacing: 10) {
                Text(localizer.t.adguardSafety.sentenceCased())
                    .sectionLabel()

                LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                    statCard(icon: "shield.checkerboard", iconBg: AppTheme.info, value: Formatters.formatNumber(stats.replacedSafebrowsing), label: localizer.t.adguardSafeBrowsing)
                    statCard(icon: "magnifyingglass.circle.fill", iconBg: AppTheme.warning, value: Formatters.formatNumber(stats.replacedSafesearch), label: localizer.t.adguardSafeSearch)
                    statCard(icon: "figure.and.child.holdinghands", iconBg: AppTheme.accent, value: Formatters.formatNumber(stats.replacedParental), label: localizer.t.adguardParental)
                }
            }
        }
    }

    private func serverInfoSection(_ status: AdGuardStatus) -> some View {
        HomelabPanel(title: localizer.t.adguardServerInfo.sentenceCased(), icon: "server.rack", accent: adguardColor, spacing: 0) {
            KeyValueRow(label: localizer.t.adguardVersion, value: status.version ?? "—")
            KeyValueRow(label: localizer.t.adguardDnsAddress, value: status.dns_addresses?.joined(separator: ", ") ?? "—")
            KeyValueRow(label: localizer.t.adguardDnsPort, value: status.dns_port.map(String.init) ?? "—")
            KeyValueRow(label: localizer.t.adguardHttpPort, value: status.http_port.map(String.init) ?? "—")
        }
    }

    private func topListSection(title: String, items: [AdGuardTopItem], accent: Color) -> some View {
        let maxCount = items.map(\.count).max() ?? 1
        return HomelabPanel(title: title.sentenceCased()) {
            ForEach(items.prefix(8)) { item in
                ShareRow(
                    label: item.name,
                    value: Formatters.formatNumber(item.count),
                    percent: Double(item.count) / Double(max(maxCount, 1)) * 100,
                    tint: accent
                )
            }
        }
    }

    private var toolsSection: some View {
        HomelabPanel(title: localizer.t.adguardQuickActions.sentenceCased(), spacing: 0) {
            NavigationLink(destination: AdGuardHomeRewritesView(instanceId: selectedInstanceId)) {
                NavigationRow(icon: "arrow.triangle.turn.up.right.diamond", title: localizer.t.adguardRewrites, tint: adguardColor)
            }
            .buttonStyle(.plain)
            Hairline()
            NavigationLink(destination: AdGuardHomeQueryLogView(instanceId: selectedInstanceId)) {
                NavigationRow(icon: "text.append", title: localizer.t.adguardQueryLog, tint: adguardColor)
            }
            .buttonStyle(.plain)
            Hairline()
            NavigationLink(destination: AdGuardHomeUserRulesView(instanceId: selectedInstanceId)) {
                NavigationRow(icon: "list.bullet.rectangle.portrait", title: localizer.t.adguardUserRules, tint: adguardColor)
            }
            .buttonStyle(.plain)
            Hairline()
            NavigationLink(destination: AdGuardHomeFiltersView(instanceId: selectedInstanceId)) {
                NavigationRow(icon: "line.3.horizontal.decrease.circle", title: localizer.t.adguardFilters, tint: adguardColor)
            }
            .buttonStyle(.plain)
            Hairline()
            NavigationLink(destination: AdGuardHomeBlockedServicesView(instanceId: selectedInstanceId)) {
                NavigationRow(icon: "nosign", title: localizer.t.adguardBlockedServices, tint: adguardColor)
            }
            .buttonStyle(.plain)
        }
    }

    private func fetchAll(force: Bool = false) async {
        if !force,
           lastLoadedInstanceId == selectedInstanceId,
           let lastLoadedAt,
           Date().timeIntervalSince(lastLoadedAt) < 30,
           case .loaded = state {
            return
        }
        if force || state.isLoading {
            state = .loading
        }
        do {
            guard let client = await servicesStore.adguardClient(instanceId: selectedInstanceId) else {
                throw APIError.notConfigured
            }
            async let statusTask = client.getStatus()
            async let statsTask = client.getStats()
            let (fetchedStatus, fetchedStats) = try await (statusTask, statsTask)
            status = fetchedStatus
            stats = fetchedStats
            state = .loaded(())
            lastLoadedInstanceId = selectedInstanceId
            lastLoadedAt = Date()
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }

    private func handleToggle(timer: Int?) {
        guard !isToggling else { return }
        isToggling = true
        toggleError = nil
        Task {
            do {
                guard let client = await servicesStore.adguardClient(instanceId: selectedInstanceId) else {
                    throw APIError.notConfigured
                }
                if isProtectionEnabled {
                    try await client.setProtection(enabled: false, durationSeconds: timer)
                } else {
                    try await client.setProtection(enabled: true, durationSeconds: nil)
                }
                await fetchAll()
            } catch {
                toggleError = error.localizedDescription
                showToggleError = true
            }
            isToggling = false
        }
    }
}
