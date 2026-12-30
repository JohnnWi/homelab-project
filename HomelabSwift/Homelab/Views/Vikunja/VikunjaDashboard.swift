import SwiftUI

struct VikunjaDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: VikunjaDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    @State private var refreshId = UUID()

    @State private var adding = false
    @State private var writing = false
    @State private var projectId = 0
    @State private var title = ""

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .vikunja,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                if snapshot.forbidden {
                    card(t.vikunjaInstance, icon: "checklist") {
                        KeyValueRow(label: t.vikunjaVersion, value: snapshot.version)
                        Notice(tone: .warning, text: t.vikunjaForbidden)
                    }
                } else {
                    card(t.vikunjaInstance, icon: "checklist") {
                        KeyValueRow(label: t.vikunjaVersion, value: snapshot.version)
                        KeyValueRow(label: t.vikunjaProjects, value: count(snapshot.projects.count))
                        KeyValueRow(label: t.vikunjaOpen, value: count(snapshot.openCount))
                        Button {
                            projectId = snapshot.projects.first?.id ?? 0
                            title = ""
                            adding = true
                        } label: {
                            Label(t.vikunjaAdd, systemImage: "plus")
                        }
                        .buttonStyle(.filled)
                        .disabled(snapshot.projects.isEmpty || writing)
                        if snapshot.openCount == 0 { PanelNote(t.vikunjaEmpty) }
                    }
                    ForEach(snapshot.projects) { project in
                        if let tasks = snapshot.tasks[project.id], !tasks.isEmpty {
                            card(project.title, icon: "folder") {
                                ForEach(tasks) { task in
                                    Toggle(isOn: Binding(get: { task.done }, set: { done in
                                        submit(snapshot) { client in
                                            try await client.setDone(base: snapshot.base, task: task, done: done)
                                        }
                                    })) {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(task.title).font(.headline)
                                            if let due = task.dueDate {
                                                Text(due, format: .dateTime.day().month().year().hour().minute())
                                                    .font(.caption)
                                            }
                                            if task.priority > 0 {
                                                PanelNote(String(format: t.vikunjaPriority, task.priority))
                                            }
                                        }
                                    }
                                    .accessibilityLabel("\(t.vikunjaDone) \(task.title)")
                                    .disabled(writing)
                                }
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $adding) {
            if let snapshot {
                NavigationStack {
                    Form {
                        Picker(t.vikunjaProject, selection: $projectId) {
                            ForEach(snapshot.projects) { Text($0.title).tag($0.id) }
                        }
                        TextField(t.vikunjaTitle, text: $title)
                    }
                    .navigationTitle(t.vikunjaAdd)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(t.cancel) { adding = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button(t.vikunjaAdd) {
                                let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
                                let id = projectId
                                adding = false
                                submit(snapshot) { client in
                                    try await client.addTask(base: snapshot.base, projectId: id, title: name)
                                }
                            }
                            .disabled(writing || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
        }
        .navigationTitle(ServiceType.vikunja.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    private func card<Content: View>(_ title: String, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.vikunja.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    private func submit(_ source: VikunjaDashboardSnapshot,
                        operation: @escaping (VikunjaAPIClient) async throws -> Void) {
        guard !writing, source.base == snapshot?.base else { return }
        let id = selectedInstanceId
        writing = true
        refreshId = UUID()
        Task {
            defer { writing = false }
            do {
                guard let client = await servicesStore.vikunjaClient(instanceId: id) else {
                    throw APIError.notConfigured
                }
                try await operation(client)
                if selectedInstanceId == id { await fetchDashboard() }
            } catch {
                guard selectedInstanceId == id else { return }
                refreshId = UUID()
                if case .httpError(statusCode: 403, body: _)? = error as? APIError {
                    state = .error(.custom(t.vikunjaForbidden))
                } else {
                    state = .error(error as? APIError ?? .networkError(error))
                }
            }
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .vikunja)
        snapshot = nil
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        let requestId = UUID()
        refreshId = requestId
        guard let client = await servicesStore.vikunjaClient(instanceId: id) else {
            guard refreshId == requestId else { return }
            state = .error(.notConfigured)
            return
        }
        // Keep the content on screen while refreshing: replacing it would cancel pull-to-refresh.
        if case .loaded = state {} else { state = .loading }
        do {
            let result = try await client.getSummary()
            guard refreshId == requestId, id == selectedInstanceId, !Task.isCancelled else { return }
            snapshot = result
            state = .loaded(Void())
        } catch {
            guard refreshId == requestId, id == selectedInstanceId, !Task.isCancelled else { return }
            state = .error(error as? APIError ?? .networkError(error))
        }
    }
}
