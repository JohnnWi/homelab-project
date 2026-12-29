import SwiftUI

// Maps to app/portainer/index.tsx

struct PortainerDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var endpoints: [PortainerEndpoint] = []
    @State private var selectedEndpoint: PortainerEndpoint?
    @State private var containers: [PortainerContainer] = []
    @State private var state: LoadableState<Void> = .idle

    private let portainerColor = ServiceType.portainer.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .portainer,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchAll
        ) {

            // Endpoint picker (only if multiple endpoints)
            if endpoints.count > 1 {
                endpointPicker
            }

            // Server info
            if let ep = selectedEndpoint {
                serverInfoSection(ep)
            }

            // Container stats
            containerStatsSection

            // Resources
            if let snapshot = selectedEndpoint?.Snapshots?.first {
                resourcesSection(snapshot)
                healthSection(snapshot)
            }
        }
        .navigationTitle(localizer.t.portainerDashboard)
        .navigationDestination(for: PortainerRoute.self) { route in
            switch route {
            case .containers(let instanceId, let epId):
                ContainerListView(instanceId: instanceId, endpointId: epId)
            case .containerDetail(let instanceId, let epId, let containerId):
                ContainerDetailView(instanceId: instanceId, endpointId: epId, containerId: containerId)
            }
        }
        .task(id: selectedInstanceId) { await fetchAll() }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .portainer)
        endpoints = []
        selectedEndpoint = nil
        containers = []
    }

    // MARK: - Endpoint Picker

    private var endpointPicker: some View {
        HomelabPanel(title: localizer.t.portainerEndpoints.sentenceCased(), icon: "server.rack", accent: portainerColor) {
            PanelRows(endpoints) { ep in
                Button {
                    HapticManager.light()
                    selectedEndpoint = ep
                    Task { await fetchContainers() }
                } label: {
                    PanelRow(title: ep.Name, detail: ep.URL) {
                        StatusDot(tone: ep.isOnline ? .ok : .error, label: ep.isOnline ? localizer.t.portainerOnline : localizer.t.portainerOffline)
                    } trailing: {
                        if selectedEndpoint?.Id == ep.Id {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                                .accessibilityLabel(localizer.t.portainerActive)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedEndpoint?.Id == ep.Id ? .isSelected : [])
            }
        }
    }

    // MARK: - Server Info

    private func serverInfoSection(_ ep: PortainerEndpoint) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Server header
            HStack(spacing: 12) {
                IconTile(icon: "server.rack", tint: portainerColor, size: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(ep.Name)
                        .font(.body.weight(.semibold))
                    HStack(spacing: 4) {
                        Image(systemName: ep.isOnline ? "wifi" : "wifi.slash")
                            .font(.caption2)
                            .foregroundStyle(ep.isOnline ? AppTheme.running : AppTheme.danger)
                            .accessibilityHidden(true)
                        Text(ep.isOnline ? localizer.t.portainerOnline : localizer.t.portainerOffline)
                            .font(.caption)
                            .foregroundStyle(ep.isOnline ? AppTheme.running : AppTheme.danger)
                    }
                }
            }

            // Removed host row per user request
        }
    }

    private func serverInfoRow(label: String, value: String) -> some View {
        KeyValueRow(label: label, value: value)
    }

    // MARK: - Container Stats

    private var containerStatsSection: some View {
        let running = containers.filter { ($0.State ?? "") == "running" }.count
        let stopped = containers.filter { let s = $0.State ?? ""; return s == "exited" || s == "dead" }.count
        let stacks = selectedEndpoint?.Snapshots?.first?.StackCount ?? 0

        return VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.portainerContainers.sentenceCased())
                .sectionLabel()

            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                MetricTile(label: localizer.t.portainerTotal, value: "\(containers.count)", icon: "shippingbox", tint: portainerColor)
                MetricTile(label: localizer.t.portainerRunning, value: "\(running)", icon: "play", tint: AppTheme.running)
                MetricTile(label: localizer.t.portainerStopped, value: "\(stopped)", icon: "stop", tint: AppTheme.unknown)
                MetricTile(label: localizer.t.portainerStacks, value: "\(stacks)", icon: "square.stack.3d.up", tint: portainerColor)
            }

            if let ep = selectedEndpoint {
                NavigationLink(value: PortainerRoute.containers(instanceId: selectedInstanceId, endpointId: ep.Id)) {
                    NavigationRow(icon: "list.bullet.indent", title: localizer.t.portainerViewAll, tint: portainerColor)
                        .padding(.horizontal, AppTheme.padding)
                        .panelSurface()
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Resources

    private func resourcesSection(_ snapshot: EndpointSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.portainerResources.sentenceCased())
                .sectionLabel()

            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                resourceCard(icon: "photo.fill", value: "\(snapshot.ImageCount ?? 0)", label: localizer.t.portainerImages, color: AppTheme.paused)
                resourceCard(icon: "externaldrive.fill", value: "\(snapshot.VolumeCount ?? 0)", label: localizer.t.portainerVolumes, color: portainerColor)
                resourceCard(icon: "cpu", value: "\(snapshot.TotalCPU ?? 0)", label: localizer.t.portainerCpus, color: AppTheme.created)
                resourceCard(icon: "memorychip", value: Formatters.formatBytes(Double(snapshot.TotalMemory ?? 0)), label: localizer.t.portainerMemory, color: AppTheme.info)
            }
        }
    }

    private func resourceCard(icon: String, value: String, label: String, color: Color) -> some View {
        MetricTile(label: label, value: value, icon: icon, tint: color)
    }

    // MARK: - Health

    @ViewBuilder
    private func healthSection(_ snapshot: EndpointSnapshot) -> some View {
        if (snapshot.HealthyContainerCount ?? 0) > 0 || (snapshot.UnhealthyContainerCount ?? 0) > 0 {
            VStack(alignment: .leading, spacing: 12) {
                Text(localizer.t.portainerHealthStatus.sentenceCased())
                    .sectionLabel()

                HStack(spacing: 10) {
                    if let healthy = snapshot.HealthyContainerCount, healthy > 0 {
                        healthCard(icon: "heart.fill", value: "\(healthy)", label: localizer.t.portainerHealthy, color: AppTheme.running)
                    }
                    if let unhealthy = snapshot.UnhealthyContainerCount, unhealthy > 0 {
                        healthCard(icon: "heart.slash.fill", value: "\(unhealthy)", label: localizer.t.portainerUnhealthy, color: AppTheme.danger)
                    }
                }
            }
        }
    }

    private func healthCard(icon: String, value: String, label: String, color: Color) -> some View {
        MetricTile(label: label, value: value, icon: icon, tint: color)
    }

    // MARK: - Data Fetching

    private func fetchAll() async {
        state = .loading
        do {
            guard let client = await servicesStore.portainerClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }
            endpoints = try await client.getEndpoints()
            if selectedEndpoint == nil, let first = endpoints.first {
                selectedEndpoint = first
            }
            await fetchContainers()
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }

    private func fetchContainers() async {
        guard let ep = selectedEndpoint else { return }
        do {
            guard let client = await servicesStore.portainerClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }
            containers = try await client.getContainers(endpointId: ep.Id)
        } catch let apiError as APIError {
            // Keep existing containers if we have them, only show error on first load
            if containers.isEmpty {
                state = .error(apiError)
            }
        } catch {
            if containers.isEmpty {
                state = .error(.custom(error.localizedDescription))
            }
        }
    }
}

// MARK: - Navigation Routes

enum PortainerRoute: Hashable {
    case containers(instanceId: UUID, endpointId: Int)
    case containerDetail(instanceId: UUID, endpointId: Int, containerId: String)
}
