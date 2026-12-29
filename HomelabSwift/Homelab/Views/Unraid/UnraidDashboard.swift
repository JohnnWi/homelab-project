import SwiftUI

struct UnraidDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: UnraidSnapshot?
    @State private var state: LoadableState<Void> = .idle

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
                    Row(title: $0.name ?? "—", detail: nil, state: $0.state)
                })
                systemPanel(snapshot.info)
            }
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
            state: container.state
        )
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
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .unraid)
        snapshot = nil
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        guard let client = await servicesStore.unraidClient(instanceId: id) else {
            state = .error(.notConfigured)
            return
        }
        state = .loading
        do {
            let result = try await client.getDashboardSnapshot()
            guard id == selectedInstanceId, !Task.isCancelled else { return }
            snapshot = result
            state = .loaded(Void())
        } catch {
            guard id == selectedInstanceId, !Task.isCancelled else { return }
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
