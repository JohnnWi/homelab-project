import SwiftUI

struct AdGuardHomeRewritesView: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var rewrites: [AdGuardRewriteEntry] = []
    @State private var rewritesEnabled: Bool?
    @State private var isUpdatingSettings = false
    @State private var newEnabled = true
    @State private var isLoading = true
    @State private var error: Error?
    @State private var isPresentingEditor = false
    @State private var editingEntry: AdGuardRewriteEntry?
    @State private var newDomain = ""
    @State private var newAnswer = ""
    @State private var isSubmitting = false

    var body: some View {
        Group {
            if isLoading {
                SkeletonList()
            } else if let error = error {
                RetryMessage(message: error.localizedDescription) {
                    await fetchRewrites()
                }
            } else {
                HomelabList {
                    if let rewritesEnabled {
                        Toggle(localizer.t.adguardRewrites, isOn: Binding(
                            get: { rewritesEnabled },
                            set: { enabled in
                                Task { await updateRewriteSettings(enabled) }
                            }
                        ))
                        .disabled(isUpdatingSettings)
                    }
                    if rewrites.isEmpty {
                        Text(localizer.t.adguardNoRewrites)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textMuted)
                    } else {
                        ForEach(rewrites) { entry in
                            rewriteRow(entry)
                        }
                    }
                }
            }
        }
        .navigationTitle(localizer.t.adguardRewrites)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    beginAdd()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(localizer.t.adguardAddRewrite)
            }
        }
        .task { await fetchRewrites() }
        .sheet(isPresented: $isPresentingEditor) {
            rewriteEditorSheet
        }
    }

    private func fetchRewrites() async {
        isLoading = true
        error = nil
        do {
            guard let client = await servicesStore.adguardClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            rewrites = try await client.getRewrites()
            // Older servers may support the list without global settings.
            rewritesEnabled = try? await client.getRewriteSettings()
        } catch {
            self.error = error
        }
        isLoading = false
    }

    private func updateRewriteSettings(_ enabled: Bool) async {
        isUpdatingSettings = true
        defer { isUpdatingSettings = false }
        do {
            guard let client = await servicesStore.adguardClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            try await client.updateRewriteSettings(enabled: enabled)
            rewritesEnabled = try await client.getRewriteSettings()
        } catch {
            self.error = error
        }
    }

    private func addRewrite() async {
        let domain = newDomain.trimmingCharacters(in: .whitespacesAndNewlines)
        let answer = newAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !domain.isEmpty, !answer.isEmpty else { return }
        isSubmitting = true
        do {
            guard let client = await servicesStore.adguardClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            try await client.addRewrite(domain: domain, answer: answer, enabled: newEnabled)
            rewrites = try await client.getRewrites()
            isPresentingEditor = false
        } catch {
            self.error = error
        }
        isSubmitting = false
    }

    private func removeRewrite(_ entry: AdGuardRewriteEntry) async {
        do {
            guard let client = await servicesStore.adguardClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            try await client.deleteRewrite(domain: entry.domain, answer: entry.answer)
            rewrites = try await client.getRewrites()
        } catch {
            self.error = error
        }
    }

    private func updateRewrite(_ entry: AdGuardRewriteEntry) async {
        let domain = newDomain.trimmingCharacters(in: .whitespacesAndNewlines)
        let answer = newAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !domain.isEmpty, !answer.isEmpty else { return }
        isSubmitting = true
        do {
            guard let client = await servicesStore.adguardClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            let updated = AdGuardRewriteEntry(domain: domain, answer: answer, enabled: entry.enabled)
            try await client.updateRewrite(target: entry, update: updated)
            rewrites = try await client.getRewrites()
            isPresentingEditor = false
        } catch {
            self.error = error
        }
        isSubmitting = false
    }

    private func beginAdd() {
        editingEntry = nil
        newEnabled = true
        newDomain = ""
        newAnswer = ""
        isPresentingEditor = true
    }

    private func beginEdit(_ entry: AdGuardRewriteEntry) {
        editingEntry = entry
        newDomain = entry.domain
        newAnswer = entry.answer
        isPresentingEditor = true
    }

    private func rewriteRow(_ entry: AdGuardRewriteEntry) -> some View {
        PanelRow(title: entry.domain, detail: entry.answer, detailLines: 1) {
            IconTile(icon: "arrow.triangle.turn.up.right.diamond", tint: ServiceType.adguardHome.colors.primary)
        } trailing: {
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { beginEdit(entry) }
        .accessibilityAddTraits(.isButton)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                Task { await removeRewrite(entry) }
            } label: {
                Label(localizer.t.delete, systemImage: "trash")
            }
        }
    }

    private var rewriteEditorSheet: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(localizer.t.adguardAddRewriteDesc)
                            .sectionLabel()

                        VStack(spacing: 10) {
                            TextField(localizer.t.adguardRewriteDomain, text: $newDomain)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .fieldSurface()
                            TextField(localizer.t.adguardRewriteAnswer, text: $newAnswer)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .fieldSurface()
                            if editingEntry == nil {
                                Toggle(localizer.t.adguardEnabled, isOn: $newEnabled)
                            }
                        }
                        .padding(AppTheme.innerPadding)
                        .panelSurface()
                    }
                }
                .padding(AppTheme.padding)
            }
            .navigationTitle(editingEntry == nil ? localizer.t.adguardAddRewrite : localizer.t.adguardRewrites)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(localizer.t.cancel) { isPresentingEditor = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localizer.t.save) {
                        Task {
                            if let entry = editingEntry {
                                await updateRewrite(entry)
                            } else {
                                await addRewrite()
                            }
                        }
                    }
                    .disabled(isSubmitting || newDomain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || newAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
