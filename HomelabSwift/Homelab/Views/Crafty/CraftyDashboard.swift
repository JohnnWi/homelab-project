import SwiftUI

private struct CraftyServerRow: Identifiable, Hashable {
    let server: CraftyServer
    let stats: CraftyServerStats?

    var id: String { server.id }
}

private struct CraftyDashboardData: Equatable {
    let rows: [CraftyServerRow]

    var runningServers: Int { rows.filter { $0.stats?.running == true }.count }
    var totalPlayers: Int { rows.reduce(0) { $0 + ($1.stats?.online ?? 0) } }
}

private enum CraftySheetRoute: Identifiable {
    case logs(CraftyServer)
    case command(CraftyServer)

    var id: String {
        switch self {
        case .logs(let server):
            return "logs-\(server.id)"
        case .command(let server):
            return "command-\(server.id)"
        }
    }
}

struct CraftyDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var dashboard: CraftyDashboardData?
    @State private var state: LoadableState<Void> = .idle
    @State private var actionServerId: String?
    @State private var activeSheet: CraftySheetRoute?
    @State private var actionErrorMessage: String?

    private let craftyColor = ServiceType.craftyController.colors.primary
    private let actionGrid = [GridItem(.adaptive(minimum: 96), spacing: AppTheme.tileSpacing)]

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .craftyController,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {

            if let dashboard {
                overviewSection(dashboard)

                if dashboard.rows.isEmpty {
                    StateMessage(icon: "server.rack", title: localizer.t.craftyNoServers)
                } else {
                    ForEach(dashboard.rows) { row in
                        serverCard(row)
                    }
                }
            }
        }
        .navigationTitle(ServiceType.craftyController.displayName)
        .task(id: selectedInstanceId) {
            await fetchDashboard()
        }
        .sheet(item: $activeSheet) { route in
            switch route {
            case .logs(let server):
                CraftyLogsSheet(instanceId: selectedInstanceId, server: server)
            case .command(let server):
                CraftyCommandSheet(instanceId: selectedInstanceId, server: server)
            }
        }
        .alert(localizer.t.error, isPresented: actionErrorPresented) {
            Button(localizer.t.close, role: .cancel) {
                actionErrorMessage = nil
            }
        } message: {
            Text(actionErrorMessage ?? "")
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .craftyController)
        dashboard = nil
    }

    private func overviewSection(_ dashboard: CraftyDashboardData) -> some View {
        LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
            metricCard(
                title: localizer.t.craftyRunningServers,
                value: "\(dashboard.runningServers)/\(dashboard.rows.count)",
                icon: "server.rack",
                tint: craftyColor
            )
            metricCard(
                title: localizer.t.craftyTotalPlayers,
                value: "\(dashboard.totalPlayers)",
                icon: "person.2",
                tint: craftyColor
            )
        }
    }

    private func metricCard(title: String, value: String, icon: String, tint: Color) -> some View {
        MetricTile(label: title, value: value, icon: icon, tint: tint)
    }

    private func serverCard(_ row: CraftyServerRow) -> some View {
        let stats = row.stats
        let isRunning = stats?.running == true
        let isTransientState = stats?.waitingStart == true || stats?.updating == true || stats?.downloading == true
        let isActionRunning = actionServerId == row.server.serverID
        let actionsEnabled = !isActionRunning && !isTransientState
        return HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(spacing: AppTheme.innerPadding) {
                IconTile(icon: "server.rack", tint: craftyColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.server.serverName)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                    Text([row.server.type ?? localizer.t.craftyType, stats?.version].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isActionRunning {
                    ProgressView().controlSize(.small)
                }
                StatusMark(tone: statusTone(for: stats), label: statusText(for: stats))
            }

            if isRunning, let cpu = stats?.cpu {
                MeterRow(label: localizer.t.craftyCPU, percent: cpu, icon: "cpu", accent: craftyColor)
            }
            if isRunning, let memory = stats?.memPercent {
                MeterRow(label: localizer.t.craftyMemory, percent: memory, icon: "memorychip", detail: stats?.mem, accent: craftyColor)
            }

            VStack(spacing: 0) {
                KeyValueRow(label: localizer.t.craftyPlayers, value: stats.map { "\($0.online ?? 0) / \($0.max ?? 0)" } ?? "—")
                if isRunning && stats?.memPercent == nil {
                    KeyValueRow(label: localizer.t.craftyMemory, value: stats?.mem ?? "—")
                }
                if let world = stats?.worldName, !world.isEmpty {
                    KeyValueRow(label: localizer.t.craftyWorld, value: world)
                }
            }

            LazyVGrid(columns: actionGrid, spacing: AppTheme.tileSpacing) {
                actionButton(title: localizer.t.actionStart, icon: "play.fill", enabled: actionsEnabled && !isRunning) {
                    await performAction(.start, serverId: row.server.serverID)
                }
                actionButton(title: localizer.t.actionStop, icon: "stop.fill", enabled: actionsEnabled && isRunning) {
                    await performAction(.stop, serverId: row.server.serverID)
                }
                actionButton(title: localizer.t.actionRestart, icon: "arrow.clockwise", enabled: actionsEnabled && isRunning) {
                    await performAction(.restart, serverId: row.server.serverID)
                }
                actionButton(title: localizer.t.actionBackup, icon: "externaldrive.badge.timemachine", enabled: actionsEnabled) {
                    await performAction(.backup, serverId: row.server.serverID)
                }
                actionButton(title: localizer.t.craftyUpdateExecutable, icon: "arrow.down.circle", enabled: actionsEnabled) {
                    await performAction(.updateExecutable, serverId: row.server.serverID)
                }
                actionButton(title: localizer.t.detailLogs, icon: "doc.text", enabled: true) {
                    activeSheet = .logs(row.server)
                }
                actionButton(title: localizer.t.detailCommand, icon: "terminal", enabled: true) {
                    activeSheet = .command(row.server)
                }
                actionButton(title: localizer.t.actionKill, icon: "exclamationmark.octagon", enabled: actionsEnabled && isRunning, destructive: true) {
                    await performAction(.kill, serverId: row.server.serverID)
                }
            }
        }
    }

    private func actionButton(
        title: String,
        icon: String,
        enabled: Bool,
        destructive: Bool = false,
        action: @escaping () async -> Void
    ) -> some View {
        ActionTile(icon: icon, label: title, tint: destructive ? AppTheme.danger : craftyColor) {
            HapticManager.light()
            Task { await action() }
        }
        .disabled(!enabled)
    }

    private func statusText(for stats: CraftyServerStats?) -> String {
        guard let stats else { return localizer.t.craftyStatusOffline }
        if stats.crashed { return localizer.t.craftyStatusCrashed }
        if stats.updating || stats.downloading { return localizer.t.craftyStatusUpdating }
        if stats.waitingStart { return localizer.t.craftyStatusStarting }
        if stats.running { return localizer.t.craftyStatusRunning }
        return localizer.t.craftyStatusStopped
    }

    private func statusTone(for stats: CraftyServerStats?) -> StatusTone {
        guard let stats else { return .unknown }
        if stats.crashed { return .error }
        if stats.updating || stats.downloading || stats.waitingStart { return .warning }
        return stats.running ? .ok : .unknown
    }

    private func fetchDashboard() async {
        do {
            if dashboard == nil {
                state = .loading
            }

            guard let client = await servicesStore.craftyClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }

            let servers = try await client.getServers()
            var rows: [CraftyServerRow] = []
            for chunk in servers.chunked(into: 4) {
                let chunkRows = try await withThrowingTaskGroup(of: CraftyServerRow.self) { group in
                    for server in chunk {
                        group.addTask {
                            let stats = try? await client.getServerStats(serverId: server.serverID)
                            return CraftyServerRow(server: server, stats: stats)
                        }
                    }
                    var collected: [CraftyServerRow] = []
                    while let next = try await group.next() {
                        collected.append(next)
                    }
                    return collected
                }
                rows.append(contentsOf: chunkRows)
            }

            withAnimation(AppTheme.motion) {
                dashboard = CraftyDashboardData(rows: rows.sorted { $0.server.serverName.localizedStandardCompare($1.server.serverName) == .orderedAscending })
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

    private func performAction(_ action: CraftyAction, serverId: String) async {
        do {
            actionServerId = serverId
            actionErrorMessage = nil
            guard let client = await servicesStore.craftyClient(instanceId: selectedInstanceId) else { return }
            try await client.sendAction(serverId: serverId, action: action)
            HapticManager.success()
            await syncServerAfterAction(serverId: serverId, action: action)
        } catch {
            HapticManager.error()
            actionErrorMessage = error.localizedDescription
        }
        actionServerId = nil
    }

    private func syncServerAfterAction(serverId: String, action: CraftyAction) async {
        let attempts: Int
        switch action {
        case .backup, .updateExecutable:
            attempts = 4
        case .start, .stop, .restart, .kill:
            attempts = 6
        }

        for attempt in 0..<attempts {
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }

            guard let client = await servicesStore.craftyClient(instanceId: selectedInstanceId) else { return }
            guard let stats = try? await client.getServerStats(serverId: serverId) else { continue }
            updateDashboard(serverId: serverId, stats: stats)
        }
    }

    private func updateDashboard(serverId: String, stats: CraftyServerStats) {
        guard let dashboard else { return }
        let rows = dashboard.rows.map { row in
            if row.server.serverID == serverId {
                return CraftyServerRow(server: row.server, stats: stats)
            }
            return row
        }
        self.dashboard = CraftyDashboardData(rows: rows)
    }

    private var actionErrorPresented: Binding<Bool> {
        Binding(
            get: { actionErrorMessage != nil },
            set: { if !$0 { actionErrorMessage = nil } }
        )
    }
}

