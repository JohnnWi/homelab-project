import SwiftUI

struct ProxmoxClusterResourcesView: View {
    let instanceId: UUID

    enum ResourceFilter: String, CaseIterable, Identifiable {
        case all, nodes, vms, lxcs, storage, running, stopped

        var id: String { rawValue }
    }

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var resources: [ProxmoxClusterResource] = []
    @State private var state: LoadableState<Void> = .idle
    @State private var searchQuery = ""
    @State private var selectedFilter: ResourceFilter = .all

    private let proxmoxColor = ServiceType.proxmox.colors.primary

    // MARK: - Filtered Resources

    private var filteredResources: [ProxmoxClusterResource] {
        resources.filter { resource in
            // Filter by type
            let typeMatch: Bool = {
                switch selectedFilter {
                case .all: return true
                case .nodes: return resource.isNode
                case .vms: return resource.isQemu && !resource.isTemplate
                case .lxcs: return resource.isLXC && !resource.isTemplate
                case .storage: return resource.isStorage
                case .running: return resource.isRunning && !resource.isTemplate
                case .stopped: return !resource.isRunning && !resource.isTemplate
                }
            }()

            // Filter by search
            let searchMatch: Bool = {
                guard !searchQuery.isEmpty else { return true }
                let query = searchQuery.lowercased()
                let nameMatch = (resource.name ?? "").lowercased().contains(query)
                let nodeMatch = (resource.node ?? "").lowercased().contains(query)
                let vmidMatch = resource.vmid.map { "\($0)".contains(query) } ?? false
                let storageMatch = (resource.storage ?? "").lowercased().contains(query)
                return nameMatch || nodeMatch || vmidMatch || storageMatch
            }()

            return typeMatch && searchMatch
        }
        .sorted { a, b in
            // Sort by type priority, then name/vmid
            let typeOrder = { (r: ProxmoxClusterResource) -> Int in
                if r.isNode { return 0 }
                if r.isQemu { return 1 }
                if r.isLXC { return 2 }
                if r.isStorage { return 3 }
                return 4
            }
            let orderA = typeOrder(a)
            let orderB = typeOrder(b)
            if orderA != orderB { return orderA < orderB }
            return (a.name ?? "").localizedCaseInsensitiveCompare(b.name ?? "") == .orderedAscending
        }
    }

    // MARK: - Summary Stats

    private var totalNodes: Int { resources.filter(\.isNode).count }
    private var runningVMs: Int { resources.filter { $0.isQemu && $0.isRunning && !$0.isTemplate }.count }
    private var runningLXCs: Int { resources.filter { $0.isLXC && $0.isRunning && !$0.isTemplate }.count }
    private var totalStorageUsed: Int64 { resources.filter(\.isStorage).reduce(0) { $0 + ($1.disk ?? 0) } }
    private var totalStorageCapacity: Int64 { resources.filter(\.isStorage).reduce(0) { $0 + ($1.maxdisk ?? 0) } }
    private var onlineNodes: Int { resources.filter { $0.isNode && $0.isRunning }.count }

    // MARK: - Grouped Resources

    private var groupedResources: [(sectionTitle: String, resources: [ProxmoxClusterResource])] {
        let groups = filteredResources.reduce(into: [String: [ProxmoxClusterResource]]()) { result, resource in
            let key: String = {
                if resource.isNode { return localizer.t.proxmoxNodes }
                if resource.isQemu { return localizer.t.proxmoxVMs }
                if resource.isLXC { return localizer.t.proxmoxContainers }
                if resource.isStorage { return localizer.t.proxmoxStorage }
                return localizer.t.proxmoxResources
            }()
            result[key, default: []].append(resource)
        }

        let order: [String] = [
            localizer.t.proxmoxNodes,
            localizer.t.proxmoxVMs,
            localizer.t.proxmoxContainers,
            localizer.t.proxmoxStorage,
            localizer.t.proxmoxResources
        ]

        return order.compactMap { key in
            guard let items = groups[key], !items.isEmpty else { return nil }
            return (sectionTitle: key, resources: items)
        }
    }

