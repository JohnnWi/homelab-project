import SwiftUI

// Maps to app/beszel/[systemId].tsx — system detail with info, resources, network, containers

struct BeszelSystemDetail: View {
    let instanceId: UUID
    let systemId: String

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var system: BeszelSystem?
    @State private var records: [BeszelSystemRecord] = []
    @State private var systemDetails: BeszelSystemDetails?
    @State private var smartDevices: [BeszelSmartDevice] = []
    @State private var isLoading = true
    @State private var fetchError: String?
    @State private var showFetchError = false

    // Sheet state
    @State private var expandedMetric: ExtraMetricType?
    @State private var expandedGpuMetric: GpuMetricType?
    @State private var expandedSmartDevice: BeszelSmartDevice?
    @State private var expandedResource: ResourceMetricType?
    @State private var expandedDiskFs: DiskFsUsage?
    @State private var expandedDockerMetric: DockerMetricType?
    @State private var showCpuDetail = false
    @State private var isSystemInfoExpanded = false

    private let beszelColor = ServiceType.beszel.colors.primary


    var body: some View {
        ScrollView {
            if isLoading && system == nil {
                VStack(spacing: AppTheme.gridSpacing) {
                    SkeletonPanel(rows: 1)
                    SkeletonPanel(rows: 5)
                }
                .padding(AppTheme.padding)
            } else if let system {
                LazyVStack(spacing: AppTheme.gridSpacing) {
                    if let info = system.info {
                        combinedHeaderCard(system, info: info)
                        resourcesSection(system: system, info: info)
                    } else {
                        headerCard(system)
                    }

                    // S.M.A.R.T. Devices
                    SmartDevicesSection(
                        devices: smartDevices,
                        localizer: localizer,
                        expandedDevice: $expandedSmartDevice
                    )

                    // Docker metrics
                    if let summary = dockerSummary {
                        DockerMetricsSection(
                            summary: summary,
                            localizer: localizer,
                            hasNetwork: hasDockerNetwork,
                            onCpuClick: { expandedDockerMetric = .cpu },
                            onMemoryClick: { expandedDockerMetric = .memory },
                            onNetworkClick: { expandedDockerMetric = .network }
                        )
                    }

                    // Per-core CPU
                    if let cores = latestStats?.cpuCoreUsageValues, !cores.isEmpty {
                        PerCoreCpuSection(cores: cores, localizer: localizer)
                    }

                    // GPU
                    if let stats = latestStats, !stats.gpuEntries.isEmpty {
                        GpuMetricsSection(
                            stats: stats,
                            localizer: localizer,
                            expandedGpuMetric: $expandedGpuMetric
                        )
                    }

                    // Extra metrics
                    if let stats = latestStats {
                        ExtraMetricsSection(
                            stats: stats,
                            localizer: localizer,
                            expandedMetric: $expandedMetric
                        )
                    }

                    containersLink

                }
                .padding(AppTheme.padding)
            } else {
                StateMessage(icon: "server.rack", title: localizer.t.noData)
            }
        }
        .servicePageBackground(beszelColor)
        .navigationTitle(system?.name ?? localizer.t.beszelSystemDetail)
        .refreshable { await fetchAll() }
        .task { await fetchAll() }
        .alert(localizer.t.error, isPresented: $showFetchError) {
            Button(localizer.t.confirm, role: .cancel) { }
        } message: {
            Text(fetchError ?? localizer.t.errorUnknown)
        }
        // Sheets
        .sheet(item: $expandedMetric) { metric in
            ExtraMetricDetailSheet(
                metricType: metric,
                records: sortedHistoryStats,
                localizer: localizer
            )
        }
        .sheet(item: $expandedGpuMetric) { metric in
            GpuDetailSheet(
                metricType: metric,
                records: sortedHistoryStats,
                localizer: localizer
            )
        }
        .sheet(item: $expandedSmartDevice) { device in
            SmartDetailSheet(device: device, localizer: localizer)
        }
        .sheet(item: $expandedResource) { metric in
            ResourceMetricDetailSheet(metricType: metric, records: sortedHistoryStats, localizer: localizer)
        }
        .sheet(item: $expandedDiskFs) { filesystem in
            DiskFsDetailSheet(filesystem: filesystem, records: sortedHistoryStats, localizer: localizer)
        }
        .sheet(item: $expandedDockerMetric) { metric in
            DockerDetailSheet(metricType: metric, records: sortedHistoryStats, localizer: localizer)
        }
        .sheet(isPresented: $showCpuDetail) {
            CpuDetailSheet(records: sortedHistoryStats, localizer: localizer)
        }
    }

