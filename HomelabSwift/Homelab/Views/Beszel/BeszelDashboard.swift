import SwiftUI

// Maps to app/beszel/index.tsx — system list with overview + metrics

struct BeszelDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var systems: [BeszelSystem] = []
    @State private var state: LoadableState<Void> = .idle

    private let beszelColor = ServiceType.beszel.colors.primary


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
        .task(id: selectedInstanceId) {
            await fetchSystems()
            // Auto-refresh every 60s while the screen is visible (task is
            // cancelled when the view disappears).
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if Task.isCancelled { break }
                await refreshSystems()
            }
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .beszel)
        systems = []
    }

    // MARK: - Overview Card

    private var overviewCard: some View {
        let offlineCount = systems.filter(\.isOffline).count
        return InstancesSummary(
            label: localizer.t.beszelSystems,
            tones: systems.map { system in
                switch system.systemStatus {
                case .up: .ok
                case .down: .error
                case .paused, .pending, .unknown: .unknown
                }
            },
            okLabel: localizer.t.beszelUp,
            problems: offlineCount > 0
                ? [(.error, "\(offlineCount) \(localizer.t.beszelDown)")]
                : []
        )
    }

    // MARK: - Empty State

    private var emptyState: some View {
        StateMessage(icon: "server.rack", title: localizer.t.beszelNoSystems)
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

    /// Silent periodic refresh: on failure the last good data stays on screen.
    private func refreshSystems() async {
        guard let client = await servicesStore.beszelClient(instanceId: selectedInstanceId) else { return }
        if let response = try? await client.getSystems() {
            systems = response.items
            state = .loaded(())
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
    let t: Translations

    private var info: BeszelSystemInfo { system.info ?? .empty }
    private var isUp: Bool { system.isOnline }

    private var statusTone: StatusTone {
        switch system.systemStatus {
        case .up: .ok
        case .down: .error
        case .paused, .pending, .unknown: .unknown
        }
    }

    private var statusLabel: String {
        switch system.systemStatus {
        case .up: t.beszelUp
        case .down: t.beszelDown
        case .paused: t.beszelPaused
        case .pending: t.beszelPending
        case .unknown: system.status
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.innerPadding) {
            PanelRow(
                title: system.name,
                detail: system.port.map { "\(system.host):\($0)" } ?? system.host,
                detailLines: 1
            ) {
                if isUp {
                    Label(formatUptimeHours(info.uValue), systemImage: "clock")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
                StatusMark(tone: statusTone, label: statusLabel)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
            if isUp {
                MeterRow(label: t.beszelCpu, percent: info.cpuValue, icon: "cpu", accent: beszelColor)
                MeterRow(label: t.beszelRam, percent: info.mpValue, icon: "memorychip", accent: beszelColor)
                MeterRow(label: t.beszelDisk, percent: info.dpValue, icon: "internaldrive", accent: beszelColor, capacity: true)
                if let externalMax = info.efs?.compactMap({ $0.value ?? nil }).max(), externalMax > 0 {
                    MeterRow(
                        label: t.beszelExternalFilesystems,
                        percent: externalMax,
                        icon: "externaldrive",
                        accent: beszelColor,
                        capacity: true
                    )
                }
            }
        }
        .padding(AppTheme.padding)
        .panelSurface(highlight: isUp ? nil : AppTheme.danger.opacity(0.45))
    }
}

// MARK: - Metric Bar

// MARK: - Info Chip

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
