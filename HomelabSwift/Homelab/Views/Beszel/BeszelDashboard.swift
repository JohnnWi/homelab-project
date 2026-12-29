import SwiftUI

// Maps to app/beszel/index.tsx — system list with overview + metrics

struct BeszelDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var systems: [BeszelSystem] = []
    @State private var state: LoadableState<Void> = .idle

    private let beszelColor = Color(hex: "#0EA5E9")
    private let memoryColor = Color(hex: "#8B5CF6")

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .beszel,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchSystems
        ) {

            overviewCard

            if systems.isEmpty && !state.isLoading {
                emptyState
            } else {
                ForEach(systems) { system in
                    NavigationLink(value: BeszelSystemRoute(instanceId: selectedInstanceId, systemId: system.id)) {
                        SystemCard(
                            system: system,
                            beszelColor: beszelColor,
                            memoryColor: memoryColor,
                            t: localizer.translations
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle(localizer.t.serviceBeszel)
        .navigationDestination(for: BeszelSystemRoute.self) { route in
            BeszelSystemDetail(instanceId: route.instanceId, systemId: route.systemId)
        }
        .task(id: selectedInstanceId) { await fetchSystems() }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .beszel)
        systems = []
    }

    // MARK: - Overview Card

    private var overviewCard: some View {
        let onlineCount = systems.filter(\.isOnline).count

        return HStack(spacing: 14) {
            IconTile(icon: "server.rack", tint: beszelColor, size: 48)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(localizer.t.beszelSystems)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                Text("\(systems.count)")
                    .font(.title2.weight(.semibold).monospacedDigit())
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 5) {
                    Circle().fill(AppTheme.running).frame(width: 7, height: 7)
                    Text("\(onlineCount) \(localizer.t.beszelUp)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.running)
                }
                HStack(spacing: 5) {
                    Circle().fill(AppTheme.danger).frame(width: 7, height: 7)
                    Text("\(systems.count - onlineCount) \(localizer.t.beszelDown)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.danger)
                }
            }
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "server.rack")
                .font(.system(size: 48))
                .foregroundStyle(AppTheme.textMuted)
                .accessibilityHidden(true)
            Text(localizer.t.beszelNoSystems)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    // MARK: - Fetch

    private func fetchSystems() async {
        state = .loading
        do {
            guard let client = await servicesStore.beszelClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }
            let response = try await client.getSystems()
            systems = response.items
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}

private struct BeszelSystemRoute: Hashable {
    let instanceId: UUID
    let systemId: String
}

// MARK: - System Card

private struct SystemCard: View {
    let system: BeszelSystem
    let beszelColor: Color
    let memoryColor: Color
    let t: Translations

    private var info: BeszelSystemInfo { system.info ?? .empty }
    private var isUp: Bool { system.isOnline }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(isUp ? AppTheme.running : AppTheme.danger)
                        .frame(width: 10, height: 10)
                    Text(system.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                }

                Spacer()

                HStack(spacing: 6) {
                    statusBadge
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            .padding(.bottom, 14)

            if isUp {
                let externalMax = info.efs?.compactMap { $0.value ?? nil }.max()

                // Metrics: CPU, Memory, Disk
                VStack(spacing: 12) {
                    MetricBar(
                        icon: "cpu",
                        iconColor: beszelColor,
                        label: t.beszelCpu,
                        value: info.cpuValue,
                        barColor: beszelColor
                    )
                    MetricBar(
                        icon: "memorychip",
                        iconColor: memoryColor,
                        label: t.beszelRam,
                        value: info.mpValue,
                        barColor: memoryColor
                    )
                    MetricBar(
                        icon: "internaldrive",
                        iconColor: AppTheme.warning,
                        label: t.beszelDisk,
                        value: info.dpValue,
                        barColor: AppTheme.warning
                    )
                    if let externalMax, externalMax > 0 {
                        MetricBar(
                            icon: "externaldrive",
                            iconColor: AppTheme.warning,
                            label: t.beszelExternalFilesystems,
                            value: externalMax,
                            barColor: AppTheme.warning.opacity(0.85)
                        )
                    }
                }
                .padding(.bottom, 14)

                // Footer: uptime
                HStack(spacing: 16) {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                        Text(formatUptimeHours(info.uValue))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    Spacer()
                }
                .padding(.top, 12)
                .overlay(alignment: .top) {
                    Divider()
                }
                .padding(.bottom, 8)
            }

            // Host
            if let port = system.port {
                Text("\(system.host):\(port)")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)
            } else {
                Text(system.host)
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    @ViewBuilder
    private var statusBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: isUp ? "wifi" : "wifi.slash")
                .font(.caption2)
            Text(isUp ? t.beszelUp : t.beszelDown)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(isUp ? AppTheme.running : AppTheme.danger)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            (isUp ? AppTheme.running : AppTheme.danger).opacity(0.1),
            in: RoundedRectangle(cornerRadius: AppTheme.smallRadius, style: .continuous)
        )
    }
}

// MARK: - Metric Bar

private struct MetricBar: View {
    let icon: String
    let iconColor: Color
    let label: String
    let value: Double
    let barColor: Color

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(iconColor)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                Spacer()
                Text(Formatters.formatPercent(value))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: AppTheme.markRadius, style: .continuous)
                        .fill(.white.opacity(0.1))
                        .frame(height: 6)
                    RoundedRectangle(cornerRadius: AppTheme.markRadius, style: .continuous)
                        .fill(barColor.gradient)
                        .frame(width: geo.size.width * CGFloat(min(value, 100)) / 100, height: 6)
                        .animation(AppTheme.motion, value: value)
                }
            }
            .frame(height: 6)
        }
    }
}

// MARK: - Info Chip

private struct InfoChip: View {
    let icon: String
    let iconColor: Color
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(iconColor)
            Text(text)
                .font(.caption2.weight(.medium))
                .foregroundStyle(AppTheme.textMuted)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(AppTheme.surfaceHigh, in: RoundedRectangle(cornerRadius: AppTheme.chipRadius, style: .continuous))
    }
}

// MARK: - Formatters

private func formatBeszelSize(_ val: Double, compact: Bool = false) -> String {
    if val == 0 { return "0" }
    
    // Fallback per valori già in bytes (es. traffico o vecchie API)
    if val > 10000 {
        let formatted = Formatters.formatBytes(val)
        return compact ? formatted.replacingOccurrences(of: "B", with: "").replacingOccurrences(of: " ", with: "") : formatted
    }
    
    if val < 0.01 { return compact ? "<0.01" : "< 0.01 GB" }
    if val < 1 {
        let mb = String(format: "%.0f", val * 1024)
        return compact ? mb : "\(mb) MB"
    }
    let gb = String(format: "%.1f", val)
    return compact ? gb : "\(gb) GB"
}

private func formatNetRate(_ val: Double) -> String {
    if val == 0 { return "0 B/s" }
    return "\(Formatters.formatBytes(val))/s"
}

private func formatUptimeHours(_ seconds: Double) -> String {
    let days = Int(seconds / 86400)
    let hours = Int(seconds.truncatingRemainder(dividingBy: 86400) / 3600)
    if days > 0 { return "\(days)d \(hours)h" }
    let minutes = Int(seconds.truncatingRemainder(dividingBy: 3600) / 60)
    if hours > 0 { return "\(hours)h \(minutes)m" }
    return "\(minutes)m"
}
