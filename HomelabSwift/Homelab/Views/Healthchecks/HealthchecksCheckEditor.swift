import SwiftUI

struct HealthchecksCheckEditor: View {
    let instanceId: UUID
    let existing: HealthchecksCheck?
    let onComplete: () async -> Void

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var slug: String = ""
    @State private var tags: String = ""
    @State private var desc: String = ""
    @State private var timeout: String = ""
    @State private var schedule: String = ""
    @State private var timezone: String = ""
    @State private var grace: String = ""
    @State private var manualResume: Bool = false
    @State private var postOnly: Bool = false
    @State private var checkType: HealthchecksCheckType = .simple
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var availableChannels: [HealthchecksChannel] = []
    @State private var selectedChannelIds: Set<String> = []
    @State private var customChannels: String = ""
    @State private var isLoadingChannels = false
    @State private var initialChannelsRaw: String = ""
     private let smoothAnimation = AppTheme.motion
    private let healthchecksColor = ServiceType.healthchecks.colors.primary

    init(instanceId: UUID, existing: HealthchecksCheck? = nil, onComplete: @escaping () async -> Void) {
        self.instanceId = instanceId
        self.existing = existing
        self.onComplete = onComplete
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let errorMessage {
                        Notice(tone: .error, text: errorMessage)
                    }

                    sectionCard(title: localizer.t.healthchecksBasics, icon: "list.bullet.rectangle", color: healthchecksColor) {
                        fieldRow(title: localizer.t.healthchecksFieldName, text: $name, placeholder: localizer.t.healthchecksFieldName, icon: "textformat")
                        Hairline()
                        fieldRow(title: localizer.t.healthchecksFieldSlug, text: $slug, placeholder: localizer.t.healthchecksSlugHint, icon: "link")
                        Hairline()
                        fieldRow(title: localizer.t.healthchecksFieldTags, text: $tags, placeholder: localizer.t.healthchecksTagsHint, icon: "tag")
                        Hairline()
                        textEditorRow(title: localizer.t.healthchecksFieldDesc, text: $desc, placeholder: localizer.t.healthchecksFieldDesc, icon: "text.alignleft")
                    }

                    sectionCard(title: localizer.t.healthchecksSchedule, icon: "calendar.badge.clock", color: healthchecksColor) {
                        fieldLabel(title: localizer.t.healthchecksFieldType, icon: "switch.2")
                        Picker(localizer.t.healthchecksFieldType, selection: $checkType) {
                            Text(localizer.t.healthchecksTypeSimple).tag(HealthchecksCheckType.simple)
                            Text(localizer.t.healthchecksTypeCron).tag(HealthchecksCheckType.cron)
                        }
                        .pickerStyle(.segmented)


                        if checkType == .simple {
                            fieldRow(title: localizer.t.healthchecksFieldTimeout, text: $timeout, placeholder: localizer.t.healthchecksTimeoutHint, icon: "timer", keyboardType: .numberPad)
                        } else {
                            fieldRow(title: localizer.t.healthchecksFieldSchedule, text: $schedule, placeholder: localizer.t.healthchecksScheduleHint, icon: "calendar")
                            Hairline()
                            fieldRow(title: localizer.t.healthchecksFieldTimezone, text: $timezone, placeholder: localizer.t.healthchecksTimezoneHint, icon: "globe.europe.africa")
                        }

                        Hairline()
                        fieldRow(title: localizer.t.healthchecksFieldGrace, text: $grace, placeholder: localizer.t.healthchecksGraceHint, icon: "hourglass", keyboardType: .numberPad)
                    }

                    sectionCard(title: localizer.t.healthchecksIntegrations, icon: "bolt.horizontal.circle", color: healthchecksColor) {
                        if isLoadingChannels {
                            SkeletonRow()
                        } else if availableChannels.isEmpty {
                            PanelNote(localizer.t.noData)
                        } else {
                            PanelRows(availableChannels) { channel in
                                integrationsToggleRow(channel: channel)
                            }
                        }

                        Hairline()
                        fieldRow(title: localizer.t.healthchecksFieldChannels, text: $customChannels, placeholder: localizer.t.healthchecksChannelsHint, icon: "dot.radiowaves.left.and.right")
                    }

                    sectionCard(title: localizer.t.healthchecksAdvanced, icon: "gearshape", color: healthchecksColor) {
                        toggleRow(title: localizer.t.healthchecksManualResume, icon: "hand.raised", isOn: $manualResume)
                        Hairline()
                        toggleRow(title: localizer.t.healthchecksMethodsPostOnly, icon: "paperplane", isOn: $postOnly)
                    }
                }
                .padding(AppTheme.padding)
            }
            .animation(smoothAnimation, value: checkType)
            .animation(smoothAnimation, value: selectedChannelIds)
            .background(AppTheme.background)
            .navigationTitle(existing == nil ? localizer.t.healthchecksCreateCheck : localizer.t.healthchecksEditCheck)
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
            .onAppear {
                prefill()
                Task { await loadChannels() }
            }
        }
    }

    private func prefill() {
        guard let existing else { return }
        name = existing.name
        slug = existing.slug ?? ""
        tags = existing.tags ?? ""
        desc = existing.desc ?? ""
        timeout = existing.timeout.map(String.init) ?? ""
        schedule = existing.schedule ?? ""
        timezone = existing.tz ?? ""
        grace = existing.grace.map(String.init) ?? ""
        initialChannelsRaw = existing.channels ?? ""
        customChannels = initialChannelsRaw
        manualResume = existing.manualResume ?? false
        postOnly = existing.methods == "POST"
        checkType = existing.schedule == nil || existing.schedule?.isEmpty == true ? .simple : .cron
    }

    private func save() async {
        errorMessage = nil
        let trimmedName = trimmedOrNil(name)
        if trimmedName == nil {
            errorMessage = localizer.t.healthchecksNameRequired
            return
        }
        if checkType == .cron, schedule.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = localizer.t.healthchecksScheduleRequired
            return
        }
        if checkType == .simple, Int(timeout) == nil {
            errorMessage = localizer.t.healthchecksTimeoutRequired
            return
        }
        if existing != nil, existing?.hasUUID != true {
            errorMessage = localizer.t.healthchecksReadOnly
            return
        }

        isSaving = true
        defer { isSaving = false }

        let methodsValue: String? = postOnly ? "POST" : nil
        let scheduleValue: String? = checkType == .cron ? trimmedOrNil(schedule) : nil
        let timezoneValue: String? = checkType == .cron ? trimmedOrNil(timezone) : nil
        let channelsValue: String? = {
            let customTokens = parseChannelTokens(customChannels)
            let combined = Array(selectedChannelIds) + customTokens.filter { !selectedChannelIds.contains($0) }
            if combined.isEmpty { return nil }
            return combined.joined(separator: ",")
        }()

        let payload = HealthchecksCheckPayload(
            name: trimmedName,
            slug: trimmedOrNil(slug),
            tags: trimmedOrNil(tags),
            desc: trimmedOrNil(desc),
            timeout: checkType == .simple ? Int(timeout) : nil,
            grace: Int(grace),
            schedule: scheduleValue,
            tz: timezoneValue,
            manualResume: manualResume,
            methods: methodsValue,
            channels: channelsValue
        )

        do {
            guard let client = await servicesStore.healthchecksClient(instanceId: instanceId) else {
                errorMessage = localizer.t.errorNotConfigured
                return
            }
            if let existing, let uuid = existing.uuid {
                try await client.updateCheck(id: uuid, payload: payload)
            } else {
                try await client.createCheck(payload)
            }
            await onComplete()
            dismiss()
        } catch let apiError as APIError {
            errorMessage = apiError.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadChannels() async {
        guard availableChannels.isEmpty else {
            applyChannelSelection(from: initialChannelsRaw)
            return
        }
        isLoadingChannels = true
        defer { isLoadingChannels = false }
        do {
            guard let client = await servicesStore.healthchecksClient(instanceId: instanceId) else { return }
            let loaded = try await client.listChannels()
            availableChannels = loaded.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            applyChannelSelection(from: initialChannelsRaw)
        } catch {
            availableChannels = []
        }
    }

    private func applyChannelSelection(from raw: String) {
        let tokens = parseChannelTokens(raw)
        let availableIds = Set(availableChannels.map(\.id))
        selectedChannelIds = Set(tokens.filter { availableIds.contains($0) })
        let custom = tokens.filter { !availableIds.contains($0) }
        customChannels = custom.joined(separator: ", ")
    }

    private func parseChannelTokens(_ raw: String) -> [String] {
        raw.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func sectionCard(title: String, icon: String, color: Color, @ViewBuilder content: @escaping () -> some View) -> some View {
        HomelabPanel(title: title, icon: icon, accent: color, spacing: AppTheme.innerPadding, content: content)
    }

    private func fieldRow(
        title: String,
        text: Binding<String>,
        placeholder: String,
        icon: String,
        keyboardType: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel(title: title, icon: icon)
            TextField(placeholder, text: text)
                .keyboardType(keyboardType)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .fieldSurface()
                .accessibilityLabel(title)
        }
    }

    private func textEditorRow(title: String, text: Binding<String>, placeholder: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel(title: title, icon: icon)
            TextField(placeholder, text: text, axis: .vertical)
                .lineLimit(4...10)
                .padding(.vertical, AppTheme.innerPadding)
                .fieldSurface()
                .accessibilityLabel(title)
        }
    }

    private func toggleRow(title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: AppTheme.tileSpacing) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.text)
            }
        }
        .tint(healthchecksColor)
        .frame(minHeight: AppTheme.minTarget)
    }

    private func integrationsToggleRow(channel: HealthchecksChannel) -> some View {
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

    private func fieldLabel(title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(title).font(.caption.weight(.medium))
        }
        .foregroundStyle(AppTheme.textMuted)
    }

    private func trimmedOrNil(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

}

private enum HealthchecksCheckType: String, CaseIterable {
    case simple
    case cron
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
