import SwiftUI

struct PatchmonDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer


    @State private var selectedInstanceId: UUID
    @State private var hosts: [PatchmonHost] = []
    @State private var hostGroups: [String] = []
    @State private var selectedGroup: String? = nil
    @State private var state: LoadableState<Void> = .idle


    private let patchmonColor = ServiceType.patchmon.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .patchmon,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchHosts
        ) {
            overviewCard
            hostGroupFilter

            if hosts.isEmpty && !state.isLoading {
                emptyState
            } else {
                ForEach(hosts) { host in
                    hostCard(host)
                        .transition(.opacity)
                }
            }
        }
        .navigationTitle(localizer.t.servicePatchmon)
        .task(id: selectedInstanceId) {
            await fetchHosts(showLoading: hosts.isEmpty)
        }

        .navigationDestination(for: PatchmonHostRoute.self) { route in
            PatchmonHostDetailView(
                instanceId: route.instanceId,
                host: route.host,
                onHostDeleted: { deletedHostId in
                    hosts.removeAll { $0.id == deletedHostId }
                    Task { await fetchHosts(showLoading: false) }
                }
            )
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .patchmon)
        selectedGroup = nil
        hostGroups = []
        hosts = []
    }

    private var overviewCard: some View {
        let securityTotal = hosts.reduce(0) { $0 + $1.securityUpdatesCount }
        let updatesTotal = hosts.reduce(0) { $0 + $1.updatesCount }
        let rebootTotal = hosts.filter(\.needsReboot).count
        return LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
            MetricTile(label: localizer.t.patchmonHosts, value: "\(hosts.count)", icon: "server.rack", tint: patchmonColor)
            MetricTile(
                label: localizer.t.patchmonSecurity,
                value: "\(securityTotal)",
                icon: "shield.lefthalf.filled",
                tint: securityTotal > 0 ? AppTheme.danger : AppTheme.running
            )
            MetricTile(
                label: localizer.t.patchmonUpdates,
                value: "\(updatesTotal)",
                icon: "arrow.up.circle",
                tint: updatesTotal > 0 ? AppTheme.info : AppTheme.running
            )
            MetricTile(
                label: localizer.t.patchmonReboot,
                value: "\(rebootTotal)",
                icon: "arrow.clockwise",
                tint: rebootTotal > 0 ? AppTheme.warning : AppTheme.running
            )
        }
    }

    private var hostGroupFilter: some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.patchmonHostGroups).sectionLabel()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppTheme.tileSpacing) {
                    groupChip(title: localizer.t.patchmonAllGroups, value: nil)
                    ForEach(hostGroups, id: \.self) { group in
                        groupChip(title: group, value: group)
                    }
                }
            }
        }
    }

    private func groupChip(title: String, value: String?) -> some View {
        FilterChip(title: title, selected: selectedGroup == value, tint: patchmonColor) {
            guard selectedGroup != value else { return }
            HapticManager.light()
            withAnimation(AppTheme.motion) {
                selectedGroup = value
            }
            Task { await fetchHosts(showLoading: false) }
        }
    }

    private func hostCard(_ host: PatchmonHost) -> some View {
        NavigationLink(value: PatchmonHostRoute(instanceId: selectedInstanceId, host: host)) {
            HomelabPanel(spacing: AppTheme.innerPadding) {
                PanelRow(title: host.displayName, detail: hostSummary(host)) {
                    StatusMark(tone: host.isActive ? .ok : .warning, label: statusText(host.status))
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                        .accessibilityHidden(true)
                }

                HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                    infoCell(label: localizer.t.patchmonSecurity, value: "\(host.securityUpdatesCount)")
                    infoCell(label: localizer.t.patchmonUpdates, value: "\(host.updatesCount)")
                    infoCell(label: localizer.t.patchmonPackages, value: "\(host.totalPackages)")
                }

                if host.securityUpdatesCount > 0 || host.needsReboot {
                    HStack(spacing: AppTheme.tileSpacing) {
                        if host.securityUpdatesCount > 0 {
                            ToneBadge(tone: .error, label: localizer.t.patchmonSecurity)
                        }
                        if host.needsReboot {
                            ToneBadge(tone: .warning, label: localizer.t.patchmonReboot)
                        }
                    }
                }

                if let lastUpdate = host.lastUpdate, !lastUpdate.isEmpty {
                    Text("\(localizer.t.patchmonLastUpdate): \(Formatters.formatDate(lastUpdate))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint(localizer.t.patchmonOpenDetails)
    }

    private func infoCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(AppTheme.text)
            Text(label)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    private func hostSummary(_ host: PatchmonHost) -> String {
        var parts: [String] = []
        if !host.ip.isEmpty {
            parts.append(host.ip)
        }
        let os = [host.osType, host.osVersion]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if !os.isEmpty {
            parts.append(os)
        }
        return parts.isEmpty ? host.hostname : parts.joined(separator: " · ")
    }

    private func statusText(_ value: String) -> String {
        switch value.lowercased() {
        case "active":
            return localizer.t.patchmonStatusActive
        case "pending":
            return localizer.t.patchmonStatusPending
        default:
            return value.capitalized
        }
    }

    private var emptyState: some View {
        StateMessage(
            icon: "shippingbox",
            title: selectedGroup == nil ? localizer.t.patchmonNoHosts : localizer.t.patchmonNoHostsInGroup
        )
    }

    private func fetchHosts() async {
        await fetchHosts(showLoading: true)
    }

    private func fetchHosts(showLoading: Bool) async {
        do {
            guard let client = await servicesStore.patchmonClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }

            let cached = await client.peekHosts(hostGroup: selectedGroup)
            if let cached, hosts.isEmpty {
                applyHostsResponse(cached, animated: false)
                state = .loaded(())
            }

            if (showLoading || hosts.isEmpty) && cached == nil {
                state = .loading
            }

            let response = try await client.getHosts(hostGroup: selectedGroup)
            applyHostsResponse(response, animated: true)
            state = .loaded(())
        } catch let apiError as APIError {
            if hosts.isEmpty {
                state = .error(apiError)
            } else {
                state = .loaded(())
            }
        } catch {
            if hosts.isEmpty {
                state = .error(.custom(error.localizedDescription))
            } else {
                state = .loaded(())
            }
        }
    }

    private func applyHostsResponse(_ response: PatchmonHostsResponse, animated: Bool) {
        let sortedHosts = response.hosts.sorted {
            if $0.securityUpdatesCount != $1.securityUpdatesCount {
                return $0.securityUpdatesCount > $1.securityUpdatesCount
            }
            if $0.updatesCount != $1.updatesCount {
                return $0.updatesCount > $1.updatesCount
            }
            return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }

        let update = {
            hosts = sortedHosts
            updateHostGroups(from: response)
        }

        if animated {
            withAnimation(AppTheme.motion) {
                update()
            }
        } else {
            update()
        }
    }

    private func updateHostGroups(from response: PatchmonHostsResponse) {
        let serverGroups = response.filteredByGroups ?? []
        let hostDiscovered = response.hosts.flatMap { host in
            host.hostGroups.map(\.name).filter { !$0.isEmpty }
        }
        let merged = Set(hostGroups).union(serverGroups).union(hostDiscovered)
        hostGroups = merged.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

struct PatchmonHostRoute: Hashable {
    let instanceId: UUID
    let host: PatchmonHost
}
