import SwiftUI

struct PaperlessDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: PaperlessDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    private let accent = ServiceType.paperless.colors.primary
    private let maxFileTypes = 5

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .paperless,
            instanceId: selectedInstanceId,
            state: state,
            onRefresh: fetchDashboard
        ) {
            instancePicker
            if let snapshot {
                statisticsCard(snapshot.statistics)
                fileTypesCard(snapshot.statistics)
                organizationCard(snapshot)
                documentsSection(snapshot)
            }
        }
        .navigationTitle(ServiceType.paperless.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    /// Document dates have no time: UTC keeps the day the server sent.
    private func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    // MARK: - Panels

    private func statisticsCard(_ statistics: PaperlessStatistics) -> some View {
        card(t.paperlessStatistics) {
            Text(String(format: t.paperlessTotalCount, count(statistics.total))).font(.title3.bold())
            Text(String(format: t.paperlessInboxCount, count(statistics.inbox)))
            Text(String(format: t.paperlessCharactersCount, count(statistics.characters)))
        }
    }

    @ViewBuilder
    private func fileTypesCard(_ statistics: PaperlessStatistics) -> some View {
        if !statistics.fileTypes.isEmpty {
            card(t.paperlessFileTypes) {
                ForEach(Array(statistics.fileTypes.prefix(maxFileTypes))) { type in
                    valueRow(type.mimeType, count(type.count))
                }
            }
        }
    }

    private func organizationCard(_ snapshot: PaperlessDashboardSnapshot) -> some View {
        card(t.paperlessOrganization) {
            countRow(t.paperlessTags, snapshot.tags)
            countRow(t.paperlessCorrespondents, snapshot.correspondents)
            countRow(t.paperlessDocumentTypes, snapshot.documentTypes)
        }
    }

    @ViewBuilder
    private func documentsSection(_ snapshot: PaperlessDashboardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle(t.paperlessRecent)
            panelContent(snapshot.documents) { documents in
                if documents.isEmpty {
                    unavailable(t.paperlessNoDocuments)
                }
            }
        }
        .padding(.top, 8)
        ForEach(snapshot.documents.value ?? []) { document in
            documentCard(document, snapshot)
        }
    }

    /// Ids without a readable name (missing permission or very long lists) are left out.
    private func documentCard(_ document: PaperlessDocument, _ snapshot: PaperlessDashboardSnapshot) -> some View {
        let correspondent = document.correspondentId.flatMap { snapshot.correspondents.value?.names[$0] }
        let documentType = document.documentTypeId.flatMap { snapshot.documentTypes.value?.names[$0] }
        let tags = document.tagIds.compactMap { snapshot.tags.value?.names[$0] }
        return card(document.title) {
            if let created = document.created {
                Text(day(created))
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)
            }
            if let correspondent {
                Text(String(format: t.paperlessCorrespondent, correspondent))
            }
            if let documentType {
                Text(String(format: t.paperlessDocumentType, documentType))
            }
            if !tags.isEmpty {
                Text(String(format: t.paperlessDocumentTags, tags.joined(separator: " · ")))
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    // MARK: - Building blocks

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(accent)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle(title)
            content()
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard()
    }

    private func valueRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(label).lineLimit(1)
            Spacer()
            Text(value).fontWeight(.semibold)
        }
    }

    @ViewBuilder
    private func countRow(_ label: String, _ panel: PaperlessPanel<PaperlessNames>) -> some View {
        valueRow(label, count(panel.value?.count))
        panelContent(panel) { _ in EmptyView() }
    }

    @ViewBuilder
    private func panelContent<Value: Sendable, Content: View>(
        _ panel: PaperlessPanel<Value>,
        @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch panel {
        case .available(let value):
            content(value)
        case .forbidden:
            unavailable(t.paperlessForbidden)
        case .failed:
            unavailable(t.paperlessFailed)
        }
    }

    private func unavailable(_ message: String) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
    }

    private var instancePicker: some View {
        let instances = servicesStore.instances(for: .paperless)
        return Group {
            if instances.count > 1 {
                VStack(alignment: .leading, spacing: 12) {
                    Text(t.paperlessInstance)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                        .textCase(.uppercase)

                    ForEach(instances) { instance in
                        Button {
                            HapticManager.light()
                            guard instance.id != selectedInstanceId else { return }
                            selectedInstanceId = instance.id
                            servicesStore.setPreferredInstance(id: instance.id, for: .paperless)
                            snapshot = nil
                            state = .loading
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(instance.id == selectedInstanceId ? accent : AppTheme.textMuted.opacity(0.4))
                                    .frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(instance.displayLabel)
                                        .font(.subheadline.weight(.semibold))
                                    Text(instance.url)
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(14)
                            .glassCard(tint: instance.id == selectedInstanceId ? accent.opacity(0.1) : nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        guard let client = await servicesStore.paperlessClient(instanceId: id) else {
            state = .error(.notConfigured)
            return
        }
        // Keep the content on screen while refreshing: replacing it would cancel pull-to-refresh.
        if case .loaded = state {} else { state = .loading }
        do {
            let result = try await client.getDashboardSnapshot()
            guard id == selectedInstanceId, !Task.isCancelled else { return }
            snapshot = result
            state = .loaded(Void())
        } catch {
            guard id == selectedInstanceId, !Task.isCancelled else { return }
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
