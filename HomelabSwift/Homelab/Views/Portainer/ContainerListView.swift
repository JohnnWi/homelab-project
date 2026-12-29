import SwiftUI

// Maps to app/portainer/containers.tsx

struct ContainerListView: View {
    let instanceId: UUID
    let endpointId: Int

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var containers: [PortainerContainer] = []
    @State private var search = ""
    @State private var filter: FilterType = .all
    @State private var isLoading = true
    @State private var actionInProgress: String?
    @State private var containerStats: [String: ContainerStats] = [:]
    @State private var statsFetchTask: Task<Void, Never>?
    @State private var actionError: String?
    @State private var showActionError = false

    private let portainerColor = ServiceType.portainer.colors.primary

    enum FilterType: String, CaseIterable {
        case all, running, stopped
    }

    private var filteredContainers: [PortainerContainer] {
        var result = containers
        switch filter {
        case .all: break
        case .running: result = result.filter { ($0.State ?? "") == "running" }
        case .stopped: result = result.filter { let s = $0.State ?? ""; return s == "exited" || s == "dead" }
        }
        if !search.trimmingCharacters(in: .whitespaces).isEmpty {
            let q = search.lowercased()
            result = result.filter { $0.displayName.lowercased().contains(q) || ($0.Image ?? "").lowercased().contains(q) }
        }
        return result
    }

    private func filterLabel(_ f: FilterType) -> String {
        switch f {
        case .all: return localizer.t.containersAll
        case .running: return localizer.t.containersRunning
        case .stopped: return localizer.t.containersStopped
        }
    }

