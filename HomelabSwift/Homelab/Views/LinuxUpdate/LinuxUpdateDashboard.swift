import SwiftUI

struct LinuxUpdateDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var state: LoadableState<Void> = .idle
    @State private var stats: LinuxUpdateDashboardStats?
    @State private var systems: [LinuxUpdateSystem] = []
    @State private var selectedFilter: LinuxUpdateFilter = .all

    @State private var selectedSystemId: Int?
    @State private var selectedSystemDetail: LoadableState<LinuxUpdateSystemDetailResponse> = .idle
    @State private var isRunningAction = false
    @State private var isRunningDashboardAction = false
    @State private var actionMessage: String?

    private let linuxUpdateColor = ServiceType.linuxUpdate.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .linuxUpdate,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchDashboard(forceLoading: false) }
        ) {
            overviewSection

            if filteredSystems.isEmpty && !state.isLoading {
                emptyState
            } else {
                ForEach(filteredSystems) { system in
                    Button {
                        openSystemDetail(system)
                    } label: {
                        systemCard(system)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle(ServiceType.linuxUpdate.displayName)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        Task { await runDashboardAction(.checkAll) }
                    } label: {
                        Label(localizer.t.linuxUpdateActionCheckAll, systemImage: "checklist")
                    }

                    Button {
                        Task { await runDashboardAction(.refreshCache) }
                    } label: {
                        Label(localizer.t.linuxUpdateActionRefreshCache, systemImage: "arrow.triangle.2.circlepath")
                    }

                    Button {
                        Task { await fetchDashboard(forceLoading: false) }
                    } label: {
                        Label(localizer.t.refresh, systemImage: "arrow.clockwise")
                    }
                } label: {
                    if isRunningDashboardAction {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                .disabled(isRunningDashboardAction)
            }
        }
        .task(id: selectedInstanceId) {
            await fetchDashboard(forceLoading: true)
        }
        .sheet(isPresented: detailSheetPresented) {
            detailSheet
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .alert(
            ServiceType.linuxUpdate.displayName,
            isPresented: Binding(
                get: { actionMessage != nil },
                set: { isPresented in
                    if !isPresented { actionMessage = nil }
                }
            )
        ) {
            Button(localizer.t.done) {
                actionMessage = nil
            }
        } message: {
            Text(actionMessage ?? "")
        }
    }

    private var filteredSystems: [LinuxUpdateSystem] {
        switch selectedFilter {
        case .all:
            return systems
        case .updates:
            return systems.filter { $0.updateCount > 0 }
        case .issues:
            return systems.filter { $0.hasCheckIssue || $0.isReachableFlag == false }
        case .reboot:
            return systems.filter { $0.needsRebootFlag }
        }
    }

    private var detailSheetPresented: Binding<Bool> {
        Binding(
            get: { selectedSystemId != nil },
            set: { newValue in
                if !newValue {
                    selectedSystemId = nil
                    selectedSystemDetail = .idle
                }
            }
        )
    }

    @ViewBuilder
    private var detailSheet: some View {
        if let systemId = selectedSystemId {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
                    switch selectedSystemDetail {
                    case .idle, .loading:
                        SkeletonPanel()

                    case .error(let error):
                        RetryMessage(message: error.localizedDescription) {
                            Task { await fetchSystemDetail(systemId: systemId, forceLoading: true) }
                        }

                    case .offline:
                        StateMessage(icon: "wifi.slash", title: localizer.t.error, tone: .warning)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)

                    case .loaded(let detail):
                        detailContent(detail)
                    }
                }
                .padding(AppTheme.padding)
            }
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .linuxUpdate)
        selectedFilter = .all
        systems = []
        stats = nil
        selectedSystemId = nil
        selectedSystemDetail = .idle
    }

    private var overviewSection: some View {
        let currentStats = stats ?? LinuxUpdateDashboardStats(total: 0, upToDate: 0, needsUpdates: 0, unreachable: 0, checkIssues: 0, totalUpdates: 0, needsReboot: 0)

        return VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.summaryTitle)
                .sectionLabel()

            LazyVGrid(
                columns: twoColumnGrid,
                spacing: 8
            ) {
                summaryCard(
                    title: localizer.t.summarySystemsOnline,
                    value: "\(currentStats.total)",
                    icon: "server.rack",
                    iconColor: linuxUpdateColor,
                    filter: .all
                )

                summaryCard(
                    title: localizer.t.patchmonUpdates,
                    value: Formatters.formatNumber(currentStats.totalUpdates),
                    icon: "arrow.triangle.2.circlepath",
                    iconColor: linuxUpdateColor,
                    filter: .updates
                )

                summaryCard(
                    title: localizer.t.statusUnreachable,
                    value: "\(currentStats.unreachable)",
                    icon: "wifi.exclamationmark",
                    iconColor: currentStats.unreachable > 0 ? AppTheme.danger : AppTheme.unknown,
                    filter: .issues
                )

                summaryCard(
                    title: localizer.t.patchmonReboot,
                    value: "\(currentStats.needsReboot)",
                    icon: "arrow.clockwise.circle",
                    iconColor: linuxUpdateColor,
                    filter: .reboot
                )
            }
        }
    }

    private func summaryCard(
        title: String,
        value: String,
        icon: String,
        iconColor: Color,
        filter: LinuxUpdateFilter
    ) -> some View {
        Button {
            HapticManager.light()
            withAnimation(AppTheme.motion) {
                selectedFilter = (selectedFilter == filter && filter != .all) ? .all : filter
            }
        } label: {
            MetricTile(label: title, value: value, icon: icon, tint: iconColor, selected: selectedFilter == filter)
        }
        .buttonStyle(.plain)
    }

    private func systemCard(_ system: LinuxUpdateSystem) -> some View {
        HomelabPanel(spacing: AppTheme.innerPadding) {
            PanelRow(title: system.name, detail: system.osSummary) {
                statusPill(for: system)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }

            HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                miniMetric(title: localizer.t.patchmonSecurity, value: system.securityCount)
                miniMetric(title: localizer.t.patchmonUpdates, value: system.updateCount)
                miniMetric(title: localizer.t.patchmonHostGroups, value: system.keptBackCount)
            }

            if system.securityCount > 0 || system.needsRebootFlag {
                HStack(spacing: AppTheme.tileSpacing) {
                    if system.securityCount > 0 {
                        ToneBadge(tone: .error, label: localizer.t.patchmonSecurity)
                    }
                    if system.needsRebootFlag {
                        ToneBadge(tone: .warning, label: localizer.t.patchmonReboot)
                    }
                }
            }

            if let op = system.activeOperation {
                HStack(spacing: AppTheme.tileSpacing) {
                    ProgressView().controlSize(.small)
                    Text(opLabel(op))
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
            }

            if let age = system.cacheAge, !age.isEmpty {
                Text(age)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
    }

    private func detailContent(_ detail: LinuxUpdateSystemDetailResponse) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
            VStack(alignment: .leading, spacing: 4) {
                Text(detail.system.name)
                    .font(.title2.weight(.semibold).monospacedDigit())
                Text(detail.system.osSummary)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
            }

            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                actionButton(title: localizer.t.refresh, icon: "arrow.clockwise", tint: linuxUpdateColor, enabled: !isRunningAction) {
                    Task { await fetchSystemDetail(systemId: detail.system.id, forceLoading: false) }
                }

                actionButton(title: localizer.t.linuxUpdateActionCheck, icon: "checkmark.seal", tint: linuxUpdateColor, enabled: !isRunningAction) {
                    Task { await runAction(.check, systemId: detail.system.id) }
                }

                actionButton(title: localizer.t.linuxUpdateActionUpgrade, icon: "arrow.up.circle", tint: linuxUpdateColor, enabled: !isRunningAction) {
                    Task { await runAction(.upgradeAll, systemId: detail.system.id) }
                }

                if detail.system.supportsFullUpgrade {
                    actionButton(title: localizer.t.linuxUpdateActionFullUpgrade, icon: "arrow.triangle.2.circlepath", tint: linuxUpdateColor, enabled: !isRunningAction) {
                        Task { await runAction(.fullUpgrade, systemId: detail.system.id) }
                    }
                }

                actionButton(title: localizer.t.patchmonReboot, icon: "power", tint: AppTheme.danger, enabled: !isRunningAction) {
                    Task { await runAction(.reboot, systemId: detail.system.id) }
                }
            }

            if isRunningAction {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(localizer.t.loading)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
            }

            detailInfoSection(detail)
            updatesSection(detail)
            hiddenUpdatesSection(detail)
            historySection(detail)
        }
    }

    private func detailInfoSection(_ detail: LinuxUpdateSystemDetailResponse) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(localizer.t.patchmonSystem, trailing: nil)

            VStack(spacing: 8) {
                detailRow(localizer.t.detailHostname, detail.system.hostname)
                detailRow(localizer.t.patchmonArchitecture, detail.system.arch ?? localizer.t.notAvailable)
                detailRow(localizer.t.patchmonUpdates, "\(detail.system.updateCount)")
                detailRow(localizer.t.patchmonSecurity, "\(detail.system.securityCount)")
                detailRow(localizer.t.patchmonHostGroups, "\(detail.system.keptBackCount)")
                detailRow(localizer.t.patchmonLastUpdate, detail.system.cacheAge ?? localizer.t.notAvailable)
                detailRow(localizer.t.statusOnline, statusTitle(for: detail.system))
                detailRow(localizer.t.healthchecksLastPing, detail.system.lastCheck?.completedAt ?? detail.system.lastCheck?.startedAt ?? localizer.t.notAvailable)
            }
            .padding(AppTheme.padding)
            .panelSurface()
        }
    }

    private func updatesSection(_ detail: LinuxUpdateSystemDetailResponse) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(localizer.t.patchmonUpdates, trailing: "\(detail.updates.count)")

            if detail.updates.isEmpty {
                placeholder(localizer.t.patchmonNoPackages)
            } else {
                ForEach(detail.updates) { update in
                    packageRow(update, allowUpgrade: true, systemId: detail.system.id)
                }
            }
        }
    }

    private func hiddenUpdatesSection(_ detail: LinuxUpdateSystemDetailResponse) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(localizer.t.linuxUpdateHiddenUpdates, trailing: "\(detail.hiddenUpdates.count)")

            if detail.hiddenUpdates.isEmpty {
                placeholder(localizer.t.linuxUpdateNoHiddenUpdates)
            } else {
                ForEach(detail.hiddenUpdates) { update in
                    packageRow(update, allowUpgrade: false, systemId: detail.system.id)
                }
            }
        }
    }

    private func historySection(_ detail: LinuxUpdateSystemDetailResponse) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(localizer.t.patchmonReports, trailing: "\(detail.history.count)")

            if detail.history.isEmpty {
                placeholder(localizer.t.patchmonNoReports)
            } else {
                ForEach(detail.history) { entry in
                    historyRow(entry)
                }
            }
        }
    }

    private func packageRow(_ update: LinuxUpdatePackageUpdate, allowUpgrade: Bool, systemId: Int) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(spacing: AppTheme.tileSpacing) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(update.packageName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                    Text("\(update.currentVersion ?? "—") → \(update.newVersion ?? "—")")
                        .font(.caption.monospaced())
                        .foregroundStyle(AppTheme.textMuted)
                    Text(update.pkgManager.isEmpty ? localizer.t.dockhandSystemLabel.lowercased() : update.pkgManager)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if allowUpgrade {
                    Button {
                        Task { await runAction(.upgradePackage(update.packageName), systemId: systemId) }
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.body.weight(.medium))
                            .foregroundStyle(AppTheme.accent)
                            .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                            .iconTileBackground()
                    }
                    .buttonStyle(.plain)
                    .disabled(isRunningAction)
                    .accessibilityLabel(localizer.t.linuxUpdateActionUpgrade)
                } else {
                    Tag(localizer.t.linuxUpdateHidden)
                }
            }

            if update.isSecurityFlag || update.isKeptBackFlag {
                HStack(spacing: AppTheme.tileSpacing) {
                    if update.isSecurityFlag {
                        ToneBadge(tone: .error, label: localizer.t.patchmonSecurity)
                    }
                    if update.isKeptBackFlag {
                        ToneBadge(tone: .warning, label: localizer.t.linuxUpdateKeptBack)
                    }
                }
            }
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    private func historyRow(_ entry: LinuxUpdateHistoryEntry) -> some View {
        let color = historyStatusColor(entry.status)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(historyActionTitle(entry.action))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Spacer()

                Tag(entry.status.capitalized, color: color)
            }

            if let completedAt = entry.completedAt, !completedAt.isEmpty {
                Text(completedAt)
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)
            }

            if let body = firstNonEmpty(entry.error, entry.output) {
                Text(body)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(6)
            }
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    private func actionButton(
        title: String,
        icon: String,
        tint: Color,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        ActionTile(icon: icon, label: title, tint: enabled ? tint : AppTheme.textMuted, action: action)
            .disabled(!enabled)
    }

    private func sectionTitle(_ title: String, trailing: String?) -> some View {
        HStack {
            Text(title)
                .sectionLabel()
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        KeyValueRow(label: label, value: value)
    }

    private func placeholder(_ text: String) -> some View {
        PanelNote(text)
            .padding(AppTheme.padding)
            .panelSurface()
    }

    private func miniMetric(title: String, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value, format: .number)
                .font(.headline.monospacedDigit())
                .foregroundStyle(AppTheme.text)
            Text(title)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    private func statusPill(for system: LinuxUpdateSystem) -> some View {
        let tone: StatusTone
        let title: String

        if system.hasCheckIssue {
            tone = .warning
            title = localizer.t.error
        } else if system.isReachableFlag == false {
            tone = .error
            title = localizer.t.statusUnreachable
        } else if system.updateCount > 0 {
            tone = .info
            title = localizer.t.patchmonUpdates
        } else {
            tone = .ok
            title = localizer.t.statusOnline
        }

        return StatusMark(tone: tone, label: title)
    }

    private func openSystemDetail(_ system: LinuxUpdateSystem) {
        selectedSystemId = system.id
        selectedSystemDetail = .loading
        Task {
            await fetchSystemDetail(systemId: system.id, forceLoading: true)
        }
    }

    @MainActor
    private func fetchSystemDetail(systemId: Int, forceLoading: Bool) async {
        if forceLoading || selectedSystemDetail.value == nil {
            selectedSystemDetail = .loading
        }

        do {
            guard let client = await servicesStore.linuxUpdateClient(instanceId: selectedInstanceId) else {
                selectedSystemDetail = .error(.notConfigured)
                return
            }

            let detail = try await client.getSystemDetail(systemId: systemId)
            guard selectedSystemId == systemId else { return }
            selectedSystemDetail = .loaded(detail)
        } catch let error as APIError {
            selectedSystemDetail = .error(error)
        } catch {
            selectedSystemDetail = .error(.networkError(error))
        }
    }

    @MainActor
    private func runAction(_ action: LinuxUpdateActionKind, systemId: Int) async {
        guard let client = await servicesStore.linuxUpdateClient(instanceId: selectedInstanceId) else {
            actionMessage = APIError.notConfigured.localizedDescription
            return
        }

        isRunningAction = true
        defer { isRunningAction = false }

        do {
            let outcome: LinuxUpdateActionOutcome
            switch action {
            case .check:
                outcome = try await client.runCheck(systemId: systemId)
            case .upgradeAll:
                outcome = try await client.runUpgradeAll(systemId: systemId)
            case .fullUpgrade:
                outcome = try await client.runFullUpgrade(systemId: systemId)
            case .reboot:
                outcome = try await client.runReboot(systemId: systemId)
            case .upgradePackage(let packageName):
                outcome = try await client.runUpgradePackage(systemId: systemId, packageName: packageName)
            }

            actionMessage = outcome.message
            await fetchDashboard(forceLoading: false)
            await fetchSystemDetail(systemId: systemId, forceLoading: false)
        } catch let error as APIError {
            actionMessage = error.localizedDescription
        } catch {
            actionMessage = error.localizedDescription
        }
    }

    @MainActor
    private func runDashboardAction(_ action: LinuxUpdateDashboardActionKind) async {
        guard let client = await servicesStore.linuxUpdateClient(instanceId: selectedInstanceId) else {
            actionMessage = APIError.notConfigured.localizedDescription
            return
        }

        isRunningDashboardAction = true
        defer { isRunningDashboardAction = false }

        do {
            let outcome: LinuxUpdateActionOutcome
            switch action {
            case .checkAll:
                outcome = try await client.runCheckAll()
            case .refreshCache:
                outcome = try await client.runRefreshCache()
            }

            actionMessage = outcome.message
            await fetchDashboard(forceLoading: false)
            if let selectedSystemId {
                await fetchSystemDetail(systemId: selectedSystemId, forceLoading: false)
            }
        } catch let error as APIError {
            actionMessage = error.localizedDescription
        } catch {
            actionMessage = error.localizedDescription
        }
    }

    private func statusTitle(for system: LinuxUpdateSystem) -> String {
        if system.hasCheckIssue {
            return localizer.t.error
        }
        if system.isReachableFlag == false {
            return localizer.t.statusUnreachable
        }
        if system.updateCount > 0 {
            return localizer.t.patchmonUpdates
        }
        return localizer.t.statusOnline
    }

    private func historyActionTitle(_ action: String) -> String {
        switch action {
        case "check":
            return localizer.t.linuxUpdateActionCheck
        case "upgrade_all":
            return localizer.t.linuxUpdateActionUpgrade
        case "full_upgrade_all":
            return localizer.t.linuxUpdateActionFullUpgrade
        case "upgrade_package":
            return localizer.t.linuxUpdateActionPackageUpgrade
        case "reboot":
            return localizer.t.patchmonReboot
        default:
            return action.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private func historyStatusColor(_ status: String) -> Color {
        switch status.lowercased() {
        case "success", "done":
            return AppTheme.running
        case "warning":
            return AppTheme.warning
        case "failed", "error":
            return AppTheme.danger
        default:
            return AppTheme.textMuted
        }
    }

    private func firstNonEmpty(_ values: String?...) -> String? {
        for value in values {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
    }

    private var emptyState: some View {
        StateMessage(
            icon: "tray",
            title: localizer.t.noData,
            message: selectedFilter == .all ? localizer.t.launcherNotConfigured : localizer.t.healthchecksNoChecks
        )
    }

    @MainActor
    private func fetchDashboard(forceLoading: Bool) async {
        if forceLoading || stats == nil {
            state = .loading
        }

        do {
            guard let client = await servicesStore.linuxUpdateClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }

            async let statsTask = client.getDashboardStats()
            async let systemsTask = client.getDashboardSystems()

            let (fetchedStats, fetchedSystems) = try await (statsTask, systemsTask)
            stats = fetchedStats
            systems = fetchedSystems
            state = .loaded(())

            if let selectedSystemId,
               fetchedSystems.contains(where: { $0.id == selectedSystemId }) {
                await fetchSystemDetail(systemId: selectedSystemId, forceLoading: false)
            } else {
                self.selectedSystemId = nil
                selectedSystemDetail = .idle
            }
        } catch let error as APIError {
            state = .error(error)
        } catch {
            state = .error(.networkError(error))
        }
    }

    private func opLabel(_ operation: LinuxUpdateActiveOperation) -> String {
        switch operation.type {
        case "check":
            return localizer.t.linuxUpdateActionCheck
        case "upgrade_all", "full_upgrade_all", "upgrade_package":
            return localizer.t.linuxUpdateActionUpgrade
        case "reboot":
            return localizer.t.patchmonReboot
        default:
            return operation.type.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

private enum LinuxUpdateFilter {
    case all
    case updates
    case issues
    case reboot
}

private enum LinuxUpdateActionKind {
    case check
    case upgradeAll
    case fullUpgrade
    case reboot
    case upgradePackage(String)
}

private enum LinuxUpdateDashboardActionKind {
    case checkAll
    case refreshCache
}
