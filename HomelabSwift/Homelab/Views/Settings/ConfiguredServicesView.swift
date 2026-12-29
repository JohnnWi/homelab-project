import SwiftUI
import LocalAuthentication

// MARK: - Auth-Gated Wrapper

/// Wraps ConfiguredServicesView with PIN/biometric authentication.
/// Requires auth every time the view appears (enter or return from background).
struct AuthGatedConfiguredServicesView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(\.scenePhase) private var scenePhase

    @State private var isUnlocked = false
    @State private var unlockSessionID = UUID()
    @State private var lastBackgroundDate: Date?

    var body: some View {
        Group {
            if settingsStore.isPinSet && !isUnlocked {
                LockScreenView {
                    unlockSessionID = UUID()
                    isUnlocked = true
                    lastBackgroundDate = nil
                }
                .toolbar(.hidden, for: .tabBar)
            } else {
                ConfiguredServicesView()
                    .id(unlockSessionID)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !settingsStore.isPinSet {
                unlockSessionID = UUID()
                isUnlocked = true
            } else if let lastBg = lastBackgroundDate,
                      Date().timeIntervalSince(lastBg) > 60 {
                // Lock if more than 60 seconds passed in background.
                isUnlocked = false
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background:
                if settingsStore.isPinSet {
                    lastBackgroundDate = Date()
                }
            case .active:
                if settingsStore.isPinSet,
                   let lastBg = lastBackgroundDate,
                   Date().timeIntervalSince(lastBg) > 60 {
                    isUnlocked = false
                }
            default:
                break
            }
        }
        .onChange(of: settingsStore.isPinSet) { _, isPinSet in
            if !isPinSet {
                unlockSessionID = UUID()
                isUnlocked = true
            } else {
                // PIN was just set — require auth.
                isUnlocked = false
            }
        }
    }
}

// MARK: - Service Editor Context

struct ServiceEditorContext: Identifiable {
    let serviceType: ServiceType
    let instanceId: UUID?

    var id: String {
        "\(serviceType.rawValue)-\(instanceId?.uuidString ?? "new")"
    }
}

private enum ServiceConfigGroup: String, Identifiable, CaseIterable {
    case home
    case media

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .home: return "house.fill"
        case .media: return "play.tv.fill"
        }
    }



    var services: [ServiceType] {
        switch self {
        case .home: return ServiceType.homeServices
        case .media: return ServiceType.mediaServices
        }
    }
}

