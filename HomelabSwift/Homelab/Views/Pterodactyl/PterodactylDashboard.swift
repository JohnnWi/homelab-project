import SwiftUI

private struct PterodactylServerRow: Identifiable, Hashable {
    let server: PterodactylServer
    let resources: PterodactylResources?

    var id: String { server.identifier }

    var effectiveState: String? { resources?.currentState ?? server.status }
    var isRunning: Bool { effectiveState == "running" }
    var isStarting: Bool { effectiveState == "starting" }
    var isStopping: Bool { effectiveState == "stopping" }
}

private struct PterodactylDashboardData: Equatable {
    let rows: [PterodactylServerRow]

    var runningCount: Int { rows.filter(\.isRunning).count }
}

struct PterodactylDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var dashboard: PterodactylDashboardData?
    @State private var state: LoadableState<Void> = .idle
    @State private var actionServerId: String?
    @State private var actionErrorMessage: String?

    private let pteroColor = ServiceType.pterodactyl.colors.primary
    private let actionGrid = [GridItem(.adaptive(minimum: 72), spacing: AppTheme.tileSpacing)]

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .pterodactyl,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {

            if let dashboard {
                overviewSection(dashboard)

                if dashboard.rows.isEmpty {
                    StateMessage(icon: "server.rack", title: localizer.t.pterodactylNoServers)
                } else {
                    ForEach(dashboard.rows) { row in
                        serverCard(row)
                    }
                }
            }
        }
        .navigationTitle(ServiceType.pterodactyl.displayName)
        .task(id: selectedInstanceId) {
            await fetchDashboard()
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .pterodactyl)
        dashboard = nil
    }

    // MARK: - Overview

    private func overviewSection(_ dashboard: PterodactylDashboardData) -> some View {
        LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
            metricCard(
                title: localizer.t.pterodactylRunningServers,
                value: "\(dashboard.runningCount)/\(dashboard.rows.count)",
                icon: "server.rack",
                tint: pteroColor
            )
            metricCard(
                title: localizer.t.pterodactylTotalServers,
                value: "\(dashboard.rows.count)",
                icon: "square.stack.3d.up",
                tint: pteroColor
            )
        }
    }

    private func metricCard(title: String, value: String, icon: String, tint: Color) -> some View {
        MetricTile(label: title, value: value, icon: icon, tint: tint)
    }

    // MARK: - Server Card

    private func serverCard(_ row: PterodactylServerRow) -> some View {
        let isTransient = row.isStarting || row.isStopping
        let isActionRunning = actionServerId == row.server.identifier
        let actionsEnabled = !isActionRunning && !isTransient && !row.server.isSuspended
        return HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(spacing: AppTheme.innerPadding) {
                IconTile(icon: "server.rack", tint: pteroColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.server.name)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                    Text(row.server.node ?? "—")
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
                    await performPower(.start, identifier: row.server.identifier)
                }
                actionButton(title: localizer.t.actionStop, icon: "stop.fill", enabled: actionsEnabled && row.isRunning) {
                    await performPower(.stop, identifier: row.server.identifier)
                }
                actionButton(title: localizer.t.actionRestart, icon: "arrow.clockwise", enabled: actionsEnabled && row.isRunning) {
                    await performPower(.restart, identifier: row.server.identifier)
                }
                actionButton(title: localizer.t.actionKill, icon: "exclamationmark.octagon", enabled: actionsEnabled && row.isRunning, destructive: true) {
                    await performPower(.kill, identifier: row.server.identifier)
                }
            }
        }
    }

    /// Plain values, no meter: the panel reports usage without the limits of the server.
    private func resourceRows(_ resources: PterodactylResources?) -> some View {
        VStack(spacing: 0) {
            KeyValueRow(label: localizer.t.pterodactylCPU, value: resources.map { String(format: "%.1f%%", $0.resources.cpuAbsolute) } ?? "—")
            KeyValueRow(label: localizer.t.pterodactylRAM, value: resources.map { formatBytes($0.resources.memoryBytes) } ?? "—")
            KeyValueRow(label: localizer.t.pterodactylDisk, value: resources.map { formatBytes($0.resources.diskBytes) } ?? "—")
            KeyValueRow(label: localizer.t.pterodactylUptime, value: resources.map { formatUptime($0.resources.uptime) } ?? "—")
        }
    }

    private func actionButton(
        title: String,
        icon: String,
        enabled: Bool,
        destructive: Bool = false,
        action: @escaping () async -> Void
    ) -> some View {
        ActionTile(icon: icon, label: title, tint: destructive ? AppTheme.danger : pteroColor) {
            HapticManager.light()
            Task { await action() }
        }
        .disabled(!enabled)
    }

    // MARK: - Status helpers

    private func statusText(for row: PterodactylServerRow) -> String {
        if row.server.isSuspended { return localizer.t.pterodactylStatusSuspended }
        if row.server.isInstalling { return localizer.t.pterodactylStatusInstalling }
        guard let state = row.effectiveState else { return localizer.t.pterodactylStatusOffline }
        switch state {
        case "running":  return localizer.t.pterodactylStatusRunning
        case "starting": return localizer.t.pterodactylStatusStarting
        case "stopping": return localizer.t.pterodactylStatusStopping
        default:         return localizer.t.pterodactylStatusOffline
        }
    }

    private func statusTone(for row: PterodactylServerRow) -> StatusTone {
        if row.server.isSuspended { return .error }
        if row.server.isInstalling { return .warning }
        switch row.resources?.currentState {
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

            guard let client = await servicesStore.pterodactylClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }

            let servers = try await client.getServers()
            var rows: [PterodactylServerRow] = []

            for chunk in servers.chunked(into: 4) {
                let chunkRows = await withTaskGroup(of: PterodactylServerRow.self) { group in
                    for server in chunk {
                        group.addTask {
                            let resources = try? await client.getServerResources(identifier: server.identifier)
                            return PterodactylServerRow(server: server, resources: resources)
                        }
                    }
                    var collected: [PterodactylServerRow] = []
                    for await row in group {
                        collected.append(row)
                    }
                    return collected
                }
                rows.append(contentsOf: chunkRows)
            }

            withAnimation(AppTheme.motion) {
                dashboard = PterodactylDashboardData(rows: rows.sorted { $0.server.name < $1.server.name })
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

    private func performPower(_ signal: PterodactylPowerSignal, identifier: String) async {
        do {
            actionServerId = identifier
            actionErrorMessage = nil
            guard let client = await servicesStore.pterodactylClient(instanceId: selectedInstanceId) else { return }
            try await client.sendPowerSignal(identifier: identifier, signal: signal)
            HapticManager.success()
            await syncServerAfterAction(identifier: identifier, signal: signal)
        } catch {
            HapticManager.error()
            actionErrorMessage = error.localizedDescription
        }
        actionServerId = nil
    }

    private func syncServerAfterAction(identifier: String, signal: PterodactylPowerSignal) async {
        let attempts = signal == .kill ? 3 : 6
        for attempt in 0..<attempts {
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
            guard let client = await servicesStore.pterodactylClient(instanceId: selectedInstanceId) else { return }
            guard let resources = try? await client.getServerResources(identifier: identifier) else { continue }
            updateRow(identifier: identifier, resources: resources)
        }
    }

    private func updateRow(identifier: String, resources: PterodactylResources) {
        guard let dashboard else { return }
        let rows = dashboard.rows.map { row in
            if row.server.identifier == identifier {
                return PterodactylServerRow(server: row.server, resources: resources)
            }
            return row
        }
        self.dashboard = PterodactylDashboardData(rows: rows)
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
