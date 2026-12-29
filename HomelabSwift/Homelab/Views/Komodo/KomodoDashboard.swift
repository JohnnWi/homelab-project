import SwiftUI

struct KomodoDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedInstanceId: UUID
    @State private var state: LoadableState<Void> = .idle
    @State private var dashboard: KomodoDashboardData?
    @State private var isShowingStacks = false
    @State private var stacksState: LoadableState<[KomodoStackItem]> = .idle
    @State private var stackDetailState: LoadableState<KomodoStackDetail> = .idle
    @State private var isRunningStackAction = false

    private let komodoColor = ServiceType.komodo.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .komodo,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchDashboard(showLoading: false) }
        ) {
            overviewCard
            resourceGrid
            containerStateCard
        }
        .navigationTitle(ServiceType.komodo.displayName)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await fetchDashboard(showLoading: false) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(state.isLoading)
                .accessibilityLabel(localizer.t.refresh)
            }
        }
        .task(id: selectedInstanceId) {
            dashboard = nil
            stacksState = .idle
            stackDetailState = .idle
            await fetchDashboard(showLoading: true)
        }
        .sheet(isPresented: $isShowingStacks) {
            KomodoStacksSheet(
                stacksState: stacksState,
                detailState: stackDetailState,
                isRunningAction: isRunningStackAction,
                onRefreshList: { Task { await loadStacks() } },
                onBackToList: { stackDetailState = .idle },
                onSelectStack: { stack in Task { await loadStackDetail(stack) } },
                onAction: { stackId, action in Task { await runStackAction(stackId: stackId, action: action) } }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .komodo)
    }

    private var overviewCard: some View {
        let data = dashboard
        return VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                MetricTile(label: localizer.t.komodoContainers, value: "\(data?.containers.total ?? 0)", icon: "shippingbox", tint: komodoColor)
                MetricTile(label: localizer.t.containersRunning, value: "\(data?.containers.running ?? 0)", icon: "play", tint: AppTheme.running)
                MetricTile(label: localizer.t.komodoDeployments, value: "\(data?.deployments.total ?? 0)", icon: "square.stack.3d.up", tint: komodoColor)
                MetricTile(label: localizer.t.komodoServers, value: "\(data?.servers.total ?? 0)", icon: "server.rack", tint: komodoColor)
            }
            if let version = data?.version, !version.isEmpty {
                Text("\(localizer.t.komodoVersion) \(version)")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
    }

    private var resourceGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(localizer.t.komodoResources, systemImage: "square.grid.2x2.fill")
                .sectionLabel()

            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                resourceCard(title: localizer.t.komodoServers, summary: dashboard?.servers ?? .empty, icon: "server.rack", tint: komodoColor)
                resourceCard(title: localizer.t.komodoDeployments, summary: dashboard?.deployments ?? .empty, icon: "shippingbox.fill", tint: komodoColor)
                resourceCard(title: localizer.t.komodoStacks, summary: dashboard?.stacks ?? .empty, icon: "square.stack.3d.up", tint: komodoColor) {
                    isShowingStacks = true
                    Task { await loadStacks() }
                }
                resourceCard(title: localizer.t.komodoContainers, summary: resourceSummary(from: dashboard?.containers ?? .empty), icon: "cube.box", tint: komodoColor)
            }
        }
    }

    private var containerStateCard: some View {
        let containers = dashboard?.containers ?? .empty
        let total = max(containers.total, 1)
        return HomelabPanel(title: localizer.t.komodoContainerStates, icon: "chart.bar", accent: komodoColor, spacing: AppTheme.innerPadding) {
            HeaderCount(value: containers.total)
        } content: {
            stateRow(title: localizer.t.containersRunning, value: containers.running, total: total, tint: AppTheme.running)
            stateRow(title: localizer.t.containersStopped, value: containers.stopped + containers.exited, total: total, tint: AppTheme.unknown)
            stateRow(title: localizer.t.komodoPaused, value: containers.paused, total: total, tint: AppTheme.paused)
            stateRow(title: localizer.t.komodoUnhealthy, value: containers.unhealthy + containers.restarting, total: total, tint: AppTheme.danger)
            if containers.unknown > 0 {
                stateRow(title: localizer.t.komodoUnknown, value: containers.unknown, total: total, tint: AppTheme.unknown)
            }
        }
    }

    @ViewBuilder
    private func resourceCard(title: String, summary: KomodoResourceSummary, icon: String, tint: Color, action: (() -> Void)? = nil) -> some View {
        let tile = MetricTile(
            label: title,
            value: "\(summary.total)",
            detail: summary.unhealthy > 0
                ? "\(localizer.t.komodoUnhealthy): \(summary.unhealthy)"
                : "\(localizer.t.komodoHealthy): \(summary.healthy)",
            icon: summary.unhealthy > 0 ? "exclamationmark.triangle" : icon,
            tint: summary.unhealthy > 0 ? AppTheme.danger : tint
        )
        if let action {
            Button(action: action) {
                tile.overlay(alignment: .topTrailing) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                        .padding(AppTheme.innerPadding)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint(localizer.t.komodoOpenStacks)
        } else {
            tile
        }
    }

    private func stateRow(title: String, value: Int, total: Int, tint: Color) -> some View {
        ShareRow(label: title, value: "\(value)", percent: Double(value) / Double(total) * 100, tint: tint)
    }

    private func resourceSummary(from containers: KomodoContainerSummary) -> KomodoResourceSummary {
        KomodoResourceSummary(
            total: containers.total,
            running: containers.running,
            stopped: containers.stopped + containers.exited,
            healthy: containers.running,
            unhealthy: containers.unhealthy,
            unknown: containers.unknown
        )
    }

    private func fetchDashboard(showLoading: Bool) async {
        guard let client = await servicesStore.komodoClient(instanceId: selectedInstanceId) else {
            state = .error(.notConfigured)
            return
        }

        if showLoading { state = .loading }
        do {
            dashboard = try await client.getDashboard()
            servicesStore.markInstanceReachable(selectedInstanceId)
            state = .loaded(())
        } catch {
            state = .error(APIError.custom(error.localizedDescription))
        }
    }

    private func loadStacks() async {
        guard let client = await servicesStore.komodoClient(instanceId: selectedInstanceId) else {
            stacksState = .error(.notConfigured)
            return
        }

        stacksState = .loading
        do {
            stacksState = .loaded(try await client.getStacks())
        } catch {
            stacksState = .error(APIError.custom(error.localizedDescription))
        }
    }

    private func loadStackDetail(_ stack: KomodoStackItem) async {
        await loadStackDetail(stack.id, fallback: stack)
    }

    private func loadStackDetail(_ stackId: String, fallback: KomodoStackItem? = nil) async {
        guard let client = await servicesStore.komodoClient(instanceId: selectedInstanceId) else {
            stackDetailState = .error(.notConfigured)
            return
        }

        stackDetailState = .loading
        do {
            let detail = try await client.getStackDetail(stackId: stackId)
            stackDetailState = .loaded(detail.withFallback(fallback))
        } catch {
            stackDetailState = .error(APIError.custom(error.localizedDescription))
        }
    }

    private func runStackAction(stackId: String, action: KomodoStackAction) async {
        guard let client = await servicesStore.komodoClient(instanceId: selectedInstanceId) else {
            stackDetailState = .error(.notConfigured)
            return
        }

        isRunningStackAction = true
        do {
            try await client.executeStackAction(stackId: stackId, action: action)
            let fallback = stackDetailState.loadedValue?.stack.id == stackId ? stackDetailState.loadedValue?.stack : nil
            await loadStackDetail(stackId, fallback: fallback)
            await loadStacks()
            await fetchDashboard(showLoading: false)
        } catch {
            stackDetailState = .error(APIError.custom(error.localizedDescription))
        }
        isRunningStackAction = false
    }
}

