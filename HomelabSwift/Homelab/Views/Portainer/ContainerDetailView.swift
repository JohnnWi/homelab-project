import SwiftUI

// Maps to app/portainer/[containerId].tsx

struct ContainerDetailView: View {
    let instanceId: UUID
    let endpointId: Int
    let containerId: String

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var detail: ContainerDetail?
    @State private var stats: ContainerStats?
    @State private var logs: String?
    @State private var stacks: [PortainerStack] = []
    @State private var stackFile: String?
    @State private var composeContent = ""
    @State private var composeEdited = false
    @State private var activeTab: TabType = .info
    @State private var isLoading = true
    @State private var isEditing = false
    @State private var editName = ""
    @State private var isSavingCompose = false
    @State private var actionError: String?
    @State private var containerActionInProgress = false
    @State private var detailError: String?
    @State private var tabErrors: [TabType: String] = [:]
    @State private var showActionError = false

    private let portainerColor = ServiceType.portainer.colors.primary

    enum TabType: String, CaseIterable {
        case info, stats, logs, env, compose
    }

    private var containerName: String {
        detail?.Name?.replacingOccurrences(of: "^/", with: "", options: .regularExpression) ?? localizer.t.loading
    }

    private var isRunning: Bool { detail?.State?.Running ?? false }
    private var isPaused: Bool { detail?.State?.Paused ?? false }

    private var matchedStack: PortainerStack? {
        guard let detail, let config = detail.Config else { return nil }
        let projectName = config.Labels?["com.docker.compose.project"]
        guard let projectName, !projectName.isEmpty else { return nil }
        return stacks.first { $0.Name.lowercased() == projectName.lowercased() }
    }

    var body: some View {
        ScrollView {
            if let detailError {
                Notice(tone: .warning, text: detailError).padding([.horizontal, .top], AppTheme.padding)
            }
            if let tabError = tabErrors[activeTab] {
                Notice(tone: .warning, text: tabError).padding([.horizontal, .top], AppTheme.padding)
            }
            if isLoading && detail == nil {
                SkeletonList()
            } else if let detail {
                LazyVStack(spacing: AppTheme.gridSpacing) {
                    headerCard(detail)
                    actionsRow
                        .disabled(containerActionInProgress)
                    tabBar
                    tabContent
                }
                .padding(AppTheme.padding)
            } else {
                StateMessage(icon: "exclamationmark.triangle", title: localizer.t.detailNotFound)
            }
        }
        .background(AppTheme.background)
        .navigationTitle(containerName)
        .refreshable { await refreshAll() }
        .task { await fetchDetail() }
        .onChange(of: activeTab) { _, newTab in
            Task { await fetchTabData(newTab) }
        }
        .alert(localizer.t.error, isPresented: $showActionError) {
            Button(localizer.t.confirm, role: .cancel) {}
        } message: {
            Text(actionError ?? localizer.t.errorUnknown)
        }
    }

    // MARK: - Header Card

