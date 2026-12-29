import SwiftUI

struct TrueNASDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: TrueNASDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    private let accent = ServiceType.truenas.colors.primary
    private let columns = twoColumnGrid

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .truenas,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            readOnlyNotice

            if let snapshot {
                overview(snapshot)
                systemCard(snapshot.system)
                shareSection(snapshot.shareSummary)
                workloadSection(snapshot.workloadSummary)
                if snapshot.servicesFailed {
                    Notice(tone: .warning, text: localizer.t.truenasServices + " — " + localizer.t.error)
                } else {
                    serviceSection(snapshot.services)
                }
                if snapshot.poolsFailed {
                    Notice(tone: .warning, text: localizer.t.truenasPools + " — " + localizer.t.error)
                } else {
                    poolSection(snapshot.pools)
                }
                if snapshot.disksFailed {
                    Notice(tone: .warning, text: localizer.t.truenasDisks + " — " + localizer.t.error)
                } else {
                    diskSection(snapshot.disks)
                }
                if snapshot.alertsFailed {
                    Notice(tone: .warning, text: localizer.t.truenasAlerts + " — " + localizer.t.error)
                } else {
                    alertSection(snapshot.alerts)
                }
            }
        }
        .navigationTitle(localizer.t.truenasDashboard)
        .task(id: selectedInstanceId) {
            await fetchDashboard()
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .truenas)
        snapshot = nil
    }

    private var readOnlyNotice: some View {
        Notice(tone: .info, text: localizer.t.truenasReadOnlyApiKey)
    }

    private func overview(_ snapshot: TrueNASDashboardSnapshot) -> some View {
        LazyVGrid(columns: columns, spacing: AppTheme.tileSpacing) {
            MetricTile(
                label: localizer.t.truenasHealthyPools,
                value: snapshot.poolsFailed ? "—" : "\(snapshot.healthyPoolCount)/\(snapshot.pools.count)",
                icon: snapshot.poolsFailed ? "questionmark.circle" : "checkmark.seal.fill",
                tint: poolHealthColor(snapshot)
            )
            if !snapshot.poolsFailed {
                MetricTile(
                    label: localizer.t.truenasStorageUsed,
                    value: Formatters.formatPercent(snapshot.storageUsedPercent),
                    detail: "\(Formatters.formatBytes(snapshot.usedStorageBytes)) / \(Formatters.formatBytes(snapshot.totalStorageBytes))",
                    icon: "externaldrive.fill",
                    tint: AppTheme.capacityColor(snapshot.storageUsedPercent, normal: accent)
                )
            }
            MetricTile(
                label: localizer.t.truenasShares,
                value: "\(snapshot.shareSummary.totalCount)",
                icon: "folder.fill.badge.gearshape",
                tint: accent
            )
            MetricTile(
                label: localizer.t.truenasAlerts,
                value: snapshot.alertsFailed ? "—" : "\(snapshot.alerts.count)",
                icon: !snapshot.alertsFailed && snapshot.alerts.isEmpty ? "bell.slash.fill" : "exclamationmark.triangle.fill",
                tint: !snapshot.alertsFailed && snapshot.alerts.isEmpty ? AppTheme.running : AppTheme.warning
            )
        }
    }

    private func systemCard(_ system: TrueNASSystemInfo) -> some View {
        HomelabPanel(title: localizer.t.truenasSystem, icon: "server.rack", accent: accent, spacing: 0) {
            infoRow(localizer.t.truenasVersion, system.version)
            if let hostname = system.hostname {
                infoRow(localizer.t.truenasHost, hostname)
            }
            if let product = system.systemProduct {
                infoRow(localizer.t.truenasProduct, product)
            }
            if let uptime = system.uptime {
                infoRow(localizer.t.truenasUptime, uptime)
            }
        }
    }

    @ViewBuilder
    private func shareSection(_ summary: TrueNASShareSummary) -> some View {
        if summary.totalCount > 0 {
            HomelabPanel(title: localizer.t.truenasShares, icon: "folder.fill.badge.gearshape", accent: accent, spacing: 0) {
                HeaderCount(value: summary.totalCount)
            } content: {
                infoRow(localizer.t.truenasSMB, "\(summary.smbCount)")
                infoRow(localizer.t.truenasNFS, "\(summary.nfsCount)")
                infoRow(localizer.t.truenasISCSI, "\(summary.iscsiCount)")
            }
        }
    }

    @ViewBuilder
    private func workloadSection(_ summary: TrueNASWorkloadSummary) -> some View {
        if summary.hasWorkloads {
            VStack(alignment: .leading, spacing: 12) {
                sectionHeader(localizer.t.truenasWorkloads)

                LazyVGrid(columns: columns, spacing: AppTheme.tileSpacing) {
                    MetricTile(
                        label: localizer.t.truenasApps,
                        value: "\(summary.appsRunning)/\(summary.appsTotal)",
                        icon: "shippingbox.fill",
                        tint: summary.appsRunning == summary.appsTotal ? AppTheme.running : AppTheme.warning
                    )
                    MetricTile(
                        label: localizer.t.truenasVirtualMachines,
                        value: "\(summary.virtualMachinesRunning)/\(summary.virtualMachinesTotal)",
                        icon: "cpu.fill",
                        tint: summary.virtualMachinesRunning == summary.virtualMachinesTotal ? AppTheme.running : AppTheme.warning
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func serviceSection(_ services: [TrueNASServiceStatus]) -> some View {
        if !services.isEmpty {
            HomelabPanel(title: localizer.t.truenasServices, icon: "switch.2", accent: accent) {
                Text("\(services.filter(\.running).count) / \(services.count)")
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityLabel("\(localizer.t.truenasRunningServices): \(services.filter(\.running).count) / \(services.count)")
            } content: {
                PanelRows(Array(services.prefix(8))) { service in
                    PanelRow(
                        title: service.name,
                        detail: service.enabled ? localizer.t.truenasEnabled : localizer.t.truenasStopped
                    ) {
                        StatusMark(
                            tone: serviceTone(service),
                            label: service.running ? localizer.t.truenasRunning : service.state.capitalized
                        )
                    }
                }
            }
        }
    }

    private func poolSection(_ pools: [TrueNASPool]) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.truenasPools)
                .sectionLabel()

            if pools.isEmpty {
                PanelNote(localizer.t.noData)
                    .padding(AppTheme.padding)
                    .panelSurface()
            } else {
                ForEach(pools) { pool in
                    poolCard(pool)
                }
            }
        }
    }

    private func poolCard(_ pool: TrueNASPool) -> some View {
        HomelabPanel(title: pool.name, icon: "externaldrive.connected.to.line.below.fill", accent: accent) {
            ToneBadge(tone: pool.healthy ? .ok : .warning, label: pool.status.capitalized)
        } content: {
            CapacityFigures(
                used: Formatters.formatBytes(pool.usedBytes),
                total: Formatters.formatBytes(pool.sizeBytes),
                percent: pool.usedPercent,
                accent: accent
            )
            Text("\(localizer.t.truenasAvailable): \(Formatters.formatBytes(pool.availableBytes))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(AppTheme.textMuted)
        }
    }

    private func diskSection(_ disks: [TrueNASDisk]) -> some View {
        HomelabPanel(title: localizer.t.truenasDisks, icon: "internaldrive.fill", accent: accent) {
            HeaderCount(value: disks.count)
        } content: {
            if disks.isEmpty {
                PanelNote(localizer.t.noData)
            } else {
                PanelRows(Array(disks.prefix(12))) { disk in
                    PanelRow(title: disk.name, detail: diskSubtitle(disk)) {
                        Text(Formatters.formatBytes(disk.sizeBytes))
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppTheme.text)
                    }
                }
            }
        }
    }

    private func alertSection(_ alerts: [TrueNASAlert]) -> some View {
        HomelabPanel(title: localizer.t.truenasAlerts, icon: "bell.badge.fill", accent: accent) {
            HeaderCount(value: alerts.count)
        } content: {
            if alerts.isEmpty {
                PanelNote(localizer.t.truenasNoAlerts)
            } else {
                PanelRows(Array(alerts.prefix(8))) { alert in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            ToneBadge(tone: alertTone(alert.level), label: alert.level.capitalized)
                            Spacer()
                            if let createdAt = alert.createdAt {
                                Text(createdAt)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AppTheme.textMuted)
                                    .lineLimit(1)
                            }
                        }
                        Text(alert.message)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, AppTheme.tileSpacing)
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .sectionLabel()
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        KeyValueRow(label: title, value: value)
    }

    private func poolHealthColor(_ snapshot: TrueNASDashboardSnapshot) -> Color {
        guard !snapshot.pools.isEmpty else { return AppTheme.warning }
        return snapshot.healthyPoolCount == snapshot.pools.count ? AppTheme.running : AppTheme.warning
    }

    private func alertTone(_ level: String) -> StatusTone {
        let normalized = level.lowercased()
        if normalized.contains("critical") || normalized.contains("error") || normalized.contains("alert") {
            return .error
        }
        if normalized.contains("warning") || normalized.contains("warn") {
            return .warning
        }
        return .info
    }

    private func serviceTone(_ service: TrueNASServiceStatus) -> StatusTone {
        if service.running { return .ok }
        return service.enabled ? .warning : .unknown
    }

    private func diskSubtitle(_ disk: TrueNASDisk) -> String {
        let parts = [disk.model, disk.pool, disk.serial].compactMap { value in
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        return parts.isEmpty ? localizer.t.noData : parts.joined(separator: " • ")
    }

    private func fetchDashboard() async {
        guard let client = await servicesStore.truenasClient(instanceId: selectedInstanceId) else {
            state = .error(.notConfigured)
            return
        }

        state = .loading
        do {
            snapshot = try await client.getDashboardSnapshot()
            state = .loaded(())
        } catch {
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