    // MARK: - Computed

    private var latestStats: BeszelRecordStats? {
        records.sorted { ($0.created ?? "") > ($1.created ?? "") }.first?.stats
    }

    private var sortedHistoryStats: [BeszelRecordStats] {
        records.sorted { ($0.created ?? "") < ($1.created ?? "") }.suffix(30).map(\.stats)
    }

    private var dockerSummary: DockerMetricSummary? {
        guard let containers = latestStats?.dc, !containers.isEmpty else { return nil }
        let totalCpu = containers.reduce(0.0) { $0 + $1.cpuValue }
        let totalMem = containers.reduce(0.0) { $0 + $1.mValue }
        let totalUp = containers.compactMap(\.bandwidthUpBytesPerSec).reduce(0.0, +)
        let totalDown = containers.compactMap(\.bandwidthDownBytesPerSec).reduce(0.0, +)
        let hasNetwork = containers.contains { $0.bandwidthUpBytesPerSec != nil }
        return DockerMetricSummary(
            cpuPercent: totalCpu, memoryUsedMb: totalMem,
            uploadRate: hasNetwork ? totalUp : nil,
            downloadRate: hasNetwork ? totalDown : nil
        )
    }

    private var dockerCpuHistoryPercent: [Double] {
        dockerSeries { $0.cpuValue }
    }

    private var dockerMemoryUsedHistoryMb: [Double] {
        dockerSeries { $0.mValue }
    }

    private var dockerUploadHistoryBytesPerSec: [Double] {
        dockerOptionalSeries { $0.bandwidthUpBytesPerSec }
    }

    private var dockerDownloadHistoryBytesPerSec: [Double] {
        dockerOptionalSeries { $0.bandwidthDownBytesPerSec }
    }

    private var hasDockerNetwork: Bool {
        guard let summary = dockerSummary,
              summary.uploadRate != nil,
              summary.downloadRate != nil else { return false }
        return !dockerUploadHistoryBytesPerSec.isEmpty &&
            dockerDownloadHistoryBytesPerSec.count == dockerUploadHistoryBytesPerSec.count
    }

    private var rootDiskUsage: DiskFsUsage? {
        let used = latestStats?.du ?? system?.info?.du ?? 0
        let total = latestStats?.d ?? system?.info?.d ?? 0
        guard total > 0 else { return nil }
        return DiskFsUsage(key: "root", label: "root", usedGb: used, totalGb: total, isRoot: true)
    }

    private func dockerSeries(_ selector: (BeszelContainer) -> Double) -> [Double] {
        sortedHistoryStats.compactMap { stats in
            guard let containers = stats.dc, !containers.isEmpty else { return nil }
            return containers.reduce(0.0) { $0 + selector($1) }
        }
    }

    private func dockerOptionalSeries(_ selector: (BeszelContainer) -> Double?) -> [Double] {
        sortedHistoryStats.compactMap { stats in
            guard let containers = stats.dc, !containers.isEmpty else { return nil }
            let values = containers.compactMap(selector)
            guard !values.isEmpty else { return nil }
            return values.reduce(0.0, +)
        }
    }

    private func buildDiskItems(info: BeszelSystemInfo) -> [DiskFsUsage] {
        var items: [DiskFsUsage] = []
        if let root = rootDiskUsage {
            items.append(root)
        } else if let d = info.d, let du = info.du, d > 0 {
            items.append(DiskFsUsage(key: "root", label: "root", usedGb: du, totalGb: d, isRoot: true))
        }
        if let efs = latestStats?.efs {
            for (label, entry) in efs.sorted(by: { $0.key.localizedStandardCompare($1.key) == .orderedAscending }) {
                guard let d = entry.d, let du = entry.du, d > 0 else { continue }
                items.append(DiskFsUsage(key: label, label: label, usedGb: du, totalGb: d, isRoot: false))
            }
        }
        return items
    }

