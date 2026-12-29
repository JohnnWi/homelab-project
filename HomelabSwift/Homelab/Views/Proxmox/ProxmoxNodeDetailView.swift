import Charts
import SwiftUI

struct ProxmoxNodeDetailView: View {
    let instanceId: UUID
    let nodeName: String

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var nodeStatus: ProxmoxNodeStatus?
    @State private var vms: [ProxmoxVM] = []
    @State private var lxcs: [ProxmoxLXC] = []
    @State private var storages: [ProxmoxStorage] = []
    @State private var tasks: [ProxmoxTask] = []
    @State private var performanceHistory: [ProxmoxRRDData] = []
    @State private var performanceTimeframe: ProxmoxRRDTimeframe = .day
    @State private var performanceLoading = false
    @State private var performanceError: String?
    @State private var state: LoadableState<Void> = .idle

    private let proxmoxColor = ServiceType.proxmox.colors.primary
    private var regularVMs: [ProxmoxVM] {
        vms.filter { !$0.isTemplate }
    }
    private var regularLXCs: [ProxmoxLXC] {
        lxcs.filter { !$0.isTemplate }
    }
    private var templateGuests: [ProxmoxNodeTemplateGuest] {
        let vmTemplates = vms
            .filter(\.isTemplate)
            .map {
                ProxmoxNodeTemplateGuest(
                    vmid: $0.vmid,
                    guestType: .qemu,
                    displayName: $0.displayName,
                    tags: $0.tagList,
                    lock: $0.lock
                )
            }
        let lxcTemplates = lxcs
            .filter(\.isTemplate)
            .map {
                ProxmoxNodeTemplateGuest(
                    vmid: $0.vmid,
                    guestType: .lxc,
                    displayName: $0.displayName,
                    tags: $0.tagList,
                    lock: $0.lock
                )
            }

        return (vmTemplates + lxcTemplates).sorted {
            if $0.guestType != $1.guestType {
                return $0.guestType.rawValue < $1.guestType.rawValue
            }
            return $0.vmid < $1.vmid
        }
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .proxmox,
            instanceId: instanceId,
            state: state,
            onRefresh: fetchAll
        ) {
            // System info
            if let status = nodeStatus {
                systemInfoSection(status)
            }

            // Resource gauges
            if let status = nodeStatus {
                resourceGaugesSection(status)
            }

            performanceSection

            // VMs
            if !regularVMs.isEmpty {
                vmListSection
            }

            // LXCs
            if !regularLXCs.isEmpty {
                lxcListSection
            }

            if !templateGuests.isEmpty {
                templateListSection
            }

            // Storage
            if !storages.isEmpty {
                storageSection
            }

            // Quick actions
            quickActionsSection

            // Recent tasks
            if !tasks.isEmpty {
                tasksSection
            }
        }
        .navigationTitle(nodeName)
        .navigationDestination(for: ProxmoxRoute.self) { route in
            switch route {
            case .guestDetail(let instanceId, let nodeName, let vmid, let guestType):
                ProxmoxGuestDetailView(instanceId: instanceId, nodeName: nodeName, vmid: vmid, guestType: guestType)
            case .storageContent(let instanceId, let nodeName, let storageName, let storageType):
                ProxmoxStorageContentView(instanceId: instanceId, nodeName: nodeName, storageName: storageName, storageType: storageType)
            case .firewall(let instanceId, let scope):
                ProxmoxFirewallView(instanceId: instanceId, scope: scope.toScope)
            case .network(let instanceId, let nodeName):
                ProxmoxNetworkView(instanceId: instanceId, nodeName: nodeName)
            case .services(let instanceId, let nodeName):
                ProxmoxServicesView(instanceId: instanceId, nodeName: nodeName)
            case .taskLog(let instanceId, let nodeName, let task):
                ProxmoxTaskLogView(instanceId: instanceId, nodeName: nodeName, task: task)
            case .ceph(let instanceId, let nodeName):
                ProxmoxCephView(instanceId: instanceId, nodeName: nodeName)
            case .createGuest(let instanceId, let preferredNode):
                ProxmoxCreateGuestView(instanceId: instanceId, preferredNode: preferredNode)
            default:
                EmptyView()
            }
        }
        .task { await fetchAll() }
        .task(id: performanceTimeframe) {
            guard state.value != nil,
                  let client = await servicesStore.proxmoxClient(instanceId: instanceId) else { return }
            await loadPerformanceHistory(using: client)
        }
    }

    // MARK: - System Info

    private func systemInfoSection(_ status: ProxmoxNodeStatus) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.proxmoxSystemInfo.sentenceCased())
                .sectionLabel()

            VStack(spacing: 0) {
                infoRow(label: localizer.t.proxmoxNode, value: nodeName)
                Hairline().padding(.leading, 16)
                infoRow(label: localizer.t.proxmoxKernel, value: status.kversion ?? "-")
                Hairline().padding(.leading, 16)
                infoRow(label: localizer.t.proxmoxPveLabel, value: status.pveversion ?? "-")
                Hairline().padding(.leading, 16)
                if let cpuInfo = status.cpuinfo {
                    infoRow(label: localizer.t.proxmoxCpu, value: "\(cpuInfo.model ?? "-") (\(cpuInfo.cores ?? 0)C/\(cpuInfo.sockets ?? 1)S)")
                    Hairline().padding(.leading, 16)
                }
                infoRow(label: localizer.t.proxmoxUptime, value: formatUptime(status.uptime))
                if let loadavg = status.loadavg, loadavg.count >= 3 {
                    Hairline().padding(.leading, 16)
                    infoRow(label: localizer.t.proxmoxLoadAverage, value: "\(loadavg[0]), \(loadavg[1]), \(loadavg[2])")
                }
            }
            .panelSurface()
        }
    }

    private func infoRow(label: String, value: String) -> some View {
        KeyValueRow(label: label, value: value)
            .padding(.horizontal, AppTheme.padding)
            .padding(.vertical, 4)
    }

    // MARK: - Resource Gauges

    private func resourceGaugesSection(_ status: ProxmoxNodeStatus) -> some View {
        HomelabPanel(title: localizer.t.proxmoxResources.sentenceCased(), icon: "gauge.with.dots.needle.33percent", accent: proxmoxColor, spacing: AppTheme.gridSpacing) {
            MeterRow(label: localizer.t.proxmoxCpu, percent: (status.cpu ?? 0) * 100, icon: "cpu", accent: proxmoxColor)
            MeterRow(
                label: localizer.t.proxmoxRam,
                percent: status.memory?.usedPercent ?? 0,
                icon: "memorychip",
                detail: "\(Formatters.formatBytes(Double(status.memory?.used ?? 0))) / \(Formatters.formatBytes(Double(status.memory?.total ?? 0)))",
                accent: proxmoxColor
            )
            MeterRow(
                label: localizer.t.proxmoxSwap,
                percent: status.swap?.usedPercent ?? 0,
                icon: "arrow.left.arrow.right",
                detail: "\(Formatters.formatBytes(Double(status.swap?.used ?? 0))) / \(Formatters.formatBytes(Double(status.swap?.total ?? 0)))",
                accent: proxmoxColor
            )
            MeterRow(
                label: localizer.t.proxmoxDisk,
                percent: status.rootfs?.usedPercent ?? 0,
                icon: "internaldrive",
                detail: "\(Formatters.formatBytes(Double(status.rootfs?.used ?? 0))) / \(Formatters.formatBytes(Double(status.rootfs?.total ?? 0)))",
                accent: proxmoxColor,
                capacity: true
            )
        }
    }

    // MARK: - Performance

    private var performanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(localizer.t.proxmoxPerformance.sentenceCased())
                    .sectionLabel()
                Spacer()
                Picker(localizer.t.proxmoxTimeframe, selection: $performanceTimeframe) {
                    Text(localizedPerformanceTimeframe(.hour)).tag(ProxmoxRRDTimeframe.hour)
                    Text(localizedPerformanceTimeframe(.day)).tag(ProxmoxRRDTimeframe.day)
                    Text(localizedPerformanceTimeframe(.week)).tag(ProxmoxRRDTimeframe.week)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 190)
            }

            if let latestSample {
                LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                    historySummaryCard(
                        label: localizer.t.proxmoxCpu,
                        value: Formatters.formatPercent(latestSample.cpuPercent),
                        icon: "cpu",
                        color: proxmoxColor
                    )
                    historySummaryCard(
                        label: localizer.t.proxmoxRam,
                        value: Formatters.formatPercent(latestSample.memoryPercent),
                        icon: "memorychip",
                        color: proxmoxColor
                    )
                    historySummaryCard(
                        label: localizer.t.proxmoxTraffic,
                        value: formattedRate(latestSample.networkRate),
                        icon: "network",
                        color: proxmoxColor
                    )
                    historySummaryCard(
                        label: localizer.t.proxmoxDiskActivity,
                        value: formattedRate(latestSample.diskRate),
                        icon: "internaldrive.fill",
                        color: proxmoxColor
                    )
                }
            }

            if performanceLoading && performanceHistory.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .panelSurface()
            } else if !utilizationSeries.isEmpty {
                NodePerformanceChart(
                    title: localizer.t.proxmoxUtilization,
                    timeframe: performanceTimeframe,
                    series: utilizationSeries,
                    valueFormatter: { Formatters.formatPercent($0) }
                )
                NodePerformanceChart(
                    title: localizer.t.proxmoxTraffic,
                    timeframe: performanceTimeframe,
                    series: trafficSeries,
                    valueFormatter: { formattedRate($0) }
                )
                NodePerformanceChart(
                    title: localizer.t.proxmoxDiskActivity,
                    timeframe: performanceTimeframe,
                    series: diskSeries,
                    valueFormatter: { formattedRate($0) }
                )
            } else {
                StateMessage(icon: "chart.xyaxis.line", title: performanceError ?? localizer.t.proxmoxNoMetricsAvailable)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .panelSurface()
            }
        }
    }

    private func historySummaryCard(label: String, value: String, icon: String, color: Color) -> some View {
        MetricTile(label: label, value: value, icon: icon, tint: color)
    }

    // MARK: - VM List

    private var vmListSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.proxmoxVMs.sentenceCased())
                .sectionLabel()

            ForEach(regularVMs.sorted(by: { $0.vmid < $1.vmid })) { vm in
                NavigationLink(value: ProxmoxRoute.guestDetail(instanceId: instanceId, nodeName: nodeName, vmid: vm.vmid, guestType: .qemu)) {
                    compactGuestRow(name: vm.displayName, vmid: vm.vmid, status: vm.status, icon: "desktopcomputer", cpuPercent: vm.cpuPercent, memPercent: vm.memPercent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - LXC List

    private var lxcListSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.proxmoxContainers.sentenceCased())
                .sectionLabel()

            ForEach(regularLXCs.sorted(by: { $0.vmid < $1.vmid })) { lxc in
                NavigationLink(value: ProxmoxRoute.guestDetail(instanceId: instanceId, nodeName: nodeName, vmid: lxc.vmid, guestType: .lxc)) {
                    compactGuestRow(name: lxc.displayName, vmid: lxc.vmid, status: lxc.status, icon: "shippingbox.fill", cpuPercent: lxc.cpuPercent, memPercent: lxc.memPercent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Templates

    private var templateListSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(localizer.t.proxmoxTemplates.sentenceCased())
                    .sectionLabel()
                Spacer()
                HeaderCount(value: templateGuests.count)
            }

            ForEach(templateGuests) { template in
                NavigationLink(value: ProxmoxRoute.guestDetail(instanceId: instanceId, nodeName: nodeName, vmid: template.vmid, guestType: template.guestType)) {
                    compactTemplateRow(template)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Storage

    private var storageSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
            Text(localizer.t.proxmoxStorage.sentenceCased()).sectionLabel()

            ForEach(storages) { storage in
                NavigationLink(value: ProxmoxRoute.storageContent(instanceId: instanceId, nodeName: nodeName, storageName: storage.storage, storageType: storage.type)) {
                    HomelabPanel(title: storage.storage, icon: "externaldrive", accent: proxmoxColor) {
                        if let type = storage.type {
                            Tag(type)
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.textMuted)
                            .accessibilityHidden(true)
                    } content: {
                        if let total = storage.total, total > 0 {
                            MeterRow(
                                label: "\(Formatters.formatBytes(Double(storage.used ?? 0))) / \(Formatters.formatBytes(Double(total)))",
                                percent: storage.usedPercent,
                                accent: proxmoxColor,
                                capacity: true
                            )
                        }
                        if !storage.contentTypes.isEmpty {
                            Text(storage.contentTypes.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Tasks

    // MARK: - Quick Actions

    private var quickActionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.proxmoxActions.sentenceCased())
                .sectionLabel()

            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                NavigationLink(value: ProxmoxRoute.createGuest(instanceId: instanceId, preferredNode: nodeName)) {
                    quickActionButton(icon: "plus.circle.fill", label: localizer.t.proxmoxCreateGuest)
                }
                .buttonStyle(.plain)

                NavigationLink(value: ProxmoxRoute.network(instanceId: instanceId, nodeName: nodeName)) {
                    quickActionButton(icon: "network", label: localizer.t.proxmoxNetwork)
                }
                .buttonStyle(.plain)

                NavigationLink {
                    ProxmoxJournalView(instanceId: instanceId, nodeName: nodeName)
                } label: {
                    quickActionButton(icon: "text.alignleft", label: localizer.t.proxmoxJournal)
                }
                .buttonStyle(.plain)

                NavigationLink(value: ProxmoxRoute.services(instanceId: instanceId, nodeName: nodeName)) {
                    quickActionButton(icon: "gearshape.2.fill", label: localizer.t.proxmoxServices)
                }
                .buttonStyle(.plain)

                NavigationLink(value: ProxmoxRoute.firewall(instanceId: instanceId, scope: .node(nodeName))) {
                    quickActionButton(icon: "flame.fill", label: localizer.t.proxmoxFirewall)
                }
                .buttonStyle(.plain)

                NavigationLink(value: ProxmoxRoute.ceph(instanceId: instanceId, nodeName: nodeName)) {
                    quickActionButton(icon: "circle.grid.2x2.fill", label: localizer.t.proxmoxCeph)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func quickActionButton(icon: String, label: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .foregroundStyle(proxmoxColor)
                .frame(height: 20)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.text)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 72)
        .panelSurface(cornerRadius: AppTheme.smallRadius)
    }

    // MARK: - Tasks

    private var tasksSection: some View {
        HomelabPanel(title: localizer.t.proxmoxTasks.sentenceCased(), icon: "list.bullet.rectangle", accent: proxmoxColor) {
            PanelRows(Array(tasks.prefix(10))) { task in
                NavigationLink(value: ProxmoxRoute.taskLog(instanceId: instanceId, nodeName: nodeName, task: task)) {
                    PanelRow(title: task.type ?? localizer.t.proxmoxTaskLog, detail: "\(task.user ?? "—") · \(task.formattedStart)") {
                        StatusMark(
                            tone: task.isRunning ? .info : (task.isOk ? .ok : .error),
                            label: task.isRunning ? localizer.t.proxmoxRunning : (task.exitstatus ?? task.status ?? "—")
                        )
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.textMuted)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Helper Views

    private func compactGuestRow(name: String, vmid: Int, status: String?, icon: String, cpuPercent: Double, memPercent: Double) -> some View {
        PanelRow(title: "\(name) #\(vmid)", detail: localizedStatus(status)) {
            IconTile(icon: icon, tint: status?.lowercased() == "running" ? proxmoxColor : AppTheme.unknown)
        } trailing: {
            if status?.lowercased() == "running" {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(String(format: "%@ %@", localizer.t.proxmoxCpuLabel, Formatters.formatPercent(cpuPercent)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                    Text(String(format: "%@ %@", localizer.t.proxmoxRamLabel, Formatters.formatPercent(memPercent)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AppTheme.padding)
        .padding(.vertical, 4)
        .panelSurface()
    }

    private func compactTemplateRow(_ template: ProxmoxNodeTemplateGuest) -> some View {
        HStack(spacing: 10) {
            IconTile(icon: template.guestType == .qemu ? "square.stack.3d.up.fill" : "shippingbox.circle.fill", tint: AppTheme.violet, size: 28)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(template.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                    Text("#\(template.vmid)")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                }

                HStack(spacing: 4) {
                    Text(localizer.t.proxmoxTemplate)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.violet)
                    Text(template.guestType == .qemu ? localizer.t.proxmoxGuestTypeQemu : localizer.t.proxmoxGuestTypeLxc)
                        .font(.caption2)
                        .foregroundStyle(proxmoxColor)
                    if let lock = template.lock, !lock.isEmpty {
                        Text("· \(localizer.t.proxmoxLocked): \(lock)")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.warning)
                    }
                }

                if !template.tags.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(template.tags.prefix(3), id: \.self) { tag in
                            Tag(tag, color: proxmoxColor)
                        }
                    }
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)
        }
        .padding(AppTheme.innerPadding)
        .panelSurface()
    }

    // MARK: - Helpers

    private func formatUptime(_ seconds: Int?) -> String {
        guard let seconds, seconds > 0 else { return "-" }
        let days = seconds / 86400
        let hours = (seconds % 86400) / 3600
        let minutes = (seconds % 3600) / 60
        if days > 0 { return "\(days)d \(hours)h \(minutes)m" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }

    private func localizedStatus(_ status: String?) -> String {
        switch status?.lowercased() {
        case "running":
            return localizer.t.proxmoxRunning
        case "stopped":
            return localizer.t.proxmoxStopped
        case "paused":
            return localizer.t.proxmoxPaused
        case .some(let value) where !value.isEmpty:
            return value.capitalized
        default:
            return localizer.t.proxmoxUnknown
        }
    }

    private var latestSample: ProxmoxRRDData? {
        performanceHistory.last(where: \.hasData)
    }

    private var utilizationSeries: [NodeMetricChartSeries] {
        [
            NodeMetricChartSeries(
                id: "cpu",
                label: localizer.t.proxmoxCpu,
                color: proxmoxColor,
                points: performanceHistory.compactMap { sample in
                    guard let date = sample.date else { return nil }
                    return NodeMetricChartPoint(date: date, value: sample.cpuPercent)
                }
            ),
            NodeMetricChartSeries(
                id: "memory",
                label: localizer.t.proxmoxRam,
                color: AppTheme.info,
                points: performanceHistory.compactMap { sample in
                    guard let date = sample.date else { return nil }
                    return NodeMetricChartPoint(date: date, value: sample.memoryPercent)
                }
            )
        ]
        .filter { !$0.points.isEmpty }
    }

    private var trafficSeries: [NodeMetricChartSeries] {
        [
            NodeMetricChartSeries(
                id: "netin",
                label: localizer.t.proxmoxIn,
                color: AppTheme.info,
                points: performanceHistory.compactMap { sample in
                    guard let date = sample.date, let value = sample.netin else { return nil }
                    return NodeMetricChartPoint(date: date, value: max(value, 0))
                }
            ),
            NodeMetricChartSeries(
                id: "netout",
                label: localizer.t.proxmoxOut,
                color: proxmoxColor,
                points: performanceHistory.compactMap { sample in
                    guard let date = sample.date, let value = sample.netout else { return nil }
                    return NodeMetricChartPoint(date: date, value: max(value, 0))
                }
            )
        ]
        .filter { !$0.points.isEmpty }
    }

    private var diskSeries: [NodeMetricChartSeries] {
        [
            NodeMetricChartSeries(
                id: "diskread",
                label: localizer.t.proxmoxRead,
                color: proxmoxColor,
                points: performanceHistory.compactMap { sample in
                    guard let date = sample.date, let value = sample.diskread else { return nil }
                    return NodeMetricChartPoint(date: date, value: max(value, 0))
                }
            ),
            NodeMetricChartSeries(
                id: "diskwrite",
                label: localizer.t.proxmoxWrite,
                color: AppTheme.info,
                points: performanceHistory.compactMap { sample in
                    guard let date = sample.date, let value = sample.diskwrite else { return nil }
                    return NodeMetricChartPoint(date: date, value: max(value, 0))
                }
            )
        ]
        .filter { !$0.points.isEmpty }
    }

    private func formattedRate(_ bytesPerSecond: Double) -> String {
        "\(Formatters.formatBytes(bytesPerSecond))/s"
    }

    private func localizedPerformanceTimeframe(_ timeframe: ProxmoxRRDTimeframe) -> String {
        switch timeframe {
        case .hour:
            return localizer.t.proxmoxLastHour
        case .day:
            return localizer.t.proxmoxLastDay
        case .week:
            return localizer.t.proxmoxLastWeek
        }
    }

    // MARK: - Data Fetching

    private func fetchAll() async {
        state = .loading
        do {
            guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else {
                state = .error(.notConfigured)
                return
            }

            async let statusTask = client.getNodeStatus(node: nodeName)
            async let vmsTask = client.getVMs(node: nodeName, includeTemplates: true)
            async let lxcsTask = client.getLXCs(node: nodeName, includeTemplates: true)
            async let storageTask = client.getStorage(node: nodeName)
            async let tasksTask = client.getTasks(node: nodeName, limit: 20)

            nodeStatus = try await statusTask
            vms = (try? await vmsTask) ?? []
            lxcs = (try? await lxcsTask) ?? []
            storages = (try? await storageTask) ?? []
            tasks = (try? await tasksTask) ?? []

            await loadPerformanceHistory(using: client)

            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }

    private func loadPerformanceHistory(using client: ProxmoxAPIClient) async {
        performanceLoading = true
        defer { performanceLoading = false }

        do {
            performanceHistory = try await client.getNodeRRDData(node: nodeName, timeframe: performanceTimeframe)
            performanceError = nil
        } catch {
            performanceHistory = []
            performanceError = error.localizedDescription
        }
    }
}

private struct ProxmoxNodeTemplateGuest: Identifiable, Hashable {
    let vmid: Int
    let guestType: ProxmoxGuestType
    let displayName: String
    let tags: [String]
    let lock: String?

    var id: String {
        "\(guestType.rawValue)-\(vmid)"
    }
}

private struct NodeMetricChartPoint: Identifiable {
    let date: Date
    let value: Double

    var id: TimeInterval { date.timeIntervalSince1970 }
}

private struct NodeMetricChartSeries: Identifiable {
    let id: String
    let label: String
    let color: Color
    let points: [NodeMetricChartPoint]
}

private struct NodePerformanceChart: View {
    let title: String
    let timeframe: ProxmoxRRDTimeframe
    let series: [NodeMetricChartSeries]
    let valueFormatter: (Double) -> String

    private var maxValue: Double {
        max(series.flatMap(\.points).map(\.value).max() ?? 0, 1)
    }

    var body: some View {
        HomelabPanel(title: title, spacing: AppTheme.innerPadding) {
            Chart {
                ForEach(series) { item in
                    ForEach(item.points) { point in
                        LineMark(
                            x: .value("Time", point.date),
                            y: .value(item.label, point.value),
                            series: .value("Series", item.label)
                        )
                        .foregroundStyle(item.color)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .interpolationMethod(.monotone)
                    }
                }
            }
            .chartYScale(domain: 0...maxValue)
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let raw = value.as(Double.self) {
                            Text(valueFormatter(raw)).font(.caption2)
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            switch timeframe {
                            case .week:
                                Text(date, format: .dateTime.month().day())
                            case .day:
                                Text(date, format: .dateTime.hour())
                            case .hour:
                                Text(date, format: .dateTime.hour().minute())
                            }
                        }
                    }
                }
            }
            .frame(height: 170)

            ChartLegend(items: series.map { ($0.label, $0.color) })
        }
    }
}

private struct ProxmoxJournalView: View {
    let instanceId: UUID
    let nodeName: String

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @State private var state: LoadableState<Void> = .idle
    @State private var items: [ProxmoxJournalLine] = []

    var body: some View {
        ServiceDashboardLayout(serviceType: .proxmox, instanceId: instanceId, state: state, onRefresh: fetchData) {
            if items.isEmpty {
                StateMessage(icon: "text.alignleft", title: localizer.t.proxmoxJournalEmpty)
            } else {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(items.indices, id: \.self) { index in
                        let line = items[index]
                        VStack(alignment: .leading, spacing: 4) {
                            if let timestamp = line.timestamp {
                                Text(Date(timeIntervalSince1970: timestamp).formatted())
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                            Text(line.text)
                                .font(.system(.footnote, design: .monospaced))
                        }
                    }
                }
                .panelSurface()
            }
        }
        .navigationTitle(localizer.t.proxmoxJournal + " · " + nodeName)
        .navigationBarTitleDisplayMode(.inline)
        .task { await fetchData() }
    }

    private func fetchData() async {
        state = .loading
        guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else {
            state = .error(.notConfigured)
            return
        }
        do {
            items = try await client.getJournal(node: nodeName)
            state = .loaded(())
        } catch let error as APIError {
            state = .error(error)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}
