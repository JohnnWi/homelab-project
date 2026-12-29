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
                panel(t.unraidArray, storage.map { [($0.state ?? "—") + " · " + snapshot.usage,
                                                    t.truenasAvailable + " · " + free] })
                panel(t.unraidParity, storage?.parities?.map(diskRow))
                panel(t.unraidData, storage?.disks?.map(diskRow))
                panel(t.unraidCache, storage?.caches?.map(diskRow))
                panel(t.unraidDocker, snapshot.docker?.containers?.map(containerRow))
                panel(t.truenasVirtualMachines, snapshot.vms?.domains?.map {
                    ($0.name ?? "—") + " · " + ($0.state ?? "—")
                })
                panel(t.truenasSystem, snapshot.info.map(systemRows))
            }
        }
        .navigationTitle(ServiceType.unraid.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func panel(_ title: String, _ rows: [String]?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).foregroundStyle(accent)
            if let rows {
                if rows.isEmpty {
                    Text(t.unraidEmpty).foregroundStyle(AppTheme.textMuted)
                }
                ForEach(rows.indices, id: \.self) { index in
                    if index > 0 { Divider() }
                    Text(rows[index]).font(.subheadline)
                }
            } else {
                Text(t.unraidUnavailable).foregroundStyle(AppTheme.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.padding)
        .panelSurface()
    }

    private func diskRow(_ disk: UnraidSnapshot.Disk) -> String {
        let identity = [disk.name, disk.device].compactMap { $0 }.joined(separator: " · ")
        let name = identity.isEmpty ? (disk.type ?? "—") : identity
        let temperature = disk.temp.map { "\($0) °C" } ?? "—"
        let errors = t.unraidErrors + ": " + (disk.numErrors?.text ?? "—")
        return "\(name) · \(disk.status ?? "—")\n\(disk.size?.capacity ?? "—") · \(temperature) · \(errors)"
    }

    private func containerRow(_ container: UnraidSnapshot.Docker.Container) -> String {
        let name = String((container.names?.first ?? "").drop(while: { $0 == "/" }))
        let title = name.isEmpty ? (container.image ?? "—") : name
        return "\(title)\n\(container.state ?? "—") · \(container.status ?? "—")"
    }

    private func systemRows(_ info: UnraidSnapshot.Info) -> [String] {
        let os = info.os
        let version = [os?.platform, os?.distro, os?.release].compactMap { $0 }.joined(separator: " · ")
        let cores = info.cpu?.cores.map { String(format: t.unraidCores, $0) }
        let cpu = [info.cpu?.brand, cores].compactMap { $0 }.joined(separator: " · ")
        return [os?.hostname ?? "—", version.isEmpty ? "—" : version, cpu.isEmpty ? "—" : cpu,
                t.unraidMemory + " · " + (info.memory?.formatted ?? "—")]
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