    // MARK: - Body

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .proxmox,
            instanceId: instanceId,
            state: state,
            onRefresh: fetchResources
        ) {
            // Header
            clusterHeader

            // Summary cards
            summaryCardsSection

            // Search & Filter
            searchAndFilterSection

            // Resource list
            if filteredResources.isEmpty && !searchQuery.isEmpty {
                emptySearchView
            } else if filteredResources.isEmpty {
                emptyStateView
            } else {
                resourceListSection
            }
        }
        .navigationTitle(localizer.t.proxmoxClusterResources)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: ProxmoxRoute.self) { route in
            switch route {
            case .nodeDetail(let instanceId, let nodeName):
                ProxmoxNodeDetailView(instanceId: instanceId, nodeName: nodeName)
            case .guestDetail(let instanceId, let nodeName, let vmid, let guestType):
                ProxmoxGuestDetailView(instanceId: instanceId, nodeName: nodeName, vmid: vmid, guestType: guestType)
            case .storageContent(let instanceId, let nodeName, let storageName, let storageType):
                ProxmoxStorageContentView(instanceId: instanceId, nodeName: nodeName, storageName: storageName, storageType: storageType)
            case .firewall(let instanceId, let scope):
                ProxmoxFirewallView(instanceId: instanceId, scope: scope.toScope)
            case .network(let instanceId, let nodeName):
                ProxmoxNetworkView(instanceId: instanceId, nodeName: nodeName)
            case .services(let instanceId, let nodeName):
                ProxmoxServicesView(instanceId: instanceId, nodeName: nodeName)
            case .taskLog(let instanceId, let nodeName, let task):
                ProxmoxTaskLogView(instanceId: instanceId, nodeName: nodeName, task: task)
            case .ceph(let instanceId, let nodeName):
                ProxmoxCephView(instanceId: instanceId, nodeName: nodeName)
            case .createGuest(let instanceId, let preferredNode):
                ProxmoxCreateGuestView(instanceId: instanceId, preferredNode: preferredNode)
            default:
                EmptyView()
            }
        }
        .task { await fetchResources() }
    }

    // MARK: - Cluster Header

    private var clusterHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(icon: "chart.bar.fill", tint: proxmoxColor, size: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(localizer.t.proxmoxClusterResources)
                        .font(.body.weight(.semibold))
                    Text(String(format: "%@: %d", localizer.t.proxmoxClusterHealth, resources.isEmpty ? 0 : resources.count))
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }

                Spacer()

                ToneBadge(tone: onlineNodes == totalNodes && totalNodes > 0 ? .ok : .error, label: "\(onlineNodes)/\(totalNodes)")
            }
        }
    }

    // MARK: - Summary Cards

    private var summaryCardsSection: some View {
        LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
            summaryCard(
                icon: "server.rack",
                label: localizer.t.proxmoxNodes,
                value: "\(totalNodes)",
                subtitle: String(format: "%@: %@", localizer.t.proxmoxRunning, "\(onlineNodes)"),
                color: proxmoxColor
            )
            summaryCard(
                icon: "desktopcomputer",
                label: localizer.t.proxmoxVMs,
                value: "\(runningVMs)",
                subtitle: localizer.t.proxmoxRunning,
                color: AppTheme.info
            )
            summaryCard(
                icon: "shippingbox.fill",
                label: localizer.t.proxmoxContainers,
                value: "\(runningLXCs)",
                subtitle: localizer.t.proxmoxRunning,
                color: AppTheme.running
            )
            summaryCard(
                icon: "externaldrive.fill",
                label: localizer.t.proxmoxStorage,
                value: Formatters.formatBytes(Double(totalStorageUsed)),
                subtitle: totalStorageCapacity > 0 ? String(format: "/ %@", Formatters.formatBytes(Double(totalStorageCapacity))) : "",
                color: AppTheme.paused
            )
        }
    }

    private func summaryCard(icon: String, label: String, value: String, subtitle: String, color: Color) -> some View {
        MetricTile(label: label.sentenceCased(), value: value, detail: subtitle.isEmpty ? nil : subtitle, icon: icon, tint: color)
    }

    // MARK: - Search & Filter

    private var searchAndFilterSection: some View {
        VStack(spacing: 10) {
            // Search field
            SearchField(prompt: localizer.t.proxmoxSearchPrompt, text: $searchQuery)

            // Filter chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ResourceFilter.allCases) { filter in
                        filterChip(
                            label: filterLabel(for: filter),
                            icon: filterIcon(for: filter),
                            isSelected: selectedFilter == filter,
                            color: proxmoxColor
                        ) {
                            withAnimation(AppTheme.motion) {
                                selectedFilter = filter
                                HapticManager.light()
                            }
                        }
                    }
                }
            }
        }
    }

    private func filterLabel(for filter: ResourceFilter) -> String {
        switch filter {
        case .all: return localizer.t.proxmoxFilterAll
        case .nodes: return localizer.t.proxmoxFilterNodes
        case .vms: return localizer.t.proxmoxFilterVMs
        case .lxcs: return localizer.t.proxmoxFilterLXCs
        case .storage: return localizer.t.proxmoxFilterStorage
        case .running: return localizer.t.proxmoxFilterRunning
        case .stopped: return localizer.t.proxmoxFilterStopped
        }
    }

    private func filterIcon(for filter: ResourceFilter) -> String {
        switch filter {
        case .all: return "list.bullet"
        case .nodes: return "server.rack"
        case .vms: return "desktopcomputer"
        case .lxcs: return "shippingbox.fill"
        case .storage: return "externaldrive.fill"
        case .running: return "play.circle.fill"
        case .stopped: return "stop.circle.fill"
        }
    }

    private func filterChip(label: String, icon: String, isSelected: Bool, color: Color, action: @escaping () -> Void) -> some View {
        FilterChip(title: label, icon: icon, iconTint: color, selected: isSelected, tint: proxmoxColor, action: action)
    }

    // MARK: - Resource List

    private var resourceListSection: some View {
        ForEach(groupedResources, id: \.sectionTitle) { group in
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(group.sectionTitle.sentenceCased())
                        .sectionLabel()
                    Spacer()
                    Text("\(group.resources.count)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                }

                VStack(spacing: 0) {
                    ForEach(Array(group.resources.enumerated()), id: \.element.id) { index, resource in
                        resourceRow(resource)
                        if index < group.resources.count - 1 {
                            Hairline().padding(.leading, 50)
                        }
                    }
                }
                .panelSurface()
            }
        }
    }

    private func resourceRow(_ resource: ProxmoxClusterResource) -> some View {
        Group {
            if resource.isNode {
                nodeRow(resource)
            } else if resource.isQemu || resource.isLXC {
                guestRow(resource)
            } else if resource.isStorage {
                storageRow(resource)
            } else {
                unknownRow(resource)
            }
        }
    }

    // MARK: - Node Row

    private func nodeRow(_ resource: ProxmoxClusterResource) -> some View {
        Group {
            if let nodeName = resource.node, !nodeName.isEmpty {
                NavigationLink(value: ProxmoxRoute.nodeDetail(instanceId: instanceId, nodeName: nodeName)) {
                    nodeRowContent(resource, nodeName: nodeName)
                }
                .buttonStyle(.plain)
            } else {
                nodeRowContent(resource, nodeName: localizer.t.proxmoxUnknown)
            }
        }
    }

    private func nodeRowContent(_ resource: ProxmoxClusterResource, nodeName: String) -> some View {
        resourceRow(
            title: nodeName,
            detail: resource.isRunning ? localizer.t.proxmoxNodeOnline : localizer.t.proxmoxNodeOffline,
            icon: "server.rack",
            tone: resource.isRunning ? .ok : .error,
            figures: resource.isRunning ? [loadText(localizer.t.proxmoxCpuLabel, resource.cpuPercent), loadText(localizer.t.proxmoxRamLabel, resource.memPercent)] : []
        )
    }

    private func loadText(_ label: String, _ percent: Double) -> String {
        "\(label) \(String(format: "%.0f%%", percent))"
    }

    private func resourceRow(title: String, detail: String, icon: String, tone: StatusTone, figures: [String]) -> some View {
        PanelRow(title: title, detail: detail) {
            IconTile(icon: icon, tint: tone == .ok ? proxmoxColor : tone.color)
        } trailing: {
            VStack(alignment: .trailing, spacing: 2) {
                ForEach(figures, id: \.self) { figure in
                    Text(figure)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AppTheme.padding)
        .padding(.vertical, 4)
    }

    // MARK: - Guest Row (VM/LXC)

    private func guestRow(_ resource: ProxmoxClusterResource) -> some View {
        Group {
            if let nodeName = resource.node, !nodeName.isEmpty, let vmid = resource.vmid {
                let guestType: ProxmoxGuestType = resource.isQemu ? .qemu : .lxc
                NavigationLink(value: ProxmoxRoute.guestDetail(instanceId: instanceId, nodeName: nodeName, vmid: vmid, guestType: guestType)) {
                    guestRowContent(resource, guestType: guestType)
                }
                .buttonStyle(.plain)
            } else {
                let guestType: ProxmoxGuestType = resource.isQemu ? .qemu : .lxc
                guestRowContent(resource, guestType: guestType)
            }
        }
    }

    private func guestRowContent(_ resource: ProxmoxClusterResource, guestType: ProxmoxGuestType) -> some View {
        resourceRow(
            title: resource.vmid.map { "\(resource.displayName) #\($0)" } ?? resource.displayName,
            detail: [resource.isRunning ? localizer.t.proxmoxRunning : localizer.t.proxmoxStopped, resource.node].compactMap { $0 }.joined(separator: " · "),
            icon: resource.isQemu ? "desktopcomputer" : "shippingbox",
            tone: resource.isRunning ? .ok : .unknown,
            figures: resource.isRunning ? [loadText(localizer.t.proxmoxCpuLabel, resource.cpuPercent), loadText(localizer.t.proxmoxRamLabel, resource.memPercent)] : []
        )
    }

    // MARK: - Storage Row

    private func storageRow(_ resource: ProxmoxClusterResource) -> some View {
        Group {
            if let storageName = resource.storage, !storageName.isEmpty {
                NavigationLink(value: ProxmoxRoute.storageContent(instanceId: instanceId, nodeName: resource.node ?? "", storageName: storageName, storageType: resource.plugintype)) {
                    storageRowContent(resource, storageName: storageName)
                }
                .buttonStyle(.plain)
            } else {
                storageRowContent(resource, storageName: localizer.t.proxmoxUnknown)
            }
        }
    }

    private func storageRowContent(_ resource: ProxmoxClusterResource, storageName: String) -> some View {
        let percent: Double? = {
            guard let used = resource.disk, let total = resource.maxdisk, total > 0 else { return nil }
            return Double(used) / Double(total) * 100
        }()

        return VStack(spacing: 0) {
            resourceRow(
                title: storageName,
                detail: [resource.isRunning ? localizer.t.proxmoxRunning : localizer.t.proxmoxStopped, resource.node].compactMap { $0 }.joined(separator: " · "),
                icon: "externaldrive",
                tone: resource.isRunning ? .ok : .unknown,
                figures: [resource.storageUsageText]
            )
            if let percent {
                Meter(percent: percent, fill: AppTheme.capacityColor(percent, normal: proxmoxColor), height: 4)
                    .padding(.horizontal, AppTheme.padding)
                    .padding(.bottom, AppTheme.innerPadding)
            }
        }
    }

    // MARK: - Unknown Row

    private func unknownRow(_ resource: ProxmoxClusterResource) -> some View {
        resourceRow(
            title: resource.displayName,
            detail: resource.type ?? localizer.t.proxmoxUnknown,
            icon: "questionmark",
            tone: .unknown,
            figures: []
        )
    }

    // MARK: - Resource Bar

    // MARK: - Empty States

    private var emptySearchView: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(AppTheme.textMuted)
            Text(String(format: localizer.t.proxmoxNoSearchResults, localizer.t.proxmoxResourceType))
                .font(.subheadline)
                .foregroundStyle(AppTheme.textMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .panelSurface()
    }

    private var emptyStateView: some View {
        StateMessage(icon: "chart.bar", title: localizer.t.proxmoxNoResources, message: localizer.t.proxmoxNoResourcesDescription)
    }

    // MARK: - Data Fetching

    private func fetchResources() async {
        state = .loading
        guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else {
            state = .error(.notConfigured)
            return
        }

        do {
            resources = try await client.getClusterResources()
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}

// MARK: - Helpers Extension

extension ProxmoxClusterResource {
    var displayName: String {
        name ?? {
            if let vmid { return "VM \(vmid)" }
            if let storage { return storage }
            if let node { return node }
            return resourceId
        }()
    }

    var cpuPercent: Double {
        guard let cpu else { return 0 }
        return cpu * 100
    }

    var memPercent: Double {
        guard let mem, let maxmem, maxmem > 0 else { return 0 }
        return Double(mem) / Double(maxmem) * 100
    }

    var storageUsageText: String {
        guard let disk, let maxdisk else { return "-" }
        return "\(Formatters.formatBytes(Double(disk))) / \(Formatters.formatBytes(Double(maxdisk)))"
    }
}