struct ConfiguredServicesView: View {
    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: AppTheme.gridSpacing) {
                    ForEach(ServiceConfigGroup.allCases) { group in
                        NavigationLink {
                            ServiceGroupConfigurationView(group: group)
                        } label: {
                            groupCard(group)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle(localizer.t.settingsConfiguredServices)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func groupCard(_ group: ServiceConfigGroup) -> some View {
        let totalInstances = group.services.reduce(0) { partial, type in
            partial + servicesStore.instances(for: type).count
        }
        let configuredServices = group.services.filter { !servicesStore.instances(for: $0).isEmpty }.count

        return NavigationRow(
            icon: group.iconName,
            title: group == .home ? localizer.t.tabHome : localizer.t.tabMedia,
            detail: "\(configuredServices) / \(group.services.count) \(localizer.t.settingsServices) · \(totalInstances) \(totalInstances == 1 ? localizer.t.settingsInstanceSingular : localizer.t.settingsInstancePlural)"
        )
        .padding(.horizontal, AppTheme.padding)
        .padding(.vertical, 4)
        .panelSurface()
    }
}

private struct ServiceGroupConfigurationView: View {
    let group: ServiceConfigGroup

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(Localizer.self) private var localizer

    @State private var showDeleteInstance: ServiceInstance? = nil
    @State private var showInstanceEditor: ServiceEditorContext? = nil

    private var orderedTypes: [ServiceType] {
        settingsStore.serviceOrder.filter { group.services.contains($0) }
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            ScrollView {
                Group {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(spacing: 16) {
                            ForEach(orderedTypes) { type in
                                serviceSection(type)
                            }
                        }
                    }
                }
                .padding(16)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle(group == .home ? localizer.t.tabHome : localizer.t.tabMedia)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $showInstanceEditor) { context in
            ServiceLoginView(serviceType: context.serviceType, existingInstanceId: context.instanceId)
        }
        .alert(localizer.t.settingsDeleteInstanceTitle, isPresented: .init(
            get: { showDeleteInstance != nil },
            set: { if !$0 { showDeleteInstance = nil } }
        )) {
            Button(localizer.t.cancel, role: .cancel) { }
            Button(localizer.t.delete, role: .destructive) {
                if let instance = showDeleteInstance {
                    HapticManager.medium()
                    servicesStore.deleteInstance(id: instance.id)
                }
            }
        } message: {
            Text(
                [
                    showDeleteInstance?.displayLabel ?? "",
                    localizer.t.settingsDeleteInstanceMessage
                ]
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            )
        }
    }

    private func serviceSection(_ type: ServiceType) -> some View {
        let instances = servicesStore.instances(for: type)
        let preferredId = servicesStore.preferredInstance(for: type)?.id
        return HomelabPanel(spacing: AppTheme.tileSpacing) {
            serviceHeader(type, instanceCount: instances.count)
            ForEach(instances) { instance in
                Hairline()
                instanceRow(instance, type: type, isPreferred: preferredId == instance.id)
            }
            Hairline()
            Button {
                showInstanceEditor = ServiceEditorContext(serviceType: type, instanceId: nil)
            } label: {
                Label(localizer.t.settingsAddInstance, systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                    .frame(maxWidth: .infinity, minHeight: AppTheme.minTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func serviceHeader(_ type: ServiceType, instanceCount: Int) -> some View {
        let isHidden = settingsStore.isServiceHidden(type)
        return HStack(spacing: AppTheme.innerPadding) {
            ServiceIconTile(type: type)
            VStack(alignment: .leading, spacing: 2) {
                Text(type.displayName)
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)
                Text(
                    instanceCount == 0
                        ? localizer.t.settingsNotConnected
                        : "\(instanceCount) \(instanceCount == 1 ? localizer.t.settingsInstanceSingular : localizer.t.settingsInstancePlural)"
                )
                .font(.caption.monospacedDigit())
                .foregroundStyle(AppTheme.textMuted)
                if isHidden {
                    Tag(localizer.t.settingsHiddenBadge)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                headerButton(isHidden ? "eye.slash" : "eye", label: isHidden ? localizer.t.settingsShowService : localizer.t.settingsHideService) {
                    settingsStore.toggleServiceVisibility(type)
                }
                headerButton("arrow.up", label: localizer.t.settingsMoveUp, enabled: settingsStore.canMoveService(type, offset: -1, within: group.services)) {
                    settingsStore.moveService(type, offset: -1, within: group.services)
                }
                headerButton("arrow.down", label: localizer.t.settingsMoveDown, enabled: settingsStore.canMoveService(type, offset: 1, within: group.services)) {
                    settingsStore.moveService(type, offset: 1, within: group.services)
                }
            }
        }
    }

    private func headerButton(_ icon: String, label: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button {
            action()
            HapticManager.light()
        } label: {
            Image(systemName: icon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(enabled ? AppTheme.accent : AppTheme.textMuted.opacity(0.5))
                .frame(width: 40, height: AppTheme.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func instanceRow(_ instance: ServiceInstance, type: ServiceType, isPreferred: Bool) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(spacing: AppTheme.tileSpacing) {
                Text(instance.displayLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                if isPreferred {
                    Tag(localizer.t.badgeDefault, color: AppTheme.accent)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(instance.url)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let fallback = instance.fallbackUrl, !fallback.isEmpty {
                    Text("\(localizer.t.settingsFallbackPrefix): \(fallback)")
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
            HStack(spacing: AppTheme.tileSpacing) {
                if !isPreferred {
                    ActionTile(icon: "star", label: localizer.t.settingsSetDefault) {
                        HapticManager.light()
                        servicesStore.setPreferredInstance(id: instance.id, for: type)
                    }
                }
                ActionTile(icon: "pencil", label: localizer.t.actionEdit) {
                    showInstanceEditor = ServiceEditorContext(serviceType: type, instanceId: instance.id)
                }
                ActionTile(icon: "trash", label: localizer.t.delete, tint: AppTheme.danger) {
                    showDeleteInstance = instance
                }
            }
        }
        .padding(.vertical, 4)
    }
}