private struct CraftyLogsSheet: View {
    let instanceId: UUID
    let server: CraftyServer

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.dismiss) private var dismiss

    @State private var logs: [String] = []
    @State private var state: LoadableState<Void> = .idle

    var body: some View {
        NavigationStack {
            Group {
                switch state {
                case .idle, .loading:
                    VStack {
                        SkeletonPanel(rows: 6)
                        Spacer(minLength: 0)
                    }
                    .padding(AppTheme.padding)
                case .error(let apiError):
                    ServiceErrorView(error: apiError, retryAction: loadLogs)
                case .offline:
                    ServiceErrorView(error: .networkError(NSError(domain: "Network", code: -1009)), retryAction: loadLogs)
                case .loaded:
                    ScrollView {
                        if logs.isEmpty {
                            StateMessage(icon: "doc.text", title: localizer.t.detailNoLogs)
                        } else {
                            LazyVStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(logs.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(AppTheme.text)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }
                            }
                            .padding(AppTheme.padding)
                            .panelSurface()
                            .padding(AppTheme.padding)
                        }
                    }
                    .refreshable {
                        await loadLogs()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .pageBackground()
            .navigationTitle(server.serverName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(localizer.t.close) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await loadLogs() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel(localizer.t.refresh)
                }
            }
        }
        .task {
            await loadLogs()
        }
    }

    private func loadLogs() async {
        do {
            if logs.isEmpty {
                state = .loading
            }
            guard let client = await servicesStore.craftyClient(instanceId: instanceId) else {
                state = .error(.notConfigured)
                return
            }
            let response = try await client.getServerLogs(serverId: server.serverID)
            logs = response
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}

private struct CraftyCommandSheet: View {
    let instanceId: UUID
    let server: CraftyServer

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.dismiss) private var dismiss

    @State private var commandText = ""
    @State private var isSending = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(localizer.t.craftyCommandHint)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)

                TextEditor(text: $commandText).font(.body.monospaced()).scrollContentBackground(.hidden).frame(minHeight: 140, maxHeight: 240).overlay(alignment: .topLeading) {
                        if commandText.isEmpty {
                            Text(localizer.t.craftyCommandPlaceholder)
                                .font(.body.monospaced())
                                .foregroundStyle(AppTheme.textMuted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 8)
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(.vertical, 4)
                    .fieldSurface()
                if let errorMessage, !errorMessage.isEmpty {
                    Notice(tone: .error, text: errorMessage)
                }

                Button {
                    Task { await sendCommand() }
                } label: {
                    Group {
                        if isSending {
                            ProgressView()
                        } else {
                            Label(localizer.t.detailCommand, systemImage: "paperplane.fill")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.filled(ServiceType.craftyController.colors.primary))
                .disabled(isSending || commandText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
            }
            .padding(AppTheme.padding)
            .pageBackground()
            .navigationTitle(server.serverName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(localizer.t.close) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func sendCommand() async {
        let trimmed = commandText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        do {
            isSending = true
            errorMessage = nil
            guard let client = await servicesStore.craftyClient(instanceId: instanceId) else {
                errorMessage = localizer.t.errorNotConfigured
                isSending = false
                return
            }
            try await client.sendCommand(serverId: server.serverID, command: trimmed)
            HapticManager.success()
            // Show brief success feedback before dismissing.
            commandText = ""
            isSending = false
            try await Task.sleep(nanoseconds: 500_000_000) // 0.5s delay so user sees the spinner complete
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            isSending = false
        }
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
