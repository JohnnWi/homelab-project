import SwiftUI

struct UnraidDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: UnraidSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var busy = false
    @State private var pending: Command?
    @State private var failure: String?
    @State private var refreshID = UUID()

    private struct Command {
        let title: String
        var destructive = false
        var target: String? = nil
        let run: (UnraidAPIClient) async throws -> Void
    }

    private let accent = ServiceType.unraid.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .unraid,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                let storage = snapshot.array
                let free = storage?.capacity?.kilobytes?.free?.capacity ?? "—"
                arrayPanel(storage, usage: snapshot.usage, free: free)
                panel(t.unraidParity, icon: "checkmark.shield", storage?.parities?.map(diskRow))
                panel(t.unraidData, icon: "internaldrive", storage?.disks?.map(diskRow))
                panel(t.unraidCache, icon: "bolt", storage?.caches?.map(diskRow))
                panel(t.unraidDocker, icon: "shippingbox", snapshot.docker?.containers?.map(containerRow))
                panel(t.truenasVirtualMachines, icon: "desktopcomputer", snapshot.vms?.domains?.map {
                    Row(title: $0.name ?? "—", detail: nil, state: $0.state, commands: vmCommands($0))
                })
                systemPanel(snapshot.info)
            }
        }
        .confirmationDialog(pending?.title ?? "", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), titleVisibility: .visible, presenting: pending) { command in
            Button(t.confirm, role: .destructive) { execute(command) }
            Button(t.cancel, role: .cancel) {}
        } message: { command in
            Text(command.target ?? "")
        }
        .alert(t.error, isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) {
            Button(t.proxmoxOk, role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
        .navigationTitle(ServiceType.unraid.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    /// One disk, container or VM. The state is shown as the server names it.
    private struct Row {
        let title: String
        let detail: String?
        let state: String?
        var commands: [Command] = []
    }

    private func arrayPanel(_ storage: UnraidSnapshot.Storage?, usage: String, free: String) -> some View {
        HomelabPanel(title: t.unraidArray, icon: "externaldrive.connected.to.line.below", accent: accent, spacing: 0) {
            if let state = storage?.state {
                ToneBadge(tone: tone(for: state), label: state.capitalized)
            }
        } content: {
            if storage == nil {
                PanelNote(t.unraidUnavailable)
            } else {
                KeyValueRow(label: t.truenasUsed, value: usage)
                KeyValueRow(label: t.truenasAvailable, value: free)
                if let check = storage?.parityCheckStatus {
                    let progress = (check.isRunning || check.isPaused) ? check.progress.map { " · \($0)%" } : nil
                    KeyValueRow(label: t.unraidParityCheck, value: (check.status ?? "—") + (progress ?? ""))
                }
                if let storage { controls(arrayCommands(storage)) }
            }
        }
    }

    private func panel(_ title: String, icon: String, _ rows: [Row]?) -> some View {
        HomelabPanel(title: title, icon: icon, accent: accent) {
            if let rows, !rows.isEmpty {
                HeaderCount(value: rows.count)
            }
        } content: {
            if let rows, !rows.isEmpty {
                PanelRows(rows) { row in
                    PanelRow(title: row.title, detail: row.detail) {
                        if let state = row.state {
                            StatusMark(
                                tone: tone(for: state),
                                label: state.replacingOccurrences(of: "_", with: " ").capitalized
                            )
                        }
                    }
                    controls(row.commands)
                }
            } else {
                PanelNote(rows == nil ? t.unraidUnavailable : t.unraidEmpty)
            }
        }
    }

    private func tone(for state: String) -> StatusTone {
        switch state.uppercased() {
        case "STARTED", "RUNNING", "DISK_OK", "IDLE":                 return .ok
        case "PAUSED", "PMSUSPENDED":                                 return .info
        case "STOPPED", "EXITED", "SHUTOFF", "SHUTDOWN", "NOSTATE",
             "DISK_NP", "NO_DEVICE", "DISK_NP_DSBL":                  return .unknown
        case let state where state.hasPrefix("DISK_"):                return .error
        case "CRASHED":                                               return .error
        default:                                                      return .warning
        }
    }

    private func diskRow(_ disk: UnraidSnapshot.Disk) -> Row {
        let identity = [disk.name, disk.device].compactMap { $0 }.joined(separator: " · ")
        let temperature = disk.temp.map { "\($0) °C" } ?? "—"
        let errors = t.unraidErrors + ": " + (disk.numErrors?.text ?? "—")
        return Row(
            title: identity.isEmpty ? (disk.type ?? "—") : identity,
            detail: "\(disk.size?.capacity ?? "—") · \(temperature) · \(errors)",
            state: disk.status
        )
    }

    private func containerRow(_ container: UnraidSnapshot.Docker.Container) -> Row {
        let name = String((container.names?.first ?? "").drop(while: { $0 == "/" }))
        return Row(
            title: name.isEmpty ? (container.image ?? "—") : name,
            detail: container.status,
            state: container.state, commands: containerCommands(container)
        )
    }

    @ViewBuilder
    private func controls(_ commands: [Command]) -> some View {
        if !commands.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(commands.indices, id: \.self) { index in
                        let command = commands[index]
                        Button(command.title, role: command.destructive ? .destructive : nil) {
                            if command.destructive { pending = command }
                            else { execute(command) }
                        }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(busy)
            }
        }
    }

    private func containerCommands(_ container: UnraidSnapshot.Docker.Container) -> [Command] {
        guard let id = container.id, !id.isEmpty else { return [] }
        func command(_ title: String, _ action: UnraidAPIClient.ContainerAction) -> Command {
            Command(title: title) { try await $0.containerAction(action, id: id) }
        }
        if container.state == "PAUSED" || container.status?.localizedCaseInsensitiveContains("paused") == true {
            return [command(t.actionResume, .unpause)]
        }
        switch container.state {
        case "EXITED": return [command(t.actionStart, .start)]
        case "RUNNING": return [command(t.actionStop, .stop), command(t.actionRestart, .restart),
                                command(t.actionPause, .pause)]
        default: return []
        }
    }

    private func vmCommands(_ vm: UnraidSnapshot.VMs.Domain) -> [Command] {
        guard let id = vm.id, !id.isEmpty else { return [] }
        func command(_ title: String, _ action: UnraidAPIClient.VMAction) -> Command {
            Command(title: title, destructive: action == .stop || action == .forceStop, target: vm.name ?? id) {
                try await $0.vmAction(action, id: id)
            }
        }
        switch vm.state {
        case "SHUTOFF": return [command(t.actionStart, .start)]
        case "RUNNING", "PAUSED":
            return [vm.state == "RUNNING" ? command(t.actionPause, .pause) : command(t.actionResume, .resume),
                    command(t.actionStop, .stop), command(t.unraidForceStop, .forceStop)]
        default: return []
        }
    }

    private func arrayCommands(_ storage: UnraidSnapshot.Storage) -> [Command] {
        if storage.state == "STOPPED" {
            return [Command(title: t.unraidStartArray) { try await $0.setArrayState(.start) }]
        }
        guard storage.state == "STARTED" else { return [] }
        var commands = [Command(title: t.unraidStopArray, destructive: true, target: ServiceType.unraid.displayName) { try await $0.setArrayState(.stop) }]
        guard let check = storage.parityCheckStatus else { return commands }
        if check.isPaused || check.isRunning {
            commands.append(Command(title: check.isPaused ? t.actionResume : t.actionPause) {
                try await $0.parityAction(check.isPaused ? .resume : .pause)
            })
            commands.append(Command(title: t.cancel, destructive: true, target: t.unraidParityCheck) { try await $0.parityAction(.cancel) })
        } else {
            commands.append(Command(title: t.unraidStartParity) { try await $0.parityAction(.start) })
        }
        return commands
    }

    private func execute(_ command: Command) {
        guard !busy else { return }
        busy = true
        let id = selectedInstanceId
        Task {
            defer { busy = false }
            do {
                guard let client = await servicesStore.unraidClient(instanceId: id) else {
                    throw APIError.notConfigured
                }
                try await command.run(client)
            } catch {
                guard id == selectedInstanceId else { return }
                failure = t.unraidActionFailed + "\n" + error.localizedDescription
            }
            // A restart may have stopped the container even if the start failed.
            if id == selectedInstanceId { await fetchDashboard() }
        }
    }

    private func systemPanel(_ info: UnraidSnapshot.Info?) -> some View {
        HomelabPanel(title: t.truenasSystem, icon: "server.rack", accent: accent) {
            if let info {
                let version = [info.os?.platform, info.os?.distro, info.os?.release].compactMap { $0 }.joined(separator: " · ")
                let cores = info.cpu?.cores.map { String(format: t.unraidCores, $0) }
                let cpu = [info.cpu?.brand, cores].compactMap { $0 }.joined(separator: " · ")
                VStack(alignment: .leading, spacing: 4) {
                    Text(info.os?.hostname ?? "—")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                    Text(version.isEmpty ? "—" : version)
                    Text(cpu.isEmpty ? "—" : cpu)
                }
                .font(.subheadline)
                .foregroundStyle(AppTheme.textMuted)
                KeyValueRow(label: t.unraidMemory, value: info.memory?.formatted ?? "—")
            } else {
                PanelNote(t.unraidUnavailable)
            }
        }
    }

    private func selectInstance(_ id: UUID) {
        pending = nil
        failure = nil
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .unraid)
        snapshot = nil
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let token = UUID()
        refreshID = token
        guard let client = await servicesStore.unraidClient(instanceId: id) else {
            state = .error(.notConfigured)
            return
        }
        state = .loading
        do {
            let result = try await client.getDashboardSnapshot()
            guard token == refreshID, id == selectedInstanceId, !Task.isCancelled else { return }
            snapshot = result
            state = .loaded(Void())
        } catch {
            guard token == refreshID, id == selectedInstanceId, !Task.isCancelled else { return }
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