    private func filterCount(_ f: FilterType) -> Int {
        switch f {
        case .all: return containers.count
        case .running: return containers.filter { ($0.State ?? "") == "running" }.count
        case .stopped: return containers.filter { let s = $0.State ?? ""; return s == "exited" || s == "dead" }.count
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            searchBar

            // Filter chips
            filterChips

            // Content
            if isLoading {
                SkeletonList()
            } else if filteredContainers.isEmpty {
                StateMessage(icon: "line.3.horizontal.decrease.circle", title: localizer.t.containersEmpty)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                containerList
            }
        }
        .background(AppTheme.background)
        .navigationTitle(localizer.t.portainerContainers)
        .navigationDestination(for: PortainerRoute.self) { route in
            switch route {
            case .containerDetail(let routeInstanceId, let epId, let cId):
                ContainerDetailView(instanceId: routeInstanceId, endpointId: epId, containerId: cId)
            default: EmptyView()
            }
        }
        .task { await fetchContainers() }
        .onDisappear {
            statsFetchTask?.cancel()
            statsFetchTask = nil
        }
        .alert(localizer.t.error, isPresented: $showActionError) {
            Button(localizer.t.confirm, role: .cancel) { }
        } message: {
            Text(actionError ?? localizer.t.errorUnknown)
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        SearchField(prompt: localizer.t.containersSearch, text: $search)
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    // MARK: - Filter Chips

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing) {
                ForEach(FilterType.allCases, id: \.self) { f in
                    FilterChip(title: filterLabel(f), count: filterCount(f), selected: filter == f, tint: portainerColor) {
                        HapticManager.light()
                        filter = f
                    }
                }
            }
            .padding(.horizontal, AppTheme.padding)
            .padding(.vertical, AppTheme.tileSpacing)
        }
    }

    // MARK: - Container List

    private var containerList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(filteredContainers) { container in
                    NavigationLink(value: PortainerRoute.containerDetail(instanceId: instanceId, endpointId: endpointId, containerId: container.Id)) {
                        ContainerRow(
                            container: container,
                            stats: containerStats[container.Id],
                            actionInProgress: actionInProgress == container.Id,
                            t: localizer.translations,
                            onAction: { action in
                                handleAction(containerId: container.Id, action: action)
                            }
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
        .refreshable { await fetchContainers() }
    }

    // MARK: - Actions

    private func handleAction(containerId: String, action: ContainerAction) {
        HapticManager.medium()
        actionInProgress = containerId
        Task {
            do {
                guard let client = await servicesStore.portainerClient(instanceId: instanceId) else {
                    throw APIError.notConfigured
                }
                try await client.containerAction(endpointId: endpointId, containerId: containerId, action: action)
                HapticManager.success()
                await fetchContainers()
            } catch {
                HapticManager.error()
                actionError = error.localizedDescription
                showActionError = true
            }
            actionInProgress = nil
        }
    }

    // MARK: - Fetch

    private func fetchContainers() async {
        isLoading = containers.isEmpty
        defer { isLoading = false }
        do {
            guard let client = await servicesStore.portainerClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            let list = try await client.getContainers(endpointId: endpointId)
            containers = list
            startStatsFetch(for: list)
        } catch {
            if containers.isEmpty {
                actionError = error.localizedDescription
                showActionError = true
            }
        }
    }

    private func startStatsFetch(for list: [PortainerContainer]) {
        statsFetchTask?.cancel()

        let runningContainers = list.filter { ($0.State ?? "") == "running" }
        let runningIDs = Set(runningContainers.map(\.Id))
        containerStats = containerStats.filter { runningIDs.contains($0.key) }

        let containersNeedingStats = runningContainers.filter { containerStats[$0.Id] == nil }
        guard !containersNeedingStats.isEmpty else { return }

        statsFetchTask = Task {
            let batchSize = 4
            var index = 0

            while !Task.isCancelled && index < containersNeedingStats.count {
                let upperBound = min(index + batchSize, containersNeedingStats.count)
                let batch = Array(containersNeedingStats[index..<upperBound])

                await withTaskGroup(of: (String, ContainerStats?).self) { group in
                    for container in batch {
                        group.addTask {
                            do {
                                guard let client = await servicesStore.portainerClient(instanceId: instanceId) else {
                                    return (container.Id, nil)
                                }
                                let stats = try await client.getContainerStats(endpointId: endpointId, containerId: container.Id)
                                return (container.Id, stats)
                            } catch {
                                return (container.Id, nil)
                            }
                        }
                    }

                    for await (containerId, stats) in group {
                        guard !Task.isCancelled, let stats else { continue }
                        await MainActor.run {
                            containerStats[containerId] = stats
                        }
                    }
                }

                index += batchSize
            }
        }
    }
}

// MARK: - Container Row

struct ContainerRow: View {
    let container: PortainerContainer
    let stats: ContainerStats?
    let actionInProgress: Bool
    let t: Translations
    let onAction: (ContainerAction) -> Void

    private let portainerColor = ServiceType.portainer.colors.primary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: status dot + name + actions
            HStack(alignment: .center, spacing: 8) {
                StatusDot(tone: AppTheme.statusTone(for: container.State ?? ""), label: (container.State ?? "—").capitalized)

                Text(container.displayName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Spacer(minLength: 4)

                // Action Toolbar
                HStack(spacing: 0) {
                    if actionInProgress {
                        ProgressView().controlSize(.small).frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                    } else {
                        let state = container.State ?? ""
                        if state == "running" {
                            actionIconButton(action: .stop, color: AppTheme.danger)
                            actionIconButton(action: .pause, color: portainerColor)
                            actionIconButton(action: .restart, color: portainerColor)
                        } else if state == "paused" {
                            actionIconButton(action: .stop, color: AppTheme.danger)
                            actionIconButton(action: .unpause, color: AppTheme.running)
                            actionIconButton(action: .restart, color: portainerColor)
                        } else {
                            actionIconButton(action: .start, color: AppTheme.running)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                // Image
                Text(container.Image ?? "Unknown")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(1)

                // Status + created
                HStack {
                    Label(container.Status ?? "", systemImage: "clock")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                    Spacer()
                    Text(container.Created.map(Formatters.formatUnixDate) ?? t.notAvailable)
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                }
            }

            // Ports
            if let ports = container.Ports, !ports.isEmpty {
                let visiblePorts = ports.filter { $0.PublicPort != nil }.prefix(3)
                if !visiblePorts.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(visiblePorts.enumerated()), id: \.offset) { _, port in
                            Tag("\(port.PublicPort ?? 0):\(port.PrivatePort)/\(port.portType)")
                        }
                    }
                }
            }

            // Stats section
            let state = container.State ?? ""
            if state == "running" || state == "paused" {
                Hairline()
                statsGrid
            }
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    private var statsGrid: some View {
        HStack(alignment: .top, spacing: 8) {
            horizontalStatItem(
                icon: "cpu",
                label: "CPU",
                value: cpuValue,
                percent: cpuPercent,
                color: AppTheme.info
            )
            horizontalStatItem(
                icon: "memorychip",
                label: "Mem",
                value: memoryValue,
                percent: memoryPercent,
                color: AppTheme.warning
            )
            horizontalStatItem(
                icon: "network",
                label: "Net",
                value: networkValue.components(separatedBy: " / ").first ?? "—",
                color: AppTheme.running
            )
            horizontalStatItem(
                icon: "list.number",
                label: "PIDs",
                value: pidsValue,
                color: .primary.opacity(0.6)
            )
        }
        .padding(.top, 4)
    }

    private func horizontalStatItem(icon: String, label: String, value: String, percent: Double? = nil, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(1)
            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let percent {
                Meter(percent: percent, fill: AppTheme.loadColor(percent, normal: portainerColor), height: 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    private var cpuPercent: Double {
        guard let stats = stats, let cpu = stats.cpu_stats, let pre = stats.precpu_stats else { return 0 }
        let cpuDelta = Double((cpu.cpu_usage.total_usage) - (pre.cpu_usage.total_usage))
        let systemDelta = Double((cpu.system_cpu_usage ?? 0) - (pre.system_cpu_usage ?? 0))
        return Formatters.calculateCpuPercent(cpuDelta: cpuDelta, systemDelta: systemDelta, cpuCount: cpu.online_cpus ?? 1)
    }

    private var cpuValue: String {
        guard stats != nil else { return "—" }
        return Formatters.formatPercent(cpuPercent)
    }

    private var memoryPercent: Double {
        guard let stats = stats, let mem = stats.memory_stats, (mem.limit ?? 0) > 0 else { return 0 }
        let usage = mem.usage ?? 0
        let cache = mem.stats?.cache ?? 0
        let finalUsage = Double(max(0, usage - cache))
        return (finalUsage / Double(mem.limit ?? 1)) * 100
    }

    private var memoryValue: String {
        guard let stats = stats, let mem = stats.memory_stats else { return "—" }
        let usage = mem.usage ?? 0
        let cache = mem.stats?.cache ?? 0
        let finalUsage = Double(max(0, usage - cache))
        return Formatters.formatBytes(finalUsage, decimals: 1)
    }

    private var networkValue: String {
        guard let stats = stats, let networks = stats.networks else { return "—" }
        let rx = Double(networks.values.reduce(0) { $0 + $1.rx_bytes })
        let tx = Double(networks.values.reduce(0) { $0 + $1.tx_bytes })
        return "\(Formatters.formatBytes(rx)) / \(Formatters.formatBytes(tx))"
    }

    private var pidsValue: String {
        guard let stats = stats, let pids = stats.pids_stats?.current else { return "—" }
        return "\(pids)"
    }

    private func actionIconButton(action: ContainerAction, color: Color) -> some View {
        Button {
            onAction(action)
        } label: {
            Image(systemName: action.symbolName)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(color)
                .frame(width: 40, height: AppTheme.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action.displayName)
    }
}