private struct KomodoStacksSheet: View {
    let stacksState: LoadableState<[KomodoStackItem]>
    let detailState: LoadableState<KomodoStackDetail>
    let isRunningAction: Bool
    let onRefreshList: () -> Void
    let onBackToList: () -> Void
    let onSelectStack: (KomodoStackItem) -> Void
    let onAction: (String, KomodoStackAction) -> Void

    @Environment(Localizer.self) private var localizer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch detailState {
                case .loaded(let detail):
                    stackDetail(detail)
                case .loading:
                    loadingView
                case .error(let error):
                    errorView(error)
                case .idle, .offline:
                    stackList
                }
            }
            .padding(AppTheme.padding)
            .navigationTitle(localizer.t.komodoStackManagement)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if case .loaded = detailState {
                            onBackToList()
                        } else {
                            dismiss()
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel(localizer.t.back)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onRefreshList) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel(localizer.t.refresh)
                }
            }
        }
    }

    private var stackList: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(localizer.t.komodoStackManagementSubtitle)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(2)
                .minimumScaleFactor(0.82)

            switch stacksState {
            case .loaded(let stacks):
                if stacks.isEmpty {
                    StateMessage(icon: "square.stack.3d.up.slash", title: localizer.t.komodoNoStacks)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(stacks) { stack in
                                stackRow(stack)
                            }
                        }
                        .padding(.bottom, 24)
                    }
                }
            case .loading, .idle:
                loadingView
            case .error(let error):
                errorView(error)
            case .offline:
                errorView(.custom(String(format: localizer.t.offlineUnreachable, ServiceType.komodo.displayName)))
            }
        }
    }

    private func stackDetail(_ detail: KomodoStackDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    IconTile(icon: "square.stack.3d.up", tint: ServiceType.komodo.colors.primary, size: 48)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(detail.stack.name)
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text([detail.stack.server, detail.stack.project].compactMap { $0 }.joined(separator: " · ").ifEmpty(detail.stack.id))
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                    statusPill(detail.stack.status)
                }
                .padding(AppTheme.padding)
                .panelSurface()

                actionGrid(stackId: detail.stack.id)

                VStack(alignment: .leading, spacing: 10) {
                    Text(localizer.t.komodoStackServices)
                        .sectionLabel()

                    if detail.services.isEmpty {
                        Text(localizer.t.komodoNoStackServices)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textMuted)
                            .frame(maxWidth: .infinity, minHeight: 88)
                            .panelSurface()
                    } else {
                        ForEach(detail.services) { service in
                            serviceRow(service)
                        }
                    }
                }
            }
            .padding(.bottom, 28)
        }
    }

    private func actionGrid(stackId: String) -> some View {
        LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
            actionButton(localizer.t.komodoDeploy, icon: "arrow.up.circle.fill", tint: ServiceType.komodo.colors.primary) {
                onAction(stackId, .deploy)
            }
            actionButton(localizer.t.komodoStart, icon: "play.fill", tint: AppTheme.running) {
                    onAction(stackId, .start)
            }
            actionButton(localizer.t.komodoStop, icon: "stop.fill", tint: AppTheme.danger) {
                onAction(stackId, .stop)
            }
            actionButton(localizer.t.komodoRestart, icon: "arrow.clockwise", tint: ServiceType.komodo.colors.primary) {
                onAction(stackId, .restart)
            }
        }
    }

    private func actionButton(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        ActionTile(icon: icon, label: title, tint: tint, action: action)
            .disabled(isRunningAction)
    }

    private func stackRow(_ stack: KomodoStackItem) -> some View {
        Button {
            onSelectStack(stack)
        } label: {
            PanelRow(title: stack.name, detail: [stack.server, stack.project].compactMap { $0 }.joined(separator: " · ").ifEmpty(stack.id)) {
                IconTile(icon: "square.stack.3d.up", tint: ServiceType.komodo.colors.primary)
            } trailing: {
                statusPill(stack.status)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, AppTheme.padding)
            .padding(.vertical, AppTheme.tileSpacing)
            .panelSurface()
        }
        .buttonStyle(.plain)
    }

    private func serviceRow(_ service: KomodoStackService) -> some View {
        PanelRow(title: service.name, detail: service.image ?? service.containerName) {
            if service.updateAvailable {
                ToneBadge(tone: .info, label: localizer.t.komodoUpdateAvailable)
            }
            statusPill(service.status)
        }
        .padding(.horizontal, AppTheme.padding)
        .padding(.vertical, 4)
        .panelSurface()
    }

    private var loadingView: some View {
        SkeletonPanel()
            .frame(maxHeight: .infinity, alignment: .top)
    }

    private func errorView(_ error: APIError) -> some View {
        RetryMessage(message: error.localizedDescription, retry: onRefreshList)
    }

    private func statusPill(_ status: String) -> some View {
        Tag(status.capitalized, color: statusColor(status))
    }

    private func statusColor(_ status: String) -> Color {
        let value = status.lowercased()
        if value.contains("stopped") || value.contains("down") || value.contains("dead") || value.contains("unhealthy") { return AppTheme.danger }
        if value.contains("running") || value.contains("healthy") { return AppTheme.running }
        if value.contains("paused") || value.contains("restarting") || value.contains("deploying") || value.contains("created") { return AppTheme.warning }
        return AppTheme.textMuted
    }
}

private extension KomodoStackDetail {
    func withFallback(_ fallback: KomodoStackItem?) -> KomodoStackDetail {
        guard let fallback else { return self }
        let mergedStack = KomodoStackItem(
            id: stack.id,
            name: stack.name.isEmpty || stack.name == stack.id ? fallback.name : stack.name,
            status: stack.status.isUnknownStatus ? fallback.status : stack.status,
            server: stack.server ?? fallback.server,
            project: stack.project ?? fallback.project,
            updateAvailable: stack.updateAvailable || fallback.updateAvailable
        )
        return KomodoStackDetail(stack: mergedStack, services: services)
    }
}

private extension LoadableState<KomodoStackDetail> {
    var loadedValue: KomodoStackDetail? {
        if case .loaded(let value) = self { return value }
        return nil
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String {
        isEmpty ? fallback : self
    }

    var isUnknownStatus: Bool {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || caseInsensitiveCompare("Unknown") == .orderedSame
    }
}