    private func headerCard(_ detail: ContainerDetail) -> some View {
        HomelabPanel {
            if isEditing {
                HStack(spacing: AppTheme.tileSpacing) {
                    TextField(containerName, text: $editName)
                        .font(.body.weight(.semibold))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, AppTheme.innerPadding)
                        .frame(minHeight: AppTheme.minTarget)
                        .fieldSurface(isFocused: true)
                    Button {
                        if !editName.trimmingCharacters(in: .whitespaces).isEmpty, editName.trimmingCharacters(in: .whitespaces) != containerName {
                            Task { await renameContainer(editName.trimmingCharacters(in: .whitespaces)) }
                        }
                        isEditing = false
                    } label: {
                        Image(systemName: "checkmark")
                            .foregroundStyle(AppTheme.accent)
                            .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                    }
                    .accessibilityLabel(localizer.t.confirm)
                    Button { isEditing = false } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(AppTheme.textMuted)
                            .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                    }
                    .accessibilityLabel(localizer.t.cancel)
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 0) {
                    Text(containerName)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(2)
                    Button {
                        HapticManager.light()
                        editName = containerName
                        isEditing = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.body)
                            .foregroundStyle(AppTheme.textMuted)
                            .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(localizer.t.actionEdit)
                }
            }
            Text(detail.Config?.Image ?? "")
                .font(.subheadline)
                .foregroundStyle(AppTheme.textMuted)
                .textSelection(.enabled)
            HStack(spacing: AppTheme.innerPadding) {
                StatusBadge(status: detail.State?.Status ?? "")
                if isRunning, let startedAt = detail.State?.StartedAt, !startedAt.isEmpty {
                    Text("\(localizer.t.detailUptime): \(Formatters.formatUptime(from: startedAt))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
        }
    }

    // MARK: - Actions Row

    private var actionsRow: some View {
        HStack(spacing: AppTheme.tileSpacing) {
            if isRunning {
                if isPaused {
                    containerActionButton(.unpause, color: AppTheme.running)
                } else {
                    containerActionButton(.pause, color: portainerColor)
                }
                containerActionButton(.restart, color: portainerColor)
                containerActionButton(.stop, color: AppTheme.danger)
            } else {
                containerActionButton(.start, color: AppTheme.running)
                removeButton
            }
        }
    }

    private func containerActionButton(_ action: ContainerAction, color: Color) -> some View {
        ActionTile(icon: action.symbolName, label: action.displayName, tint: color) {
            guard !containerActionInProgress else { return }
            containerActionInProgress = true
            HapticManager.medium()
            Task {
                defer { containerActionInProgress = false }
                do {
                    guard let client = await servicesStore.portainerClient(instanceId: instanceId) else {
                        throw APIError.notConfigured
                    }
                    try await client.containerAction(endpointId: endpointId, containerId: containerId, action: action)
                    HapticManager.success()
                    await fetchDetail()
                } catch {
                    HapticManager.error()
                    actionError = error.localizedDescription
                    showActionError = true
                }
            }
        }
    }

    private var removeButton: some View {
        ActionTile(icon: "trash", label: localizer.t.actionRemove, tint: AppTheme.danger) {
            guard !containerActionInProgress else { return }
            containerActionInProgress = true
            HapticManager.medium()
            Task {
                defer { containerActionInProgress = false }
                do {
                    guard let client = await servicesStore.portainerClient(instanceId: instanceId) else {
                        throw APIError.notConfigured
                    }
                    try await client.removeContainer(endpointId: endpointId, containerId: containerId, force: true)
                    HapticManager.success()
                } catch {
                    HapticManager.error()
                    actionError = error.localizedDescription
                    showActionError = true
                }
            }
        }
    }

    // MARK: - Tab Bar

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing) {
                ForEach(TabType.allCases, id: \.self) { tab in
                    FilterChip(title: tabLabel(tab), selected: activeTab == tab, tint: portainerColor) {
                        HapticManager.light()
                        withAnimation(AppTheme.motion) {
                            activeTab = tab
                        }
                    }
                }
            }
        }
    }

    private func tabLabel(_ tab: TabType) -> String {
        switch tab {
        case .info:    return localizer.t.detailInfo
        case .stats:   return localizer.t.detailStats
        case .logs:    return localizer.t.detailLogs
        case .env:     return localizer.t.detailEnv
        case .compose: return localizer.t.detailCompose
        }
    }

    // MARK: - Tab Content

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .info:    infoTab
        case .stats:   statsTab
        case .logs:    logsTab
        case .env:     envTab
        case .compose: composeTab
        }
    }

    // MARK: - Info Tab

    @ViewBuilder
    private var infoTab: some View {
        if let detail {
            HomelabPanel(title: localizer.t.detailContainer, icon: "shippingbox", accent: portainerColor, spacing: 0) {
                infoRow(label: localizer.t.detailId, value: String(detail.Id.prefix(12)))
                infoRow(label: localizer.t.detailCreated, value: detail.Created.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : Formatters.formatDate($0) } ?? localizer.t.notAvailable)
                infoRow(label: localizer.t.detailHostname, value: detail.Config?.Hostname ?? "")
                if let workDir = detail.Config?.WorkingDir, !workDir.isEmpty {
                    infoRow(label: localizer.t.detailWorkDir, value: workDir)
                }
                if let cmd = detail.Config?.Cmd, !cmd.isEmpty {
                    infoRow(label: localizer.t.detailCommand, value: cmd.joined(separator: " "))
                }
            }

            HomelabPanel(title: localizer.t.detailNetwork, icon: "network", accent: portainerColor, spacing: 0) {
                infoRow(label: localizer.t.detailMode, value: detail.HostConfig?.NetworkMode ?? "")
                if let networks = detail.NetworkSettings?.Networks {
                    ForEach(Array(networks.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending })), id: \.self) { name in
                        if let net = networks[name] {
                            infoRow(label: name, value: net.IPAddress.isEmpty ? "—" : net.IPAddress)
                        }
                    }
                }
            }

            if let mounts = detail.Mounts, !mounts.isEmpty {
                HomelabPanel(title: localizer.t.detailMounts, icon: "externaldrive", accent: portainerColor) {
                    HeaderCount(value: mounts.count)
                } content: {
                    PanelRows(mounts) { mount in
                        PanelRow(title: mount.Destination, detail: mount.Source) {
                            Tag(mount.mountType)
                        }
                    }
                }
            }

            HomelabPanel(title: localizer.t.detailRestartPolicy, icon: "arrow.clockwise", accent: portainerColor, spacing: 0) {
                let policy = detail.HostConfig?.RestartPolicy
                infoRow(label: localizer.t.detailPolicy, value: (policy?.Name ?? "").isEmpty ? localizer.t.none : policy?.Name ?? "")
                infoRow(label: localizer.t.detailMaxRetries, value: "\(policy?.MaximumRetryCount ?? 0)")
            }
        }
    }

    private func infoRow(label: String, value: String) -> some View {
        KeyValueRow(label: label, value: value)
    }

    // MARK: - Stats Tab

    @ViewBuilder
    private var statsTab: some View {
        if !isRunning {
            PanelNote(localizer.t.detailNotRunning)
                .padding(AppTheme.padding)
                .panelSurface()
        } else if let stats, let cpuStats = stats.cpu_stats, let preCpuStats = stats.precpu_stats, let memStats = stats.memory_stats {
            let cpuDelta = Double((cpuStats.cpu_usage.total_usage) - (preCpuStats.cpu_usage.total_usage))
            let systemDelta = Double((cpuStats.system_cpu_usage ?? 0) - (preCpuStats.system_cpu_usage ?? 0))
            let cpuPercent = Formatters.calculateCpuPercent(cpuDelta: cpuDelta, systemDelta: systemDelta, cpuCount: cpuStats.online_cpus ?? 1)
            let memPercent = (memStats.limit ?? 0) > 0 ? (Double(memStats.usage ?? 0) / Double(memStats.limit ?? 0)) * 100 : 0

            HomelabPanel(title: localizer.t.detailStats, icon: "chart.bar", accent: portainerColor, spacing: AppTheme.gridSpacing) {
                MeterRow(label: localizer.t.detailCpu, percent: cpuPercent, icon: "cpu", accent: portainerColor)
                MeterRow(
                    label: localizer.t.detailMemory,
                    percent: memPercent,
                    icon: "memorychip",
                    detail: "\(Formatters.formatBytes(Double(memStats.usage ?? 0))) / \(Formatters.formatBytes(Double(memStats.limit ?? 0)))",
                    accent: portainerColor
                )
            }

            if let networks = stats.networks {
                let rx = networks.values.reduce(0) { $0 + $1.rx_bytes }
                let tx = networks.values.reduce(0) { $0 + $1.tx_bytes }
                HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                    MetricTile(label: localizer.t.detailRx, value: Formatters.formatBytes(Double(rx)), icon: "arrow.down", tint: portainerColor)
                    MetricTile(label: localizer.t.detailTx, value: Formatters.formatBytes(Double(tx)), icon: "arrow.up", tint: portainerColor)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(localizer.t.detailNetworkIO)
            }
        } else if tabErrors[.stats] == nil {
            SkeletonPanel()
        }
    }

    // MARK: - Logs Tab

    @ViewBuilder
    private var logsTab: some View {
        if let logs {
            HomelabPanel(title: localizer.t.detailContainerLogs, icon: "terminal", accent: portainerColor) {
                CodeBlock(logs.isEmpty ? localizer.t.detailNoLogs : logs)
            }
        } else if tabErrors[.logs] == nil {
            SkeletonPanel()
        }
    }

    // MARK: - Env Tab

    @ViewBuilder
    private var envTab: some View {
        if let detail {
            HomelabPanel(title: localizer.t.detailEnvVars, icon: "key", accent: portainerColor) {
                PanelRows(detail.Config?.Env ?? []) { env in
                    let parts = env.split(separator: "=", maxSplits: 1)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(parts.first ?? ""))
                            .font(.caption.monospaced())
                            .foregroundStyle(AppTheme.textMuted)
                        Text(parts.count > 1 ? String(parts[1]) : "")
                            .font(.footnote.monospaced())
                            .foregroundStyle(AppTheme.text)
                            .lineLimit(3)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, AppTheme.tileSpacing)
                }
            }
        }
    }

    // MARK: - Compose Tab

    @ViewBuilder
    private var composeTab: some View {
        if let stack = matchedStack {
            HomelabPanel(title: localizer.t.detailComposeFile, icon: "doc.text", accent: portainerColor, spacing: AppTheme.innerPadding) {
                Tag(stack.Name)
            } content: {
                TextEditor(text: $composeContent)
                    .font(.caption.monospaced())
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .frame(minHeight: 400)
                    .padding(AppTheme.tileSpacing)
                    .background(AppTheme.surfaceHigh, in: RoundedRectangle(cornerRadius: AppTheme.smallRadius, style: .continuous))
                    .onChange(of: composeContent) { _, _ in
                        composeEdited = true
                    }

                if composeEdited {
                    Button {
                        Task { await saveCompose(stack) }
                    } label: {
                        Group {
                            if isSavingCompose {
                                ProgressView().tint(AppTheme.onAccent)
                            } else {
                                Label(localizer.t.detailComposeSave, systemImage: "square.and.arrow.down")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.filled)
                    .disabled(isSavingCompose)
                }
            }
        } else if stacks.isEmpty && activeTab == .compose {
            StateMessage(icon: "doc.text", title: localizer.t.detailComposeNotAvailable)
                .frame(maxWidth: .infinity)
                .panelSurface()
        }
    }

    // MARK: - Data Fetching

    private func fetchDetail() async {
        isLoading = true
        defer { isLoading = false }
        do {
            guard let client = await servicesStore.portainerClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            detail = try await client.getContainerDetail(endpointId: endpointId, containerId: containerId)
            detailError = nil
        } catch {
            detailError = error.localizedDescription
        }
    }

    private func fetchTabData(_ tab: TabType) async {
        do {
            guard let client = await servicesStore.portainerClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            switch tab {
            case .stats:
                stats = try await client.getContainerStats(endpointId: endpointId, containerId: containerId)
            case .logs:
                logs = try await client.getContainerLogs(endpointId: endpointId, containerId: containerId, tail: 200)
            case .compose:
                stacks = try await client.getStacks(endpointId: endpointId)
                if let stack = matchedStack {
                    let file = try await client.getStackFile(stackId: stack.Id)
                    stackFile = file
                    if !composeEdited { composeContent = file }
                }
            default: break
            }
            tabErrors[tab] = nil
        } catch {
            tabErrors[tab] = error.localizedDescription
        }
    }

    private func refreshAll() async {
        await fetchDetail()
        await fetchTabData(activeTab)
    }

    private func renameContainer(_ newName: String) async {
        do {
            guard let client = await servicesStore.portainerClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            try await client.renameContainer(endpointId: endpointId, containerId: containerId, newName: newName)
            HapticManager.success()
            await fetchDetail()
        } catch {
            HapticManager.error()
            actionError = error.localizedDescription
            showActionError = true
        }
    }

    private func saveCompose(_ stack: PortainerStack) async {
        isSavingCompose = true
        defer { isSavingCompose = false }
        do {
            guard let client = await servicesStore.portainerClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            try await client.updateStackFile(stackId: stack.Id, endpointId: endpointId, stackFileContent: composeContent)
            HapticManager.success()
            composeEdited = false
        } catch {
            HapticManager.error()
            actionError = error.localizedDescription
            showActionError = true
        }
    }
}
