import SwiftUI

private let healthchecksColor = ServiceType.healthchecks.colors.primary

struct HealthchecksCheckDetail: View {
    let instanceId: UUID
    let check: HealthchecksCheck
    let channels: [HealthchecksChannel]

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.dismiss) private var dismiss

    @State private var state: LoadableState<Void> = .idle
    @State private var detail: HealthchecksCheck
    @State private var pings: [HealthchecksPing] = []
    @State private var flips: [HealthchecksFlip] = []
    @State private var showBody = false
    @State private var bodyText: String = ""
    @State private var showEditor = false
    @State private var showDeleteConfirm = false
    @State private var showActionError = false
    @State private var actionError: String?
    private let smoothAnimation = AppTheme.motion
    @State private var showIntegrationsEditor = false
    @State private var pingVisibleCount = 15
    @State private var flipVisibleCount = 15

    init(instanceId: UUID, check: HealthchecksCheck, channels: [HealthchecksChannel]) {
        self.instanceId = instanceId
        self.check = check
        self.channels = channels
        _detail = State(initialValue: check)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .healthchecks,
            instanceId: instanceId,
            state: state,
            onRefresh: fetchDetail
        ) {
            headerCard
            if !detail.hasUUID {
                readOnlyBanner
            }
            infoGrid
            channelsSection
            pingsSection
            flipsSection
        }
        .animation(smoothAnimation, value: detail.status)
        .animation(smoothAnimation, value: pings.count)
        .animation(smoothAnimation, value: flips.count)
        .navigationTitle(detail.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if detail.hasUUID {
                    Menu {
                        Button(localizer.t.healthchecksEditCheck) {
                            showEditor = true
                        }
                        Button(detail.isPaused ? localizer.t.actionResume : localizer.t.actionPause) {
                            Task { await togglePause() }
                        }
                        Button(localizer.t.healthchecksDeleteCheck, role: .destructive) {
                            showDeleteConfirm = true
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            HealthchecksCheckEditor(instanceId: instanceId, existing: detail) {
                await fetchDetail()
            }
        }
        .sheet(isPresented: $showIntegrationsEditor) {
            HealthchecksIntegrationsEditor(instanceId: instanceId, check: detail) {
                await fetchDetail()
            }
        }
        .sheet(isPresented: $showBody) {
            NavigationStack {
                ScrollView {
                    CodeBlock(bodyText).padding(AppTheme.padding)
                }
                .background(AppTheme.background)
                .navigationTitle(localizer.t.healthchecksPingBody)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            UIPasteboard.general.string = bodyText
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .alert(localizer.t.healthchecksDeleteConfirmTitle, isPresented: $showDeleteConfirm) {
            Button(localizer.t.healthchecksDeleteCheck, role: .destructive) {
                Task { await deleteCheck() }
            }
            Button(localizer.t.cancel, role: .cancel) { }
        } message: {
            Text(localizer.t.healthchecksDeleteConfirmMessage)
        }
        .alert(localizer.t.error, isPresented: $showActionError) {
            Button(localizer.t.confirm, role: .cancel) { }
        } message: {
            Text(actionError ?? localizer.t.errorUnknown)
        }
        .task {
            await fetchDetail()
        }
    }

    private var headerCard: some View {
        HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(alignment: .top, spacing: AppTheme.innerPadding) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(detail.name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                    if !statusSubtitle.isEmpty {
                        Text(statusSubtitle)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                StatusBadge(status: detail.status)
            }
            if let desc = detail.desc, !desc.isEmpty {
                Text(desc)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
            }
            if !detail.tagsList.isEmpty {
                FlexibleTagRow(tags: detail.tagsList)
            }
            if let pingUrl = detail.pingUrl {
                HStack(spacing: AppTheme.tileSpacing) {
                    Image(systemName: "link")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .accessibilityHidden(true)
                    Text(pingUrl)
                        .font(.caption.monospaced())
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    CopyButton(text: pingUrl)
                }
                .padding(.leading, AppTheme.innerPadding)
                .panelSurface()
            }
        }
    }

    private var readOnlyBanner: some View {
        HealthchecksReadOnlyBanner()
    }

    private var infoGrid: some View {
        let hasSchedule = detail.schedule?.isEmpty == false
        return HomelabPanel {
            PanelRows([
                (localizer.t.healthchecksLastPing, formattedDate(detail.lastPing)),
                (localizer.t.healthchecksNextPing, formattedDate(detail.nextPing)),
                (hasSchedule ? localizer.t.healthchecksSchedule : localizer.t.healthchecksTimeout, scheduleValue),
                (localizer.t.healthchecksGracePeriod, secondsValue(detail.grace)),
                (localizer.t.healthchecksTimezone, detail.tz ?? "—"),
                (localizer.t.healthchecksMethods, methodsLabel),
                (localizer.t.healthchecksManualResume, detail.manualResume == true ? localizer.t.yes : localizer.t.no),
                (localizer.t.healthchecksPings, detail.nPings.map(String.init) ?? "—")
            ]) { label, value in
                KeyValueRow(label: label, value: value).padding(.vertical, 4)
            }
        }
    }

    private var channelsSection: some View {
        HomelabPanel(title: localizer.t.healthchecksIntegrations, icon: "bell", accent: healthchecksColor) {
            if detail.hasUUID {
                Button(localizer.t.actionEdit) {
                    showIntegrationsEditor = true
                }
                .font(.subheadline.weight(.medium))
                .tint(healthchecksColor)
                .frame(minHeight: AppTheme.minTarget)
            }
        } content: {
            if detail.channelsList.isEmpty {
                PanelNote(localizer.t.noData)
            } else {
                PanelRows(resolvedIntegrationRows) { row in
                    integrationRow(row)
                }
            }
        }
    }

    private var pingsSection: some View {
        HomelabPanel(title: localizer.t.healthchecksPings, icon: "waveform.path.ecg", accent: healthchecksColor) {
            HeaderCount(value: pings.count)
        } content: {
            if pings.isEmpty {
                PanelNote(localizer.t.noData)
            } else {
                let visible = min(pingVisibleCount, pings.count)
                PanelRows(Array(pings.prefix(visible))) { ping in
                    Button {
                        if ping.bodyUrl != nil {
                            Task { await fetchPingBody(ping) }
                        }
                    } label: {
                        HealthchecksPingRow(ping: ping)
                    }
                    .buttonStyle(.plain)
                    .allowsHitTesting(ping.bodyUrl != nil)
                }
                if pings.count > visible {
                    loadMoreButton(localizer.t.healthchecksLoadMorePings) { pingVisibleCount += 30 }
                }
            }
        }
    }

    private func loadMoreButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(AppTheme.motion, action)
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(healthchecksColor)
        }
        .buttonStyle(.tile)
    }

    private var flipsSection: some View {
        HomelabPanel(title: localizer.t.healthchecksFlips, icon: "arrow.left.arrow.right", accent: healthchecksColor) {
            HeaderCount(value: flips.count)
        } content: {
            if flips.isEmpty {
                PanelNote(localizer.t.noData)
            } else {
                let visible = min(flipVisibleCount, flips.count)
                PanelRows(Array(flips.prefix(visible))) { flip in
                    PanelRow(title: Formatters.formatDate(flip.timestamp)) {
                        StatusBadge(status: flip.isUp ? "up" : "down")
                    }
                }
                if flips.count > visible {
                    loadMoreButton(localizer.t.healthchecksLoadMoreFlips) { flipVisibleCount += 30 }
                }
            }
        }
    }

    private var scheduleValue: String {
        if let schedule = detail.schedule, !schedule.isEmpty {
            return schedule
        }
        return secondsValue(detail.timeout)
    }

    private var statusSubtitle: String {
        var parts: [String] = []
        if let schedule = detail.schedule, !schedule.isEmpty {
            parts.append("\(localizer.t.healthchecksSchedule): \(schedule)")
        } else if let timeout = detail.timeout {
            parts.append("\(localizer.t.healthchecksTimeout): \(timeout)s")
        }
        if let grace = detail.grace {
            parts.append("\(localizer.t.healthchecksGracePeriod): \(grace)s")
        }
        return parts.joined(separator: " · ")
    }

    private var methodsLabel: String {
        if detail.methods == "POST" {
            return localizer.t.healthchecksMethodsPostOnly
        }
        return localizer.t.healthchecksMethodsAll
    }

    private var resolvedIntegrationRows: [IntegrationRowData] {
        detail.channelsList.map { id in
            if let channel = channels.first(where: { $0.id == id || $0.name == id }) {
                return IntegrationRowData(
                    id: channel.id,
                    name: channel.name,
                    detail: "\(channel.kind) · \(channel.id)",
                    icon: channel.iconName
                    )
            }
            return IntegrationRowData(
                id: id,
                name: id,
                detail: id,
                icon: "bell"
            )
        }
    }

    private func integrationRow(_ row: IntegrationRowData) -> some View {
        PanelRow(title: row.name, detail: row.detail, detailLines: 1) {
            IconTile(icon: row.icon, tint: healthchecksColor)
        } trailing: {
            CopyButton(text: row.id)
        }
    }

    private struct IntegrationRowData: Identifiable, Hashable {
        let id: String
        let name: String
        let detail: String
        let icon: String
    }

    private func formattedDate(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return localizer.t.notAvailable }
        return Formatters.formatDate(value)
    }

    private func secondsValue(_ value: Int?) -> String {
        guard let value else { return localizer.t.notAvailable }
        return "\(value)s"
    }

    private func fetchDetail() async {
        state = .loading
        do {
            guard let identifier = detail.apiIdentifier,
                  let client = await servicesStore.healthchecksClient(instanceId: instanceId) else {
                state = .error(.notConfigured)
                return
            }

            let loadedDetail = try await client.getCheck(idOrKey: identifier)
            detail = loadedDetail

            let flipsTask = Task { () -> [HealthchecksFlip] in
                do {
                    return try await client.listFlips(checkIdOrKey: identifier)
                } catch {
                    return []
                }
            }

            let pingsTask = Task { () -> [HealthchecksPing] in
                guard let uuid = loadedDetail.uuid else { return [] }
                do {
                    return try await client.listPings(checkId: uuid)
                } catch {
                    return []
                }
            }

            flips = await flipsTask.value
            pings = await pingsTask.value
            pingVisibleCount = 15
            flipVisibleCount = 15
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }

    private func fetchPingBody(_ ping: HealthchecksPing) async {
        guard let identifier = detail.apiIdentifier else { return }
        do {
            guard let client = await servicesStore.healthchecksClient(instanceId: instanceId) else { return }
            let body = try await client.getPingBody(checkId: identifier, n: ping.n)
            bodyText = body
            showBody = true
        } catch {
            actionError = error.localizedDescription
            showActionError = true
        }
    }

    private func togglePause() async {
        guard let uuid = detail.uuid,
              let client = await servicesStore.healthchecksClient(instanceId: instanceId) else { return }
        do {
            if detail.isPaused {
                try await client.resumeCheck(id: uuid)
            } else {
                try await client.pauseCheck(id: uuid)
            }
            await fetchDetail()
        } catch {
            actionError = error.localizedDescription
            showActionError = true
        }
    }

    private func deleteCheck() async {
        guard let uuid = detail.uuid,
              let client = await servicesStore.healthchecksClient(instanceId: instanceId) else { return }
        do {
            try await client.deleteCheck(id: uuid)
            dismiss()
        } catch {
            actionError = error.localizedDescription
            showActionError = true
        }
    }
}

private struct HealthchecksPingRow: View {
    let ping: HealthchecksPing

    var body: some View {
        PanelRow(title: Formatters.formatDate(ping.date), detail: pingMeta, detailLines: 1) {
            if let duration = ping.duration {
                Text(String(format: "%.2f s", duration))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
            }
            if ping.bodyUrl != nil {
                Image(systemName: "doc.text")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
            StatusBadge(status: pingStatus, compact: true)
        }
        .contentShape(Rectangle())
    }

    private var pingStatus: String {
        switch ping.type.lowercased() {
        case "success": return "up"
        case "fail": return "down"
        default: return ping.type
        }
    }

    private var pingMeta: String {
        var parts: [String] = []
        if let method = ping.method { parts.append(method) }
        if let remote = ping.remoteAddr { parts.append(remote) }
        if parts.isEmpty, let agent = ping.userAgent { parts.append(agent) }
        return parts.joined(separator: " · ")
    }
}

private struct HealthchecksIntegrationsEditor: View {
    let instanceId: UUID
    let check: HealthchecksCheck
    let onComplete: () async -> Void

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.dismiss) private var dismiss

    @State private var availableChannels: [HealthchecksChannel] = []
    @State private var selectedChannelIds: Set<String> = []
    @State private var customChannels: String = ""
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let errorMessage {
                        Notice(tone: .error, text: errorMessage)
                    }

                    if isLoading {
                        SkeletonPanel()
                    } else if availableChannels.isEmpty {
                        HomelabPanel { PanelNote(localizer.t.noData) }
                    } else {
                        HomelabPanel {
                            PanelRows(availableChannels) { channel in
                                Toggle(isOn: Binding(
                                    get: { selectedChannelIds.contains(channel.id) },
                                    set: { newValue in
                                        if newValue {
                                            selectedChannelIds.insert(channel.id)
                                        } else {
                                            selectedChannelIds.remove(channel.id)
                                        }
                                    }
                                )) {
                                    PanelRow(title: channel.name, detail: "\(channel.kind) · \(channel.id)", detailLines: 1) {
                                        IconTile(icon: channel.iconName, tint: healthchecksColor)
                                    } trailing: {
                                        EmptyView()
                                    }
                                }
                                .tint(healthchecksColor)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
                        Text(localizer.t.healthchecksFieldChannels).sectionLabel()
                        TextField(localizer.t.healthchecksChannelsHint, text: $customChannels)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .fieldSurface()
                    }
                }
                .padding(AppTheme.padding)
            }
            .background(AppTheme.background)
            .navigationTitle(localizer.t.healthchecksIntegrations)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localizer.t.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localizer.t.save) { Task { await save() } }
                        .disabled(isSaving)
                        .fontWeight(.semibold)
                }
            }
            .task { await loadChannels() }
        }
    }

    private func loadChannels() async {
        isLoading = true
        defer { isLoading = false }
        do {
            guard let client = await servicesStore.healthchecksClient(instanceId: instanceId) else {
                errorMessage = localizer.t.errorNotConfigured
                return
            }
            let loaded = try await client.listChannels()
            availableChannels = loaded.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            applyInitialSelection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applyInitialSelection() {
        let tokens = parseChannelTokens(check.channels ?? "")
        let availableIds = Set(availableChannels.map(\.id))
        selectedChannelIds = Set(tokens.filter { availableIds.contains($0) })
        let custom = tokens.filter { !availableIds.contains($0) }
        customChannels = custom.joined(separator: ", ")
    }

    private func save() async {
        guard let uuid = check.uuid else {
            errorMessage = localizer.t.healthchecksReadOnly
            return
        }
        isSaving = true
        defer { isSaving = false }

        let customTokens = parseChannelTokens(customChannels)
        let combined = Array(selectedChannelIds) + customTokens.filter { !selectedChannelIds.contains($0) }
        // Send nil (not empty string) when no channels are selected, so the API
        // treats it as a no-op rather than "clear all channels".
        let channelsValue: String? = combined.isEmpty ? nil : combined.joined(separator: ",")

        let payload = HealthchecksCheckPayload(
            name: nil,
            slug: nil,
            tags: nil,
            desc: nil,
            timeout: nil,
            grace: nil,
            schedule: nil,
            tz: nil,
            manualResume: nil,
            methods: nil,
            channels: channelsValue
        )

        do {
            guard let client = await servicesStore.healthchecksClient(instanceId: instanceId) else {
                errorMessage = localizer.t.errorNotConfigured
                return
            }
            try await client.updateCheck(id: uuid, payload: payload)
            await onComplete()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func parseChannelTokens(_ raw: String) -> [String] {
        raw.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

struct HealthchecksBadgesView: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var state: LoadableState<Void> = .idle
    @State private var badges: [String: HealthchecksBadgeFormats] = [:]

    var body: some View {
        NavigationStack {
            ServiceDashboardLayout(
                serviceType: .healthchecks,
                instanceId: instanceId,
                state: state,
                onRefresh: fetchBadges
            ) {
                badgesList
            }
            .navigationTitle(localizer.t.healthchecksBadges)
            .navigationBarTitleDisplayMode(.inline)
            .task { await fetchBadges() }
        }
    }

    private var badgesList: some View {
        let keys = badges.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(keys, id: \.self) { key in
                let formats = badges[key]
                BadgeCard(tag: key, formats: formats)
            }
        }
    }

    private func fetchBadges() async {
        state = .loading
        do {
            guard let client = await servicesStore.healthchecksClient(instanceId: instanceId) else {
                state = .error(.notConfigured)
                return
            }
            let response = try await client.listBadges()
            badges = response.badges
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }

    private struct BadgeCard: View {
        let tag: String
        let formats: HealthchecksBadgeFormats?

        @Environment(Localizer.self) private var localizer

        private var entries: [(String, String)] {
            guard let formats else { return [] }
            return [
                ("svg", formats.svg),
                ("svg3", formats.svg3),
                ("json", formats.json),
                ("json3", formats.json3),
                ("shields", formats.shields),
                ("shields3", formats.shields3)
            ].compactMap { key, value in
                guard let value else { return nil }
                return (key, value)
            }
        }

        var body: some View {
            HomelabPanel(title: tag == "*" ? localizer.t.healthchecksBadgeAll : tag, icon: "tag", accent: healthchecksColor) {

                PanelRows(entries) { format, url in
                    HStack(spacing: AppTheme.tileSpacing) {
                        Text(format)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textMuted)
                            .frame(width: 68, alignment: .leading)
                        Text(url)
                            .font(.caption.monospaced())
                            .foregroundStyle(AppTheme.text)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        CopyButton(text: url)
                    }
                }
            }
        }
    }
}

struct HealthchecksChannelsView: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var state: LoadableState<Void> = .idle
    @State private var channels: [HealthchecksChannel] = []

    var body: some View {
        NavigationStack {
            ServiceDashboardLayout(
                serviceType: .healthchecks,
                instanceId: instanceId,
                state: state,
                onRefresh: fetchChannels
            ) {
                channelsList
            }
            .navigationTitle(localizer.t.healthchecksIntegrations)
            .navigationBarTitleDisplayMode(.inline)
            .task { await fetchChannels() }
        }
    }

    private var channelsList: some View {
        Group {
            if channels.isEmpty && !state.isLoading {
                StateMessage(icon: "bell", title: localizer.t.noData)
            } else {
                HomelabPanel {
                    PanelRows(channels) { channel in
                        PanelRow(title: channel.name, detail: "\(channel.kind) · \(channel.id)", detailLines: 1) {
                            IconTile(icon: channel.iconName, tint: healthchecksColor)
                        } trailing: {
                            CopyButton(text: channel.id)
                        }
                    }
                }
            }
        }
    }

    private func fetchChannels() async {
        state = .loading
        do {
            guard let client = await servicesStore.healthchecksClient(instanceId: instanceId) else {
                state = .error(.notConfigured)
                return
            }
            channels = try await client.listChannels()
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}

private extension HealthchecksChannel {
    var iconName: String {
        switch kind.lowercased() {
        case "email": return "envelope"
        case "sms": return "message"
        case "slack": return "bubble.left.and.bubble.right"
        case "webhook": return "paperplane"
        case "discord": return "bubble.left"
        default: return "bell"
        }
    }

}
