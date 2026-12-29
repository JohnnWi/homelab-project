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
        card(t.immichServer) {
            Text(snapshot.version).font(.title3.weight(.semibold).monospacedDigit())
            panelContent(snapshot.about) { about in
                if let build = about.build {
                    Text(String(format: t.immichBuild, build))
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
        card(t.immichLibrary) {
            panelContent(snapshot.assets) { assets in
                Text(String(format: t.immichPhotosCount, count(assets.images)))
                Text(String(format: t.immichVideosCount, count(assets.videos)))
                Text(String(format: t.immichTotalCount, count(assets.total)))
            }
        }
    }

    private func accountCard(_ snapshot: ImmichDashboardSnapshot) -> some View {
        card(t.immichAccount) {
            panelContent(snapshot.user) { user in
                Text(user.name).fontWeight(.semibold)
                if let used = user.quotaUsage {
                    if let quota = user.quotaSize {
                        Text(String(format: t.immichQuota, bytes(used), bytes(quota)))
                    } else {
                        Text(String(format: t.immichUsed, bytes(used)))
                    }
                }
            }
        }
    }

    /// Server-wide statistics need an administrator key: without one the panel is simply omitted.
    @ViewBuilder
    private func serverWideSection(_ snapshot: ImmichDashboardSnapshot) -> some View {
        if !snapshot.server.isForbidden {
            card(t.immichServerWide) {
                panelContent(snapshot.server) { server in
                    Text(String(format: t.immichPhotosCount, count(server.photos)))
                    Text(String(format: t.immichVideosCount, count(server.videos)))
                    Text(String(format: t.immichUsed, bytes(server.usage)))
                }
            }
        }
        if let users = snapshot.server.value?.users, !users.isEmpty {
            sectionTitle(t.immichUsers)
                .padding(.top, 8)
            ForEach(users) { user in
                card(user.name) {
                    Text(String(format: t.immichUsed, bytes(user.usage)))
                    Text(
                        String(format: t.immichPhotosCount, count(user.photos)) + " · " +
                            String(format: t.immichVideosCount, count(user.videos))
                    )
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                }
            }
        }
    }

    @ViewBuilder
    private func albumsSection(_ snapshot: ImmichDashboardSnapshot) -> some View {
        let albums = snapshot.albums.value?.albums
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle(String(format: t.immichAlbums, count(albums?.count)))
            panelContent(snapshot.albums) { list in
                Text(list.albums.isEmpty ? t.immichNoAlbums : t.immichTopAlbums)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
        .padding(.top, 8)
        ForEach(Array((albums ?? []).prefix(maxAlbums))) { album in
            card(album.name) {
                HStack {
                    Text(String(format: t.immichAlbumAssets, count(album.assetCount)))
                    Spacer()
                    if album.shared {
                        Text(t.immichShared).foregroundStyle(accent)
                    }
                }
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
        .padding(AppTheme.padding)
        .panelSurface()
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
        Text(message)
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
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