    // MARK: - Header Card

    private func statusTone(_ system: BeszelSystem) -> StatusTone {
        switch system.systemStatus {
        case .up: .ok
        case .down: .error
        case .paused, .pending, .unknown: .unknown
        }
    }

    private func statusLabel(_ system: BeszelSystem) -> String {
        switch system.systemStatus {
        case .up: localizer.t.beszelUp
        case .down: localizer.t.beszelDown
        case .paused: localizer.t.beszelPaused
        case .pending: localizer.t.beszelPending
        case .unknown: system.status
        }
    }

    private func headerCard(_ system: BeszelSystem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            PanelRow(
                title: system.name,
                detail: system.port.map { "\(system.host):\($0)" } ?? system.host
            ) {
                IconTile(icon: "server.rack", tint: ServiceType.beszel.colors.primary, size: 48)
            } trailing: {
                ToneBadge(tone: statusTone(system), label: statusLabel(system))
            }
            Text(String(format: localizer.t.beszelStatusRawFormat, system.status))
                .font(.caption2)
                .foregroundStyle(AppTheme.textMuted)
            if let updated = system.updated, !updated.isEmpty {
                Text(String(format: localizer.t.beszelLastUpdateFormat, Formatters.formatDate(updated)))
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
        .padding(.horizontal, AppTheme.padding)
        .padding(.vertical, AppTheme.tileSpacing)
        .panelSurface()
    }

    // MARK: - Combined Header + System Info

    private func combinedHeaderCard(_ system: BeszelSystem, info: BeszelSystemInfo) -> some View {
        let osDisplay = firstNonEmpty(systemDetails?.osName, info.os)
        let kernelDisplay = firstNonEmpty(systemDetails?.kernel, info.k)
        let hostnameDisplay = firstNonEmpty(systemDetails?.hostname, info.h)
        let cpuDisplay = firstNonEmpty(systemDetails?.cpu, info.cm)
        let coresDisplay = (systemDetails?.cores ?? 0) > 0 ? systemDetails?.cores : info.c
        let threadsDisplay = systemDetails?.threads
        let archDisplay = firstNonEmpty(systemDetails?.arch, nil)
        let memoryBytes = (systemDetails?.memory ?? 0) > 0 ? systemDetails?.memory : nil
        let memoryGbFallback = memoryBytes == nil ? info.mt : nil
        let uptimeSeconds = info.uValue

        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                IconTile(icon: "server.rack", tint: beszelColor, size: 48)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(system.name)
                        .font(.headline)
                    if let port = system.port {
                        Text("\(system.host):\(port)")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    } else {
                        Text(system.host)
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }

                Spacer()

                ToneBadge(tone: statusTone(system), label: statusLabel(system))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            // Expandable system info
            Hairline()

            Button {
                withAnimation(AppTheme.motion) {
                    isSystemInfoExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(beszelColor)

                    Text(localizer.t.beszelSystemInfo)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)

                    if let host = hostnameDisplay, !host.isEmpty {
                        Text("·")
                            .foregroundStyle(AppTheme.textMuted)
                        Text(host)
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }

                    Spacer()

                    Image(systemName: isSystemInfoExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isSystemInfoExpanded {
                Hairline()

                VStack(spacing: 0) {
                    if let os = osDisplay, !os.isEmpty {
                        infoRow(label: localizer.t.beszelOs, value: os)
                    }
                    if let k = kernelDisplay, !k.isEmpty {
                        Hairline()
                        infoRow(label: localizer.t.beszelKernel, value: k)
                    }
                    if let cm = cpuDisplay, !cm.isEmpty {
                        Hairline()
                        infoRow(label: localizer.t.beszelCpu, value: cm)
                    }
                    if let c = coresDisplay, c > 0 {
                        Hairline()
                        let coreStr = threadsDisplay.map { "\(c) (\($0) threads)" } ?? "\(c)"
                        infoRow(label: localizer.t.beszelCores, value: coreStr)
                    }
                    if uptimeSeconds > 0 {
                        Hairline()
                        infoRow(label: localizer.t.beszelUptime, value: formatUptimeHours(uptimeSeconds))
                    }
                    if let mem = memoryBytes, mem > 0 {
                        Hairline()
                        infoRow(label: localizer.t.beszelMemory, value: BeszelFormatters.formatBytes(Double(mem)))
                    } else if let memGb = memoryGbFallback, memGb > 0 {
                        Hairline()
                        infoRow(label: localizer.t.beszelMemory, value: BeszelFormatters.formatGB(memGb))
                    }
                    if let arch = archDisplay, !arch.isEmpty {
                        Hairline()
                        infoRow(label: localizer.t.beszelArch, value: arch)
                    }
                    if systemDetails?.podman == true {
                        Hairline()
                        infoRow(label: localizer.t.beszelPodman, value: "true")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
        }
        .panelSurface()
    }



    // MARK: - Resources Section

    @ViewBuilder
    private func resourcesSection(system: BeszelSystem, info: BeszelSystemInfo) -> some View {
        let historyStats = sortedHistoryStats
        let cpuHistory = historyStats.map(\.cpuValue)
        let memHistoryPercent = historyStats.map(\.mpValue)
        let memHistoryUsed = historyStats.compactMap(\.memoryUsedGb)

        VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
            BeszelSectionHeader(title: localizer.t.beszelResources)

            Button { showCpuDetail = true } label: {
                ResourceCard(
                    icon: "cpu",
                    title: localizer.t.beszelCpu,
                    percent: info.cpuValue,
                    history: cpuHistory.count > 3 ? cpuHistory : nil,
                    accent: beszelColor
                )
            }
            .buttonStyle(.plain)

            Button { expandedResource = .memory } label: {
                ResourceCard(
                    icon: "memorychip",
                    title: localizer.t.beszelRam,
                    percent: info.mpValue,
                    history: memHistoryUsed.count > 2 ? memHistoryUsed : (memHistoryPercent.count > 3 ? memHistoryPercent : nil),
                    accent: beszelColor,
                    detail: latestStats?.memoryUsedGb.flatMap { used in
                        latestStats?.memoryTotalGb.map { total in
                            "\(BeszelFormatters.formatGB(used)) / \(BeszelFormatters.formatGB(total))"
                        }
                    }
                )
            }
            .buttonStyle(.plain)

            let diskItems = buildDiskItems(info: info)
            if !diskItems.isEmpty {
                DiskResourceCard(
                    dp: info.dpValue,
                    items: diskItems,
                    accent: beszelColor,
                    localizer: localizer,
                    onDiskFsClick: { fs in
                        expandedDiskFs = fs
                    }
                )
            }
        }
    }


    // MARK: - Containers Link

    private var containersLink: some View {
        NavigationLink(destination: BeszelContainersView(instanceId: instanceId, systemId: systemId, records: records)) {
            NavigationRow(icon: "shippingbox", title: localizer.t.beszelContainers, tint: beszelColor).padding(.horizontal, AppTheme.padding).padding(.vertical, 4).panelSurface()
        }
        .buttonStyle(.plain)
    }

    private func infoRow(label: String, value: String) -> some View {
        KeyValueRow(label: label, value: value)
    }

    private func firstNonEmpty(_ primary: String?, _ fallback: String?) -> String? {
        if let p = primary, !p.isEmpty { return p }
        if let f = fallback, !f.isEmpty { return f }
        return nil
    }

    // MARK: - Fetch

    @MainActor
    private func fetchAll() async {
        do {
            guard let client = await servicesStore.beszelClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            let s = try await client.getSystem(id: systemId)
            system = s
        } catch {
            if system == nil {
                fetchError = error.localizedDescription
                showFetchError = true
            }
        }

        guard let client = await servicesStore.beszelClient(instanceId: instanceId) else {
            isLoading = false
            return
        }

        // Non-critical fetches in parallel
        async let recordsResult = client.getSystemRecords(systemId: systemId, limit: 60)
        async let detailsResult = client.getSystemDetails(systemId: systemId)
        async let smartResult = client.getSmartDevices(systemId: systemId)

        if let r = try? await recordsResult { self.records = r.items }
        if let d = try? await detailsResult { self.systemDetails = d }

        do {
            let s = try await smartResult
            self.smartDevices = s
        } catch {
            print("Beszel: Failed to fetch SMART devices for \(systemId): \(error)")
        }

        isLoading = false
    }
}

// MARK: - Resource Card

private struct ResourceCard: View {
    let icon: String
    let title: String
    let percent: Double
    let history: [Double]?
    let accent: Color
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.innerPadding) {
            HStack(spacing: AppTheme.innerPadding) {
                IconTile(icon: icon, tint: accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                    if let detail {
                        Text(detail)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(Formatters.formatPercent(percent))
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.loadColor(percent, normal: AppTheme.text))
                    .contentTransition(.numericText())
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
            Meter(percent: percent, fill: AppTheme.loadColor(percent, normal: accent), height: 8)
            if let history, history.count > 3 {
                MiniLineGraph(data: history, color: accent, height: 40)
            }
        }
        .padding(AppTheme.padding)
        .panelSurface()
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Disk Resource Card (root + external)

private struct DiskResourceCard: View {
    let dp: Double
    let items: [DiskFsUsage]
    let accent: Color
    let localizer: Localizer
    let onDiskFsClick: (DiskFsUsage) -> Void

    var body: some View {
        let totalUsed = max(items.reduce(0.0) { $0 + $1.usedGb }, 0)
        let totalCapacity = max(items.reduce(0.0) { $0 + $1.totalGb }, 0)
        let overallPercent = totalCapacity > 0 ? min(totalUsed / totalCapacity * 100, 100) : min(max(dp, 0), 100)

        HomelabPanel(title: localizer.t.beszelDisk, icon: "internaldrive", accent: accent) {
            CapacityFigures(
                used: BeszelFormatters.formatGB(totalUsed),
                total: BeszelFormatters.formatGB(totalCapacity),
                percent: overallPercent,
                accent: accent
            )
            PanelRows(items) { fs in
                Button {
                    onDiskFsClick(fs)
                } label: {
                    HStack(spacing: AppTheme.innerPadding) {
                        MeterRow(
                            label: fs.label,
                            percent: fs.percent,
                            detail: "\(BeszelFormatters.formatGB(fs.usedGb)) / \(BeszelFormatters.formatGB(fs.totalGb))",
                            accent: accent,
                            capacity: true
                        )
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.textMuted)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, AppTheme.tileSpacing)
                    .frame(minHeight: AppTheme.minTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Network Card

extension BeszelSystemDetail {
    // MARK: - Private formatters

    private func formatBeszelSize(_ val: Double, compact: Bool = false) -> String {
        if val == 0 { return "0" }

        // Fallback per valori già in bytes (es. traffico o vecchie API)
        if val > 10000 {
            let formatted = Formatters.formatBytes(val)
            return compact ? formatted.replacingOccurrences(of: "B", with: "").replacingOccurrences(of: " ", with: "") : formatted
        }

        if val < 0.01 { return compact ? "<0.01" : "< 0.01 \(localizer.t.unitGB)" }
        if val < 1 {
            let mb = String(format: "%.0f", val * 1024)
            return compact ? mb : "\(mb) \(localizer.t.unitMB)"
        }
        let gb = String(format: "%.1f", val)
        return compact ? gb : "\(gb) \(localizer.t.unitGB)"
    }

    private func formatNetRate(_ val: Double) -> String {
        if val == 0 { return "0 B/s" }
        return "\(Formatters.formatBytes(val))/s"
    }

    private func formatUptimeHours(_ seconds: Double) -> String {
        let days = Int(seconds / 86400)
        let hours = Int(seconds.truncatingRemainder(dividingBy: 86400) / 3600)
        if days > 0 { return "\(days)\(localizer.t.unitDays) \(hours)\(localizer.t.unitHours)" }
        let minutes = Int(seconds.truncatingRemainder(dividingBy: 3600) / 60)
        if hours > 0 { return "\(hours)\(localizer.t.unitHours) \(minutes)\(localizer.t.unitMinutes)" }
        return "\(minutes)\(localizer.t.unitMinutes)"
    }
}
