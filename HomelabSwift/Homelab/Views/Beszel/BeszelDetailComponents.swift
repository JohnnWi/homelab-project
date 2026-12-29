import SwiftUI

private let beszelColor = ServiceType.beszel.colors.primary

// MARK: - Extra Metrics Section

struct ExtraMetricsSection: View {
    let stats: BeszelRecordStats
    let localizer: Localizer
    @Binding var expandedMetric: ExtraMetricType?

    var body: some View {
        let chips = availableChips
        let swap = swapInfo
        if !chips.isEmpty || swap != nil {
            VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
                BeszelSectionHeader(title: localizer.t.beszelExtraMetrics)
                if let swap {
                    Button { expandedMetric = .swap } label: {
                        SwapUsageCard(used: swap.used, total: swap.total, percent: swap.percent, localizer: localizer)
                    }
                    .buttonStyle(.plain)
                }
                if !chips.isEmpty {
                    LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                        ForEach(chips, id: \.type) { chip in
                            Button { expandedMetric = chip.type } label: {
                                ExtraMetricChip(
                                    icon: chip.icon,
                                    label: chip.label,
                                    value: chip.value,
                                    detail: chip.detail,
                                    color: chip.color
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private struct ChipData {
        let type: ExtraMetricType
        let icon: String
        let label: String
        let value: String
        var detail: String? = nil
        var color: Color = beszelColor
    }

    private struct SwapUsageInfo {
        let used: Double
        let total: Double
        let percent: Double
    }

    private var swapInfo: SwapUsageInfo? {
        guard let swapTotal = stats.swapTotalGb, swapTotal > 0 else { return nil }
        let used = stats.swapUsedGb ?? 0
        let pct = max(0, min((used / swapTotal) * 100, 100))
        return SwapUsageInfo(used: used, total: swapTotal, percent: pct)
    }

    private var availableChips: [ChipData] {
        var result: [ChipData] = []

        if let temp = stats.maxTempCelsius {
            result.append(ChipData(
                type: .temperature,
                icon: "thermometer.medium",
                label: localizer.t.beszelTemperature,
                value: "\(Int(temp))°C",
                color: temp > 80 ? AppTheme.danger : temp > 60 ? AppTheme.warning : beszelColor
            ))
        }

        if !stats.loadAvgValues.isEmpty {
            let la1 = stats.loadAvgValues[0]
            result.append(ChipData(
                type: .load,
                icon: "gauge.medium",
                label: localizer.t.beszelLoadAverage,
                value: String(format: "%.2f", la1),
                color: la1 > 4 ? AppTheme.danger : la1 > 2 ? AppTheme.warning : beszelColor
            ))
        }

        if stats.bandwidthUpBytesPerSec != nil || stats.bandwidthDownBytesPerSec != nil {
            let up = stats.bandwidthUpBytesPerSec ?? 0
            let down = stats.bandwidthDownBytesPerSec ?? 0
            result.append(ChipData(
                type: .network,
                icon: "network",
                label: "\(localizer.t.beszelNetworkTraffic) · \(localizer.t.beszelDownload)",
                value: BeszelFormatters.formatBytesRate(down),
                detail: "\(localizer.t.beszelUpload): \(BeszelFormatters.formatBytesRate(up))"
            ))
        }

        if stats.diskReadBytesPerSec != nil {
            let r = stats.diskReadBytesPerSec ?? 0
            let w = stats.diskWriteBytesPerSec ?? 0
            result.append(ChipData(
                type: .diskIO,
                icon: "internaldrive",
                label: "\(localizer.t.beszelDiskIO) · \(localizer.t.beszelRead)",
                value: BeszelFormatters.formatBytesRate(r),
                detail: "\(localizer.t.beszelWrite): \(BeszelFormatters.formatBytesRate(w))"
            ))
        }

        if let level = stats.batteryLevel {
            result.append(ChipData(
                type: .battery,
                icon: level < 20 ? "battery.25percent" : "battery.100percent",
                label: localizer.t.beszelBattery,
                value: Formatters.formatPercent(Double(level)),
                color: level < 20 ? AppTheme.danger : level < 50 ? AppTheme.warning : beszelColor
            ))
        }

        return result
    }
}

private struct SwapUsageCard: View {
    let used: Double
    let total: Double
    let percent: Double
    let localizer: Localizer

    var body: some View {
        HomelabPanel(title: localizer.t.beszelSwap, icon: "arrow.triangle.2.circlepath", accent: beszelColor) {
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)
                .accessibilityHidden(true)
        } content: {
            CapacityFigures(
                used: BeszelFormatters.formatGB(used),
                total: BeszelFormatters.formatGB(total),
                percent: percent,
                accent: beszelColor
            )
        }
    }
}

// MARK: - GPU Metrics Section

struct GpuMetricsSection: View {
    let stats: BeszelRecordStats
    let localizer: Localizer
    @Binding var expandedGpuMetric: GpuMetricType?

    var body: some View {
        let entries = stats.gpuEntries
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
                BeszelSectionHeader(title: localizer.t.beszelGpu)
                ForEach(entries, id: \.key) { entry in
                    gpuCard(gpuKey: entry.key, gpu: entry.gpu)
                }
            }
        }
    }

    private func gpuCard(gpuKey: String, gpu: BeszelGpuEntry) -> some View {
        HomelabPanel(title: gpu.n, icon: "cpu", accent: beszelColor) {
            if let usage = gpu.u {
                metricRow(
                    icon: "gauge.medium",
                    label: localizer.t.beszelGpuUsage,
                    value: Formatters.formatPercent(usage),
                    progress: usage,
                    metric: .usage(gpuKey: gpuKey)
                )
            }
            if let power = gpu.p {
                if gpu.u != nil { Hairline() }
                metricRow(
                    icon: "bolt",
                    label: localizer.t.beszelGpuPower,
                    value: String(format: "%.0f W", power),
                    progress: nil,
                    metric: .power(gpuKey: gpuKey)
                )
            }
            if let vramPct = gpu.memUsagePercent {
                if gpu.u != nil || gpu.p != nil { Hairline() }
                metricRow(
                    icon: "memorychip",
                    label: localizer.t.beszelGpuVram,
                    value: String(format: "%.0f / %.0f MB (%@)", gpu.memUsedMb, gpu.memTotalMb, Formatters.formatPercent(vramPct)),
                    progress: vramPct,
                    metric: .vram(gpuKey: gpuKey)
                )
            }
        }
    }

    private func metricRow(icon: String, label: String, value: String, progress: Double?, metric: GpuMetricType) -> some View {
        Button { expandedGpuMetric = metric } label: {
            VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
                HStack(spacing: AppTheme.tileSpacing) {
                    Image(systemName: icon)
                        .font(.subheadline)
                        .foregroundStyle(beszelColor)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text(label)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                    Spacer(minLength: AppTheme.tileSpacing)
                    Text(value)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppTheme.text)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                        .accessibilityHidden(true)
                }
                if let progress {
                    Meter(percent: progress, fill: AppTheme.loadColor(progress, normal: beszelColor))
                }
            }
            .frame(minHeight: AppTheme.minTarget)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - S.M.A.R.T. Devices Section

struct SmartDevicesSection: View {
    let devices: [BeszelSmartDevice]
    let localizer: Localizer
    @Binding var expandedDevice: BeszelSmartDevice?

    var body: some View {
        if !devices.isEmpty {
            HomelabPanel(title: localizer.t.beszelSmartDevices, icon: "internaldrive", accent: beszelColor) {
                HeaderCount(value: devices.count)
            } content: {
                PanelRows(devices) { device in
                    Button { expandedDevice = device } label: {
                        PanelRow(title: device.device, detail: device.model, detailLines: 1) {
                            StatusMark(tone: tone(device.status), label: label(device.status))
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
    }

    private func tone(_ status: String) -> StatusTone {
        switch status.uppercased() {
        case "PASSED": return .ok
        case "FAILED", "FAILING": return .error
        default: return .unknown
        }
    }

    private func label(_ status: String) -> String {
        switch tone(status) {
        case .ok: return localizer.t.beszelPassed
        case .error: return localizer.t.beszelFailing
        default: return status
        }
    }
}

// MARK: - Docker Metrics Section

struct DockerMetricsSection: View {
    let summary: DockerMetricSummary
    let localizer: Localizer
    let hasNetwork: Bool
    let onCpuClick: () -> Void
    let onMemoryClick: () -> Void
    let onNetworkClick: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
            BeszelSectionHeader(title: localizer.t.beszelDocker)
            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                miniStat(
                    icon: "cpu",
                    label: localizer.t.beszelDockerCpuUsage,
                    value: Formatters.formatPercent(summary.cpuPercent),
                    onTap: onCpuClick
                )
                miniStat(
                    icon: "memorychip",
                    label: localizer.t.beszelDockerMemoryUsage,
                    value: BeszelFormatters.formatMB(summary.memoryUsedMb),
                    onTap: onMemoryClick
                )
            }
            if hasNetwork, let up = summary.uploadRate, let down = summary.downloadRate {
                miniStat(
                    icon: "arrow.up.arrow.down",
                    label: localizer.t.beszelDockerNetworkIO,
                    value: "↑ \(BeszelFormatters.formatBytesRate(up)) · ↓ \(BeszelFormatters.formatBytesRate(down))",
                    onTap: onNetworkClick
                )
            }
        }
    }

    private func miniStat(icon: String, label: String, value: String, onTap: @escaping () -> Void) -> some View {
        Button(action: onTap) {
            MetricTile(label: label, value: value, icon: icon, tint: beszelColor)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Per-Core CPU Section

struct PerCoreCpuSection: View {
    let cores: [Double]
    let localizer: Localizer

    var body: some View {
        if !cores.isEmpty {
            let average = cores.reduce(0, +) / Double(cores.count)
            let peak = cores.max() ?? 0

            HomelabPanel(title: localizer.t.beszelPerCoreCpu, icon: "cpu", accent: beszelColor) {
                Text(String(format: localizer.t.beszelPerCoreSummary, cores.count, Formatters.formatPercent(average), Formatters.formatPercent(peak)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppTheme.tileSpacing) {
                        ForEach(Array(cores.enumerated()), id: \.offset) { index, usage in
                            coreColumn(index: index, usage: usage)
                        }
                    }
                }
            }
        }
    }

    private func coreColumn(index: Int, usage: Double) -> some View {
        VStack(spacing: 6) {
            Text(Formatters.formatPercent(usage))
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppTheme.text)
            RoundedRectangle(cornerRadius: AppTheme.markRadius, style: .continuous).fill(AppTheme.track).frame(width: 20, height: 56).overlay(alignment: .bottom) {
                RoundedRectangle(cornerRadius: AppTheme.markRadius, style: .continuous)
                    .fill(AppTheme.loadColor(usage, normal: beszelColor))
                    .frame(height: max(2, CGFloat(min(max(usage, 0), 100)) / 100 * 56))
            }
            Text(String(format: localizer.t.beszelCpuCoreLabel, index + 1))
                .font(.caption2)
                .foregroundStyle(AppTheme.textMuted)
        }
        .frame(minWidth: 36)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Shared Components

struct ExtraMetricChip: View {
    let icon: String
    let label: String
    let value: String
    var detail: String? = nil
    var color: Color = ServiceType.beszel.colors.primary

    var body: some View {
        MetricTile(label: label, value: value, detail: detail, icon: icon, tint: color)
    }
}

struct BeszelSectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .sectionLabel()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, AppTheme.tileSpacing)
    }
}

// MARK: - Formatters

enum BeszelFormatters {
    static func formatMB(_ val: Double) -> String {
        if val >= 1024 { return String(format: "%.1f GB", val / 1024) }
        return String(format: "%.0f MB", val)
    }

    static func formatGB(_ val: Double) -> String {
        if val >= 1024 { return String(format: "%.1f TB", val / 1024) }
        if val < 1 { return String(format: "%.0f MB", val * 1024) }
        return String(format: "%.1f GB", val)
    }

    static func formatBytes(_ bytes: Double) -> String {
        if bytes < 1024 { return String(format: "%.0f B", bytes) }
        if bytes < 1024 * 1024 { return String(format: "%.1f KB", bytes / 1024) }
        if bytes < 1024 * 1024 * 1024 { return String(format: "%.1f MB", bytes / (1024 * 1024)) }
        return String(format: "%.2f GB", bytes / (1024 * 1024 * 1024))
    }

    static func formatBytesRate(_ bytesPerSec: Double) -> String {
        "\(formatBytes(bytesPerSec))/s"
    }

    static func formatUptime(_ seconds: Double) -> String {
        let days = Int(seconds / 86400)
        let hours = Int(seconds.truncatingRemainder(dividingBy: 86400) / 3600)
        let minutes = Int(seconds.truncatingRemainder(dividingBy: 3600) / 60)
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
}
