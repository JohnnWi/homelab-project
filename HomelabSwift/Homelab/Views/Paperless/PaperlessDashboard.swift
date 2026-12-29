import SwiftUI

struct PaperlessDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: PaperlessDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var busyDocumentId: Int?
    @State private var actionError: String?
    @State private var refreshId = UUID()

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
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                statisticsCard(snapshot.statistics)
                fileTypesCard(snapshot.statistics)
                organizationCard(snapshot)
                documentsSection(snapshot)
            }
        }
        .alert(t.error, isPresented: Binding(
            get: { actionError != nil },
            set: { if !$0 { actionError = nil } }
        )) {
            Button(t.proxmoxOk) { actionError = nil }
        } message: {
            Text(actionError ?? "")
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
        card(t.paperlessStatistics, icon: "doc.text") {
            KeyValueRow(format: t.paperlessTotalCount, value: count(statistics.total))
            KeyValueRow(format: t.paperlessInboxCount, value: count(statistics.inbox))
            KeyValueRow(format: t.paperlessCharactersCount, value: count(statistics.characters))
        }
    }

    @ViewBuilder
    private func fileTypesCard(_ statistics: PaperlessStatistics) -> some View {
        if !statistics.fileTypes.isEmpty {
            let types = Array(statistics.fileTypes.prefix(maxFileTypes))
            let maxCount = max(types.map(\.count).max() ?? 1, 1)
            card(t.paperlessFileTypes, icon: "doc.on.doc") {
                ForEach(types) { type in
                    ShareRow(
                        label: type.mimeType,
                        value: count(type.count),
                        percent: Double(type.count) / Double(maxCount) * 100,
                        tint: ServiceType.paperless.colors.primary
                    )
                }
            }
        }
    }

    private func organizationCard(_ snapshot: PaperlessDashboardSnapshot) -> some View {
        card(t.paperlessOrganization, icon: "tag") {
            countRow(t.paperlessTags, snapshot.tags)
            countRow(t.paperlessCorrespondents, snapshot.correspondents)
            countRow(t.paperlessDocumentTypes, snapshot.documentTypes)
        }
    }

    private func documentsSection(_ snapshot: PaperlessDashboardSnapshot) -> some View {
        card(t.paperlessRecent, icon: "clock") {
            panelContent(snapshot.documents) { documents in
                if documents.isEmpty {
                    unavailable(t.paperlessNoDocuments)
                }
            }
            PanelRows(snapshot.documents.value ?? []) { document in
                documentRow(document, snapshot)
            }
        }
    }

    private func documentActions(_ id: Int, _ snapshot: PaperlessDashboardSnapshot) -> some View {
        Menu {
            assignmentMenu(t.paperlessAssignCorrespondent, snapshot.correspondents) { value in
                edit(id, .setCorrespondent, ["correspondent": value])
            }
            assignmentMenu(t.paperlessAssignDocumentType, snapshot.documentTypes) { value in
                edit(id, .setDocumentType, ["document_type": value])
            }
            Button(t.paperlessReprocess) { edit(id, .reprocess) }
        } label: {
            Image(systemName: "ellipsis.circle")
                .foregroundStyle(accent)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(t.proxmoxActions)
        .disabled(busyDocumentId != nil)
    }

    @ViewBuilder
    private func assignmentMenu(_ title: String, _ panel: PaperlessPanel<PaperlessNames>,
                                assign: @escaping (Int) -> Void) -> some View {
        if let names = panel.value?.names, !names.isEmpty {
            Menu(title) {
                ForEach(names.keys.sorted { (names[$0] ?? "").localizedStandardCompare(names[$1] ?? "") == .orderedAscending }, id: \.self) { key in
                    Button(names[key] ?? "") { assign(key) }
                }
            }
        }
    }

    private func edit(_ documentId: Int, _ method: PaperlessAPIClient.BulkMethod,
                      _ parameters: [String: Int]? = nil) {
        guard busyDocumentId == nil else { return }
        let id = selectedInstanceId
        busyDocumentId = documentId
        Task {
            defer { if id == selectedInstanceId { busyDocumentId = nil } }
            do {
                guard let client = await servicesStore.paperlessClient(instanceId: id) else {
                    throw APIError.notConfigured
                }
                try await client.bulkEdit(documentId: documentId, method: method, parameters: parameters)
                guard id == selectedInstanceId else { return }
                await fetchDashboard()
            } catch {
                guard id == selectedInstanceId else { return }
                actionError = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            }
        }
    }

    /// Ids without a readable name (missing permission or very long lists) are left out.
    private func documentRow(_ document: PaperlessDocument, _ snapshot: PaperlessDashboardSnapshot) -> some View {
        let correspondent = document.correspondentId.flatMap { snapshot.correspondents.value?.names[$0] }
        let documentType = document.documentTypeId.flatMap { snapshot.documentTypes.value?.names[$0] }
        let tags = document.tagIds.compactMap { snapshot.tags.value?.names[$0] }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: AppTheme.tileSpacing) {
                Text(document.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                Spacer(minLength: 0)
                if let created = document.created {
                    Text(day(created))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                }
                if busyDocumentId == document.id {
                    ProgressView().frame(width: 44, height: 44)
                } else {
                    documentActions(document.id, snapshot)
                }
            }
            Group {
                if let correspondent {
                    Text(String(format: t.paperlessCorrespondent, correspondent))
                }
                if let documentType {
                    Text(String(format: t.paperlessDocumentType, documentType))
                }
                if !tags.isEmpty {
                    Text(String(format: t.paperlessDocumentTags, tags.joined(separator: " · ")))
                }
            }
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
        }
        .padding(.vertical, AppTheme.tileSpacing)
    }

    // MARK: - Building blocks

    private func card<Content: View>(_ title: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.paperless.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    private func valueRow(_ label: String, _ value: String) -> some View {
        KeyValueRow(label: label, value: value)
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
        PanelNote(message)
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .paperless)
        actionError = nil
        busyDocumentId = nil
        snapshot = nil
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        guard let client = await servicesStore.paperlessClient(instanceId: id) else {
            guard refreshId == requestId else { return }
            state = .error(.notConfigured)
            return
        }
        // Keep the content on screen while refreshing: replacing it would cancel pull-to-refresh.
        if case .loaded = state {} else { state = .loading }
        do {
            let result = try await client.getDashboardSnapshot()
            guard refreshId == requestId, id == selectedInstanceId, !Task.isCancelled else { return }
            snapshot = result
            state = .loaded(Void())
        } catch {
            guard refreshId == requestId, id == selectedInstanceId, !Task.isCancelled else { return }
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
