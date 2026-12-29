import SwiftUI

struct ImmichDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var snapshot: ImmichDashboardSnapshot?
    @State private var state: LoadableState<Void> = .idle

    private let accent = ServiceType.immich.colors.primary
    private let maxAlbums = 10

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .immich,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: fetchDashboard
        ) {
            if let snapshot {
                serverCard(snapshot)
                libraryCard(snapshot)
                accountCard(snapshot)
                serverWideSection(snapshot)
                albumsSection(snapshot)
            }
        }
        .navigationTitle(ServiceType.immich.displayName)
        .task(id: selectedInstanceId) { await fetchDashboard() }
    }

    private var t: TranslationCatalog { localizer.t }

    private func count(_ value: Int?) -> String { value.map(Formatters.formatNumber) ?? "—" }

    private func bytes(_ value: Int?) -> String { value.map { Formatters.formatBytes(Double($0)) } ?? "—" }

    // MARK: - Panels

    private func serverCard(_ snapshot: ImmichDashboardSnapshot) -> some View {
        card(t.immichServer, icon: "server.rack") {
            Text(snapshot.version)
                .font(.title2.weight(.semibold).monospacedDigit())
            panelContent(snapshot.about) { about in
                if let build = about.build {
                    KeyValueRow(format: t.immichBuild, value: build)
                }
                if !about.components.isEmpty {
                    Text(String(format: t.immichComponents, about.components.joined(separator: " · ")))
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
        }
    }

    private func libraryCard(_ snapshot: ImmichDashboardSnapshot) -> some View {
        card(t.immichLibrary, icon: "photo.on.rectangle") {
            panelContent(snapshot.assets) { assets in
                KeyValueRow(format: t.immichPhotosCount, value: count(assets.images))
                KeyValueRow(format: t.immichVideosCount, value: count(assets.videos))
                KeyValueRow(format: t.immichTotalCount, value: count(assets.total))
            }
        }
    }

    private func accountCard(_ snapshot: ImmichDashboardSnapshot) -> some View {
        card(t.immichAccount, icon: "person") {
            panelContent(snapshot.user) { user in
                Text(user.name)
                    .font(.headline)
                if let used = user.quotaUsage {
                    if let quota = user.quotaSize {
                        CapacityFigures(
                            used: bytes(used),
                            total: bytes(quota),
                            percent: quota > 0 ? Double(used) / Double(quota) * 100 : nil,
                            accent: accent
                        )
                    } else {
                        KeyValueRow(format: t.immichUsed, value: bytes(used))
                    }
                }
            }
        }
    }

    /// Server-wide statistics need an administrator key: without one the panel is simply omitted.
    /// Server-wide statistics need an administrator key: without one the panel is simply omitted.
    @ViewBuilder
    private func serverWideSection(_ snapshot: ImmichDashboardSnapshot) -> some View {
        if !snapshot.server.isForbidden {
            card(t.immichServerWide, icon: "chart.bar") {
                panelContent(snapshot.server) { server in
                    KeyValueRow(format: t.immichPhotosCount, value: count(server.photos))
                    KeyValueRow(format: t.immichVideosCount, value: count(server.videos))
                    KeyValueRow(format: t.immichUsed, value: bytes(server.usage))
                }
            }
        }
        if let users = snapshot.server.value?.users, !users.isEmpty {
            HomelabPanel(title: t.immichUsers, icon: "person.2", accent: accent) {
                HeaderCount(value: users.count)
            } content: {
                PanelRows(users) { user in
                    PanelRow(
                        title: user.name,
                        detail: String(format: t.immichPhotosCount, count(user.photos)) + " · " +
                            String(format: t.immichVideosCount, count(user.videos))
                    ) {
                        Text(bytes(user.usage))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppTheme.text)
                    }
                }
            }
        }
    }

    private func albumsSection(_ snapshot: ImmichDashboardSnapshot) -> some View {
        let albums = snapshot.albums.value?.albums
        return HomelabPanel(title: String(format: t.immichAlbums, count(albums?.count)), icon: "rectangle.stack", accent: accent) {
            panelContent(snapshot.albums) { list in
                PanelNote(list.albums.isEmpty ? t.immichNoAlbums : t.immichTopAlbums)
            }
            PanelRows(Array((albums ?? []).prefix(maxAlbums))) { album in
                PanelRow(title: album.name, detail: String(format: t.immichAlbumAssets, count(album.assetCount))) {
                    if album.shared {
                        Tag(t.immichShared, color: accent)
                    }
                }
            }
        }
    }

    // MARK: - Building blocks

    private func card<Content: View>(_ title: String, icon: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        HomelabPanel(title: title, icon: icon, accent: ServiceType.immich.colors.primary, content: content)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(AppTheme.text)
    }

    @ViewBuilder
    private func panelContent<Value: Sendable, Content: View>(
        _ panel: ImmichPanel<Value>,
        @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch panel {
        case .available(let value):
            content(value)
        case .forbidden:
            unavailable(t.immichForbidden)
        case .failed:
            unavailable(t.immichFailed)
        }
    }

    private func unavailable(_ message: String) -> some View {
        PanelNote(message)
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .immich)
        snapshot = nil
        state = .loading
    }

    private func fetchDashboard() async {
        let id = selectedInstanceId
        guard let client = await servicesStore.immichClient(instanceId: id) else {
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
