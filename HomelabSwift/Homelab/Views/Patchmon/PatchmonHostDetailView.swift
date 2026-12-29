import SwiftUI

struct PatchmonHostDetailView: View {
    let instanceId: UUID
    let host: PatchmonHost
    var onHostDeleted: ((String) -> Void)? = nil

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.dismiss) private var dismiss


    @State private var selectedTab: PatchmonDetailTab = .overview
    @State private var tabStates: [PatchmonDetailTab: LoadableState<Void>] = [:]

    @State private var hostInfo: PatchmonHostInfo?
    @State private var hostStats: PatchmonHostStats?
    @State private var hostSystem: PatchmonHostSystem?
    @State private var hostNetwork: PatchmonHostNetwork?
    @State private var hostPackages: PatchmonPackagesResponse?
    @State private var hostReports: PatchmonReportsResponse?
    @State private var hostAgentQueue: PatchmonAgentQueueResponse?
    @State private var hostNotes: PatchmonNotesResponse?
    @State private var hostIntegrations: PatchmonIntegrationsResponse?

    @State private var updatesOnlyPackages = true
    @State private var packageVisibleCount = 150
    @State private var showDeleteConfirmation = false
    @State private var deleteErrorMessage: String?
    @State private var isDeletingHost = false
    @State private var transitionForward = true


    private let patchmonColor = ServiceType.patchmon.colors.primary

    var body: some View {
        ScrollView {
            LazyVStack(spacing: AppTheme.gridSpacing) {
                headerCard
                tabSelector
                contentForSelectedTab
                deleteHostCard
            }
            .padding(AppTheme.padding)
        }
        .refreshable {
            await load(tab: selectedTab, force: true)
        }
        .navigationTitle(currentHostTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    HapticManager.light()
                    showDeleteConfirmation = true
                } label: {
                    if isDeletingHost {
                        ProgressView()
                            .tint(AppTheme.danger)
                    } else {
                        Image(systemName: "trash")
                    }
                }
                .disabled(isDeletingHost)
                .accessibilityLabel(localizer.t.delete)
            }
        }
        .confirmationDialog(localizer.t.delete, isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button(localizer.t.delete, role: .destructive) {
                Task { await deleteHost() }
            }
            Button(localizer.t.cancel, role: .cancel) { }
        } message: {
            Text(currentHostTitle)
        }
        .alert(localizer.t.error, isPresented: .init(
            get: { deleteErrorMessage != nil },
            set: { if !$0 { deleteErrorMessage = nil } }
        )) {
            Button(localizer.t.done) { deleteErrorMessage = nil }
        } message: {
            Text(deleteErrorMessage ?? "")
        }
        .task(id: host.id) {
            await preloadIntegrationsAvailability()
        }
        .task(id: selectedTab) {
            await load(tab: selectedTab)
        }
    }

    private var currentHostTitle: String {
        hostInfo?.friendlyName.isEmpty == false ? (hostInfo?.friendlyName ?? host.displayName) : host.displayName
    }

    private var headerCard: some View {
        HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(currentHostTitle)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                    Text(hostInfo?.hostname.isEmpty == false ? (hostInfo?.hostname ?? host.hostname) : host.hostname)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                    Text(hostInfo?.ip.isEmpty == false ? (hostInfo?.ip ?? host.ip) : host.ip)
                        .font(.footnote.monospaced())
                        .foregroundStyle(AppTheme.textMuted)
                }
                Spacer()
                statusBadge(status: host.status)
            }

            HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                statPill(value: "\(host.securityUpdatesCount)", label: localizer.t.patchmonSecurity)
                statPill(value: "\(host.updatesCount)", label: localizer.t.patchmonUpdates)
                statPill(value: "\(host.totalPackages)", label: localizer.t.patchmonPackages)
            }
            .fixedSize(horizontal: false, vertical: true)

            if host.needsReboot {
                Notice(tone: .warning, text: localizer.t.patchmonReboot)
            }

            if let groups = resolvedGroups, !groups.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppTheme.tileSpacing) {
                        ForEach(groups, id: \.self) { group in
                            Tag(group)
                        }
                    }
                }
            }
        }
    }

    private var tabSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing) {
                ForEach(availableTabs) { tab in
                    FilterChip(title: tab.title(localizer.translations), selected: selectedTab == tab, tint: patchmonColor) {
                        guard selectedTab != tab else { return }
                        HapticManager.light()
                        let currentIndex = availableTabs.firstIndex(of: selectedTab) ?? 0
                        let nextIndex = availableTabs.firstIndex(of: tab) ?? currentIndex
                        transitionForward = nextIndex >= currentIndex
                        withAnimation(AppTheme.motion) {
                            selectedTab = tab
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var contentForSelectedTab: some View {
        Group {
            switch state(for: selectedTab) {
            case .error(let apiError):
                errorCard(apiError: apiError, tab: selectedTab)
            default:
                switch selectedTab {
                case .overview:
                    overviewTab
                case .system:
                    systemTab
                case .network:
                    networkTab
                case .packages:
                    packagesTab
                case .reports:
                    reportsTab
                case .agent:
                    agentTab
                case .notes:
                    notesTab
                case .integrations:
                    integrationsTab
                }
            }
        }
        .id(selectedTab)
        .transition(
            .asymmetric(
                insertion: .move(edge: transitionForward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: transitionForward ? .leading : .trailing).combined(with: .opacity)
            )
        )
        .animation(AppTheme.motion, value: selectedTab)
    }

    private var overviewTab: some View {
        VStack(spacing: AppTheme.gridSpacing) {
            if let stats = hostStats {
                LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                    statPill(value: "\(stats.totalInstalledPackages)", label: localizer.t.patchmonPackages)
                    statPill(value: "\(stats.outdatedPackages)", label: localizer.t.patchmonUpdates)
                    statPill(value: "\(stats.securityUpdates)", label: localizer.t.patchmonSecurity)
                    statPill(value: "\(stats.totalRepos)", label: localizer.t.patchmonRepositories)
                }
            }

            if let info = hostInfo {
                detailCard {
                    detailRow(title: localizer.t.detailHostname, value: info.hostname)
                    detailRow(title: localizer.t.detailId, value: info.id)
                    detailRow(title: localizer.t.patchmonArchitecture, value: [info.osType, info.osVersion].filter { !$0.isEmpty }.joined(separator: " "))
                    detailRow(title: localizer.t.detailNetwork, value: info.ip)
                    if let machineId = info.machineId, !machineId.isEmpty {
                        detailRow(title: localizer.t.patchmonMachineId, value: machineId)
                    }
                    if let agentVersion = info.agentVersion, !agentVersion.isEmpty {
                        detailRow(title: localizer.t.patchmonAgentVersion, value: agentVersion)
                    }
                }
            }

            if hostInfo == nil && hostStats == nil {
                loadingCard
            }
        }
    }

    private var systemTab: some View {
        VStack(spacing: AppTheme.gridSpacing) {
            if let system = hostSystem {
                detailCard {
                    detailRow(title: localizer.t.patchmonArchitecture, value: system.architecture)
                    detailRow(title: localizer.t.patchmonKernel, value: system.kernelVersion)
                    detailRow(title: localizer.t.patchmonInstalledKernel, value: system.installedKernelVersion)
                    detailRow(title: localizer.t.patchmonUptime, value: system.systemUptime)
                    detailRow(title: localizer.t.portainerCpus, value: system.cpuModel)
                    detailRow(title: localizer.t.patchmonCores, value: system.cpuCores.map(String.init))
                    detailRow(title: localizer.t.detailMemory, value: system.ramInstalled)
                    detailRow(title: localizer.t.patchmonSwap, value: system.swapSize)
                    if let load = system.loadAverage {
                        let value = String(format: "%.2f / %.2f / %.2f", load.oneMinute, load.fiveMinutes, load.fifteenMinutes)
                        detailRow(title: localizer.t.patchmonLoadAverage, value: value)
                    }
                    if let reason = system.rebootReason, !reason.isEmpty {
                        detailRow(title: localizer.t.patchmonReboot, value: reason)
                    }
                }

                if !system.diskDetails.isEmpty {
                    HomelabPanel(spacing: AppTheme.innerPadding) {
                        ForEach(system.diskDetails) { disk in
                            VStack(alignment: .leading, spacing: 4) {
                                if let percent = Double(disk.usePercent.filter { $0.isNumber || $0 == "." }) {
                                    MeterRow(label: disk.mountedOn, percent: percent, icon: "internaldrive", detail: "\(disk.used) / \(disk.size)", accent: patchmonColor, capacity: true)
                                } else {
                                    KeyValueRow(label: disk.mountedOn, value: "\(disk.used) / \(disk.size)")
                                }
                                Text(disk.filesystem)
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                        }
                    }
                }
            } else {
                loadingCard
            }
        }
    }

    private var networkTab: some View {
        VStack(spacing: AppTheme.gridSpacing) {
            if let network = hostNetwork {
                detailCard {
                    detailRow(title: localizer.t.patchmonGateway, value: network.gatewayIP)
                    detailRow(title: localizer.t.patchmonDnsServers, value: network.dnsServers.joined(separator: ", "))
                    detailRow(title: localizer.t.detailNetwork, value: network.ip)
                }

                if !network.networkInterfaces.isEmpty {
                    HomelabPanel(title: localizer.t.patchmonInterfaces, icon: "network", accent: patchmonColor) {
                        PanelRows(network.networkInterfaces) { iface in
                            PanelRow(title: iface.name, detail: iface.mac) {
                                Text(iface.ip)
                                    .font(.footnote.monospaced())
                                    .foregroundStyle(AppTheme.text)
                            }
                        }
                    }
                }
            } else {
                loadingCard
            }
        }
    }

    private var packagesTab: some View {
        VStack(spacing: AppTheme.gridSpacing) {
            HStack(spacing: AppTheme.tileSpacing) {
                FilterChip(title: localizer.t.patchmonUpdatesOnly, selected: updatesOnlyPackages, tint: patchmonColor) {
                    updatesOnlyPackages = true
                    packageVisibleCount = 150
                    tabStates[.packages] = .idle
                    Task { await load(tab: .packages, force: true) }
                }
                FilterChip(title: localizer.t.patchmonShowAllPackages, selected: !updatesOnlyPackages, tint: patchmonColor) {
                    updatesOnlyPackages = false
                    packageVisibleCount = 150
                    tabStates[.packages] = .idle
                    Task { await load(tab: .packages, force: true) }
                }
                Spacer()
            }

            if let packages = hostPackages?.packages {
                if packages.isEmpty {
                    emptyData(updatesOnlyPackages ? localizer.t.patchmonNoUpdatesAvailable : localizer.t.patchmonNoPackages)
                } else {
                    let visibleCount = min(packageVisibleCount, packages.count)
                    LazyVStack(spacing: 0) {
                        ForEach(packages.prefix(visibleCount), id: \.id) { pkg in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: AppTheme.tileSpacing) {
                                    Text(pkg.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(AppTheme.text)
                                    Spacer()
                                    if pkg.isSecurityUpdate {
                                        ToneBadge(tone: .error, label: localizer.t.patchmonSecurity)
                                    }
                                }
                                Text("\(pkg.currentVersion ?? "—") → \(pkg.availableVersion ?? "—")")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(AppTheme.textMuted)
                                if let description = pkg.description, !description.isEmpty {
                                    Text(description)
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                        .lineLimit(2)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, AppTheme.innerPadding)
                            Hairline()
                        }

                        if packages.count > visibleCount {
                            Button {
                                HapticManager.light()
                                packageVisibleCount += 150
                            } label: {
                                Text(verbatim: "+\(packages.count - visibleCount)")
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(AppTheme.accent)
                                    .frame(maxWidth: .infinity, minHeight: AppTheme.minTarget)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, AppTheme.padding)
                    .panelSurface()
                }
            } else {
                loadingCard
            }
        }
    }

    private var reportsTab: some View {
        VStack(spacing: AppTheme.gridSpacing) {
            if let reports = hostReports?.reports {
                if reports.isEmpty {
                    emptyData(localizer.t.patchmonNoReports)
                } else {
                    ForEach(reports, id: \.id) { report in
                        HomelabPanel(spacing: 0) {
                            HStack {
                                StatusMark(tone: report.status.lowercased() == "success" ? .ok : .error, label: report.status.capitalized)
                                Spacer()
                                if let date = report.date {
                                    Text(Formatters.formatDate(date))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                            .padding(.bottom, 4)
                            KeyValueRow(label: localizer.t.patchmonPackages, value: "\(report.totalPackages)")
                            KeyValueRow(label: localizer.t.patchmonUpdates, value: "\(report.outdatedPackages)")
                            KeyValueRow(label: localizer.t.patchmonSecurity, value: "\(report.securityUpdates)")
                            if let exec = report.executionTimeSeconds {
                                KeyValueRow(label: localizer.t.patchmonExecutionTime, value: String(format: "%.1f s", exec))
                            }
                            if let errorMessage = report.errorMessage, !errorMessage.isEmpty {
                                errorLine(errorMessage)
                            }
                        }
                    }
                }
            } else {
                loadingCard
            }
        }
    }

    private func errorLine(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.caption)
            .foregroundStyle(AppTheme.danger)
    }

    private var agentTab: some View {
        VStack(spacing: AppTheme.gridSpacing) {
            if let queue = hostAgentQueue {
                LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                    statPill(value: "\(queue.queueStatus.waiting)", label: localizer.t.patchmonQueueWaiting)
                    statPill(value: "\(queue.queueStatus.active)", label: localizer.t.patchmonQueueActive)
                    statPill(value: "\(queue.queueStatus.delayed)", label: localizer.t.patchmonQueueDelayed)
                    statPill(value: "\(queue.queueStatus.failed)", label: localizer.t.patchmonQueueFailed)
                }

                if queue.jobHistory.isEmpty {
                    emptyData(localizer.t.patchmonNoJobs)
                } else {
                    HomelabPanel {
                        PanelRows(queue.jobHistory) { job in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(job.jobName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(AppTheme.text)
                                    Spacer()
                                    StatusMark(tone: toneForJobStatus(job.status), label: job.status.capitalized)
                                }
                                if let created = job.createdAt {
                                    Text("\(localizer.t.detailCreated): \(Formatters.formatDate(created))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                if let completed = job.completedAt {
                                    Text("\(localizer.t.done): \(Formatters.formatDate(completed))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                if let errorMessage = job.errorMessage, !errorMessage.isEmpty {
                                    errorLine(errorMessage)
                                }
                            }
                            .padding(.vertical, AppTheme.tileSpacing)
                        }
                    }
                }
            } else {
                loadingCard
            }
        }
    }

    private var notesTab: some View {
        VStack(spacing: 10) {
            if let notes = hostNotes?.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                Text(notes)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppTheme.padding)
                    .panelSurface()
            } else if hostNotes != nil {
                emptyData(localizer.t.patchmonNoNotes)
            } else {
                loadingCard
            }
        }
    }

    private var integrationsTab: some View {
        VStack(spacing: AppTheme.gridSpacing) {
            if let integrations = hostIntegrations?.integrations {
                if integrations.isEmpty {
                    emptyData(localizer.t.patchmonNoIntegrations)
                } else {
                    ForEach(integrations.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }), id: \.self) { key in
                        if let integration = integrations[key] {
                            HomelabPanel(title: key.lowercased() == "docker" ? localizer.t.patchmonDocker : key.capitalized, icon: "puzzlepiece.extension", accent: patchmonColor, spacing: 0) {
                                StatusMark(tone: integration.enabled ? .ok : .unknown, label: integration.enabled ? localizer.t.statusOn : localizer.t.statusOff)
                            } content: {
                                if let description = integration.description, !description.isEmpty {
                                    PanelNote(description)
                                }
                                if integration.enabled {
                                    if let containers = integration.containersCount {
                                        KeyValueRow(label: localizer.t.portainerContainers, value: "\(containers)")
                                    }
                                    if let volumes = integration.volumesCount {
                                        KeyValueRow(label: localizer.t.portainerVolumes, value: "\(volumes)")
                                    }
                                    if let networks = integration.networksCount {
                                        KeyValueRow(label: localizer.t.detailNetwork, value: "\(networks)")
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                loadingCard
            }
        }
    }

    private var resolvedGroups: [String]? {
        if let groups = hostInfo?.hostGroups.map(\.name).filter({ !$0.isEmpty }), !groups.isEmpty {
            return groups
        }
        let groups = host.hostGroups.map(\.name).filter { !$0.isEmpty }
        return groups.isEmpty ? nil : groups
    }

    private var hasDockerIntegration: Bool {
        guard let integrations = hostIntegrations?.integrations else {
            return true
        }
        return integrations["docker"]?.enabled == true
    }

    private var availableTabs: [PatchmonDetailTab] {
        var tabs: [PatchmonDetailTab] = [
            .overview,
            .system,
            .network,
            .packages,
            .reports,
            .agent,
            .notes
        ]
        if hasDockerIntegration {
            tabs.append(.integrations)
        }
        return tabs
    }

    private func state(for tab: PatchmonDetailTab) -> LoadableState<Void> {
        tabStates[tab] ?? .idle
    }

    private func preloadIntegrationsAvailability() async {
        guard hostIntegrations == nil else { return }
        guard let client = await servicesStore.patchmonClient(instanceId: instanceId) else { return }
        if let integrations = try? await client.getHostIntegrations(hostId: host.id) {
            hostIntegrations = integrations
            tabStates[.integrations] = .loaded(())
            if !hasDockerIntegration && selectedTab == .integrations {
                selectedTab = .overview
            }
        }
    }

    private func load(tab: PatchmonDetailTab, force: Bool = false) async {
        if tab == .integrations && !hasDockerIntegration {
            selectedTab = .overview
            return
        }

        if !force, case .loaded = state(for: tab) {
            return
        }

        tabStates[tab] = .loading

        do {
            guard let client = await servicesStore.patchmonClient(instanceId: instanceId) else {
                tabStates[tab] = .error(.notConfigured)
                return
            }

            switch tab {
            case .overview:
                async let info = client.getHostInfo(hostId: host.id)
                async let stats = client.getHostStats(hostId: host.id)
                hostInfo = try await info
                hostStats = try await stats

            case .system:
                hostSystem = try await client.getHostSystem(hostId: host.id)

            case .network:
                hostNetwork = try await client.getHostNetwork(hostId: host.id)

            case .packages:
                hostPackages = try await client.getHostPackages(hostId: host.id, updatesOnly: updatesOnlyPackages)
                packageVisibleCount = 150

            case .reports:
                hostReports = try await client.getHostReports(hostId: host.id)

            case .agent:
                hostAgentQueue = try await client.getHostAgentQueue(hostId: host.id)

            case .notes:
                hostNotes = try await client.getHostNotes(hostId: host.id)

            case .integrations:
                hostIntegrations = try await client.getHostIntegrations(hostId: host.id)
                if !hasDockerIntegration && selectedTab == .integrations {
                    selectedTab = .overview
                }
            }

            tabStates[tab] = .loaded(())
        } catch let apiError as APIError {
            tabStates[tab] = .error(apiError)
        } catch {
            tabStates[tab] = .error(.custom(error.localizedDescription))
        }
    }

    private func detailCard<Content: View>(@ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(spacing: 0, content: content)
    }

    private func detailRow(title: String, value: String?) -> some View {
        KeyValueRow(label: title, value: value.flatMap { $0.isEmpty ? nil : $0 } ?? "—")
            .textSelection(.enabled)
    }

    private func statusBadge(status: String) -> some View {
        ToneBadge(tone: host.isActive ? .ok : .warning, label: status.capitalized)
    }

    private func statPill(value: String, label: String) -> some View {
        MetricTile(label: label, value: value)
    }

    private var loadingCard: some View {
        VStack(spacing: AppTheme.innerPadding) {
            SkeletonRow()
            SkeletonRow()
            SkeletonRow()
        }
        .padding(AppTheme.padding)
        .panelSurface()
        .accessibilityLabel(localizer.t.loading)
    }

    private func emptyData(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(AppTheme.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppTheme.padding)
            .panelSurface()
    }

    private func errorCard(apiError: APIError, tab: PatchmonDetailTab) -> some View {
        Notice(tone: .error, text: apiError.localizedDescription) {
            Button(localizer.t.retry) {
                Task { await load(tab: tab, force: true) }
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    private var deleteHostCard: some View {
        Button(role: .destructive) {
            HapticManager.light()
            showDeleteConfirmation = true
        } label: {
            HStack(spacing: AppTheme.tileSpacing) {
                if isDeletingHost {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "trash")
                }
                Text(localizer.t.delete)
            }
            .font(.body.weight(.medium))
            .foregroundStyle(AppTheme.danger)
        }
        .buttonStyle(.tile)
        .disabled(isDeletingHost)
    }

    private func deleteHost() async {
        guard !isDeletingHost else { return }

        isDeletingHost = true
        defer { isDeletingHost = false }

        do {
            guard let client = await servicesStore.patchmonClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            _ = try await client.deleteHost(hostId: host.id)
            HapticManager.success()
            onHostDeleted?(host.id)
            dismiss()
        } catch let apiError as APIError {
            HapticManager.error()
            deleteErrorMessage = apiError.localizedDescription
        } catch {
            HapticManager.error()
            deleteErrorMessage = error.localizedDescription
        }
    }

    private func toneForJobStatus(_ status: String) -> StatusTone {
        switch status.lowercased() {
        case "completed", "success":
            return .ok
        case "failed", "error":
            return .error
        case "active", "running":
            return .info
        default:
            return .warning
        }
    }
}

enum PatchmonDetailTab: String, CaseIterable, Identifiable {
    case overview
    case system
    case network
    case packages
    case reports
    case agent
    case notes
    case integrations

    var id: String { rawValue }

    func title(_ t: Translations) -> String {
        switch self {
        case .overview: return t.patchmonOverview
        case .system: return t.patchmonSystem
        case .network: return t.detailNetwork
        case .packages: return t.patchmonPackages
        case .reports: return t.patchmonReports
        case .agent: return t.patchmonAgentQueue
        case .notes: return t.patchmonNotes
        case .integrations: return t.patchmonDocker
        }
    }
}
