import SwiftUI
import UIKit

/// Frame of every service screen: accent wash, instance menu, loading, error and offline states,
/// pull to refresh. New service screens start from it.

struct ServiceDashboardLayout<T, Content: View>: View {
    let serviceType: ServiceType
    let instanceId: UUID
    let state: LoadableState<T>
    let onRefresh: () async -> Void
    let showTailscaleQuickAccess: Bool
    let onSelectInstance: ((UUID) -> Void)?
    @ViewBuilder let content: () -> Content

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    var isUnreachable: Bool {
        servicesStore.reachability(for: instanceId) == false
    }

    private var suppressTailscaleQuickAccess: Bool {
        !servicesStore.instances(for: .pangolin).isEmpty && servicesStore.isTailscaleConnected
    }

    private var stateChangeToken: String {
        switch state {
        case .idle:
            return "idle"
        case .loading:
            return "loading"
        case .loaded:
            return "loaded"
        case .error(let apiError):
            return "error:\(apiError.localizedDescription)"
        case .offline:
            return "offline"
        }
    }

    init(
        serviceType: ServiceType,
        instanceId: UUID,
        state: LoadableState<T>,
        showTailscaleQuickAccess: Bool = false,
        onSelectInstance: ((UUID) -> Void)? = nil,
        onRefresh: @escaping () async -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.serviceType = serviceType
        self.instanceId = instanceId
        self.state = state
        self.onRefresh = onRefresh
        self.showTailscaleQuickAccess = showTailscaleQuickAccess
        self.onSelectInstance = onSelectInstance
        self.content = content
    }

    var body: some View {
        ZStack(alignment: .top) {
            switch state {
            case .idle, .loading:
                LoadingScreen()
            case .error(let apiError):
                ServiceErrorView(error: apiError, retryAction: onRefresh)
            case .offline:
                ServiceErrorView(
                    error: .networkError(NSError(domain: "Network", code: -1009)),
                    isOffline: true,
                    retryAction: onRefresh
                )
            case .loaded:
                ScrollView {
                    LazyVStack(spacing: AppTheme.gridSpacing) {
                        content()
                    }
                    .padding(AppTheme.padding)
                }
                .refreshable {
                    await onRefresh()
                }
            }

            if isUnreachable && !state.isLoading {
                VStack(spacing: 8) {
                    OfflineBanner(serviceName: serviceType.displayName) {
                        Task { await servicesStore.checkReachability(for: instanceId) }
                    }
                    if showTailscaleQuickAccess && !suppressTailscaleQuickAccess {
                        tailscaleQuickAccess
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .servicePageBackground(serviceType.colors.primary)
        .navigationSubtitle(showsInstanceName ? currentInstanceName : "")
        .toolbar { instanceMenu }
        .onChange(of: stateChangeToken) { _, _ in
            AppLogger.shared.stateTransition(service: serviceType.displayName, state: state)
        }
        .task(id: stateChangeToken) {
            if case .loaded = state {
                servicesStore.markInstanceReachable(instanceId)
            }
        }
    }

    // MARK: - Instances

    private var instances: [ServiceInstance] {
        servicesStore.instances(for: serviceType)
    }

    /// One menu in the bar for every service with more than one instance. It stays reachable
    /// when the current instance is offline.
    @ToolbarContentBuilder
    private var instanceMenu: some ToolbarContent {
        if instances.count > 1, let onSelectInstance {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker(
                        localizer.t.dashboardInstances,
                        selection: Binding(
                            get: { instanceId },
                            set: { id in
                                guard id != instanceId else { return }
                                HapticManager.light()
                                onSelectInstance(id)
                            }
                        )
                    ) {
                        ForEach(instances) { instance in
                            Text(instance.displayLabel).tag(instance.id)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Image(systemName: "server.rack")
                }
                .accessibilityLabel(localizer.t.dashboardInstances)
                .accessibilityValue(currentInstanceName)
            }
        }
    }

    private var currentInstanceName: String {
        instances.first { $0.id == instanceId }?.displayLabel ?? ""
    }

    private var showsInstanceName: Bool {
        onSelectInstance != nil && instances.count > 1
    }

    private var tailscaleQuickAccess: some View {
        Button {
            HapticManager.medium()
            if let url = URL(string: "tailscale://app") {
                UIApplication.shared.open(url, options: [:]) { success in
                    if !success, let appStoreUrl = URL(string: "https://apps.apple.com/app/tailscale/id1475387142") {
                        UIApplication.shared.open(appStoreUrl)
                    }
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: servicesStore.isTailscaleConnected ? "shield.checkered" : "network.badge.shield.half.filled")
                    .font(.body)
                    .foregroundStyle(servicesStore.isTailscaleConnected ? AppTheme.running : AppTheme.info)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(servicesStore.isTailscaleConnected ? localizer.t.tailscaleConnected : localizer.t.tailscaleOpen)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                    Text(servicesStore.isTailscaleConnected ? localizer.t.tailscaleSecure : localizer.t.tailscaleOpenDesc)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(AppTheme.innerPadding)
            .panelSurface(cornerRadius: AppTheme.smallRadius)
            .padding(.horizontal, AppTheme.padding)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Two-column grid helper

let twoColumnGrid = [
    GridItem(.flexible(), spacing: AppTheme.tileSpacing),
    GridItem(.flexible(), spacing: AppTheme.tileSpacing)
]
