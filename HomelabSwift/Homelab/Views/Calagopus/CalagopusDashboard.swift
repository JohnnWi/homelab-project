import SwiftUI

private struct CalagopusServerRow: Identifiable, Hashable {
    let server: CalagopusServer
    let resources: CalagopusResources?

    var id: String { server.uuidShort }

    var effectiveState: String? { resources?.state ?? server.status }
    var isRunning: Bool { effectiveState == "running" }
    var isStarting: Bool { effectiveState == "starting" }
    var isStopping: Bool { effectiveState == "stopping" }
}

private struct CalagopusDashboardData: Equatable {
    let rows: [CalagopusServerRow]

    var runningCount: Int { rows.filter(\.isRunning).count }
}

struct CalagopusDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var dashboard: CalagopusDashboardData?
    @State private var state: LoadableState<Void> = .idle
    @State private var actionServerId: String?
    @State private var actionErrorMessage: String?

    private let accentColor = ServiceType.calagopus.colors.primary
    private let actionGrid = [GridItem(.adaptive(minimum: 72), spacing: AppTheme.tileSpacing)]

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .calagopus,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {

            if let dashboard {
                overviewSection(dashboard)

                if dashboard.rows.isEmpty {
                    StateMessage(icon: "server.rack", title: localizer.t.calagopusNoServers)
                } else {
                    ForEach(dashboard.rows) { row in
                        serverCard(row)
                    }
                }
            }
        }
        .navigationTitle(ServiceType.calagopus.displayName)
        .task(id: selectedInstanceId) {
            await fetchDashboard()
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .calagopus)
        dashboard = nil
    }

    // MARK: - Overview

    private func overviewSection(_ dashboard: CalagopusDashboardData) -> some View {
        LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
            metricCard(
                title: localizer.t.calagopusRunningServers,
                value: "\(dashboard.runningCount)/\(dashboard.rows.count)",
                icon: "server.rack",
                tint: accentColor
            )
            metricCard(
                title: localizer.t.calagopusTotalServers,
                value: "\(dashboard.rows.count)",
                icon: "square.stack.3d.up",
                tint: accentColor
            )
        }
    }

    private func metricCard(title: String, value: String, icon: String, tint: Color) -> some View {
        MetricTile(label: title, value: value, icon: icon, tint: tint)
    }

    // MARK: - Server Card

    private func serverCard(_ row: CalagopusServerRow) -> some View {
        let isTransient = row.isStarting || row.isStopping
        let isActionRunning = actionServerId == row.server.uuidShort
        let actionsEnabled = !isActionRunning && !isTransient && !row.server.isSuspended
        return HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(spacing: AppTheme.innerPadding) {
                IconTile(icon: "server.rack", tint: accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.server.name)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                    Text(row.server.nodeName)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isActionRunning {
                    ProgressView().controlSize(.small)
                }
                StatusMark(tone: statusTone(for: row), label: statusText(for: row))
            }

            if let description = row.server.description, !description.isEmpty {
                Text(description)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(2)
            }

            resourceRows(row.resources)

            LazyVGrid(columns: actionGrid, spacing: AppTheme.tileSpacing) {
                actionButton(title: localizer.t.actionStart, icon: "play.fill", enabled: actionsEnabled && !row.isRunning) {
                    await performPower(.start, uuidShort: row.server.uuidShort)
                }
                actionButton(title: localizer.t.actionStop, icon: "stop.fill", enabled: actionsEnabled && row.isRunning) {
                    await performPower(.stop, uuidShort: row.server.uuidShort)
                }
                actionButton(title: localizer.t.actionRestart, icon: "arrow.clockwise", enabled: actionsEnabled && row.isRunning) {
                    await performPower(.restart, uuidShort: row.server.uuidShort)
                }
                actionButton(title: localizer.t.actionKill, icon: "exclamationmark.octagon", enabled: actionsEnabled && row.isRunning, destructive: true) {
                    await performPower(.kill, uuidShort: row.server.uuidShort)
                }
            }
        }
    }

    /// Plain values, no meter: the panel reports usage without the limits of the server.
    private func resourceRows(_ resources: CalagopusResources?) -> some View {
        VStack(spacing: 0) {
            KeyValueRow(label: localizer.t.calagopusCPU, value: resources.map { String(format: "%.1f%%", $0.cpuAbsolute) } ?? "—")
            KeyValueRow(label: localizer.t.calagopusRAM, value: resources.map { formatBytes($0.memoryBytes) } ?? "—")
            KeyValueRow(label: localizer.t.calagopusDisk, value: resources.map { formatBytes($0.diskBytes) } ?? "—")
            KeyValueRow(label: localizer.t.calagopusUptime, value: resources.map { formatUptime($0.uptime) } ?? "—")
        }
    }

    private func actionButton(
        title: String,
        icon: String,
        enabled: Bool,
        destructive: Bool = false,
        action: @escaping () async -> Void
    ) -> some View {
        ActionTile(icon: icon, label: title, tint: destructive ? AppTheme.danger : accentColor) {
            HapticManager.light()
            Task { await action() }
        }
        .disabled(!enabled)
    }

    // MARK: - Status helpers

    private func statusText(for row: CalagopusServerRow) -> String {
        if row.server.isSuspended { return localizer.t.calagopusStatusSuspended }
        guard let state = row.effectiveState else { return localizer.t.calagopusStatusOffline }
        switch state {
        case "running":  return localizer.t.calagopusStatusRunning
        case "starting": return localizer.t.calagopusStatusStarting
        case "stopping": return localizer.t.calagopusStatusStopping
        default:         return localizer.t.calagopusStatusOffline
        }
    }

    private func statusTone(for row: CalagopusServerRow) -> StatusTone {
        if row.server.isSuspended { return .error }
        switch row.resources?.state {
        case "running":              return .ok
        case "starting", "stopping": return .warning
        default:                     return .unknown
        }
    }

    // MARK: - Format helpers

    private func formatBytes(_ bytes: Int) -> String {
        let mb = Double(bytes) / 1_048_576
        if mb >= 1024 {
            return String(format: "%.1f GB", mb / 1024)
        }
        return String(format: "%.0f MB", mb)
    }

    private func formatUptime(_ ms: Int) -> String {
        let seconds = ms / 1000
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

    // MARK: - Data fetching

    private func fetchDashboard() async {
        do {
            if dashboard == nil {
                state = .loading
            }

            guard let client = await servicesStore.calagopusClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }

            let servers = try await client.getServers()
            var rows: [CalagopusServerRow] = []

            for chunk in servers.chunked(into: 4) {
                let chunkRows = await withTaskGroup(of: CalagopusServerRow.self) { group in
                    for server in chunk {
                        group.addTask {
                            let resources = try? await client.getServerResources(uuidShort: server.uuidShort)
                            return CalagopusServerRow(server: server, resources: resources)
                        }
                    }
                    var collected: [CalagopusServerRow] = []
                    for await row in group {
                        collected.append(row)
                    }
                    return collected
                }
                rows.append(contentsOf: chunkRows)
            }

            withAnimation(AppTheme.motion) {
                dashboard = CalagopusDashboardData(rows: rows.sorted { $0.server.name < $1.server.name })
                state = .loaded(())
            }
        } catch let apiError as APIError {
            if dashboard == nil {
                state = .error(apiError)
            }
        } catch {
            if dashboard == nil {
                state = .error(.custom(error.localizedDescription))
            }
        }
    }

    // MARK: - Power actions

    private func performPower(_ signal: CalagopusPowerSignal, uuidShort: String) async {
        do {
            actionServerId = uuidShort
            actionErrorMessage = nil
            guard let client = await servicesStore.calagopusClient(instanceId: selectedInstanceId) else { return }
            try await client.sendPowerSignal(uuidShort: uuidShort, signal: signal)
            HapticManager.success()
            await syncServerAfterAction(uuidShort: uuidShort, signal: signal)
        } catch {
            HapticManager.error()
            actionErrorMessage = error.localizedDescription
        }
        actionServerId = nil
    }

    private func syncServerAfterAction(uuidShort: String, signal: CalagopusPowerSignal) async {
        let attempts = signal == .kill ? 3 : 6
        for attempt in 0..<attempts {
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
            guard let client = await servicesStore.calagopusClient(instanceId: selectedInstanceId) else { return }
            guard let resources = try? await client.getServerResources(uuidShort: uuidShort) else { continue }
            updateRow(uuidShort: uuidShort, resources: resources)
        }
    }

    private func updateRow(uuidShort: String, resources: CalagopusResources) {
        guard let dashboard else { return }
        let rows = dashboard.rows.map { row in
            if row.server.uuidShort == uuidShort {
                return CalagopusServerRow(server: row.server, resources: resources)
            }
            return row
        }
        self.dashboard = CalagopusDashboardData(rows: rows)
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [self] }
        return stride(from: 0, to: count, by: size).map { index in
            Array(self[index ..< Swift.min(index + size, count)])
        }
    }
}
