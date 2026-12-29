import SwiftUI

// Maps to app/(tabs)/_layout.tsx
// iOS 26: TabView automatically gets Liquid Glass tab bar.
// The entire custom GlassTabBar.tsx (342 lines) is replaced by native TabView.

struct ContentView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            TabView {
                Tab(localizer.t.tabHome, systemImage: "house.fill") {
                    HomeView()
                }

                Tab(localizer.t.tabMedia, systemImage: "play.tv.fill") {
                    MediaDashboardView()
                }

                Tab(localizer.t.tabBookmarks, systemImage: "bookmark.fill") {
                    BookmarksView()
                }

                Tab(localizer.t.tabSettings, systemImage: "gearshape.fill") {
                    SettingsView()
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)

            // Update popup overlay
            if settingsStore.showUpdatePopup, let version = settingsStore.availableUpdateVersion {
                UpdatePopupView(
                    version: version,
                    changelog: settingsStore.availableUpdateChangelog,
                    onUpdate: {
                        if let urlString = settingsStore.availableUpdateURL, let url = URL(string: urlString) {
                            openURL(url)
                        }
                        settingsStore.dismissUpdatePopup()
                    },
                    onDismiss: {
                        settingsStore.dismissUpdatePopup()
                    }
                )
                .transition(.opacity)
            }
        }
        .animation(AppTheme.motion, value: settingsStore.showUpdatePopup)
        .preferredColorScheme(colorScheme)
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                // Network lifecycle is managed at App level.
                Task { await settingsStore.checkForUpdatesIfNeeded() }
            default:
                break
            }
        }
    }

    private var colorScheme: ColorScheme? {
        switch settingsStore.theme {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

// MARK: - Update Popup

struct UpdatePopupView: View {
    let version: String
    let changelog: String?
    let onUpdate: () -> Void
    let onDismiss: () -> Void
    @Environment(Localizer.self) private var localizer

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture { onDismiss() }.accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppTheme.padding) {
                HStack(spacing: AppTheme.innerPadding) {
                    IconTile(icon: "arrow.down.circle", size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(localizer.t.updatePopupTitle)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(AppTheme.text)
                        Text("v\(version)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(AppTheme.textMuted)
                            .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(localizer.t.close)
                }

                if let changelog, !changelog.isEmpty {
                    Hairline()
                    ScrollView {
                        Text(changelog)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 180, maxHeight: 380)
                    Hairline()
                } else {
                    Text(localizer.t.updatePopupBody)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                }

                Button(action: onUpdate) {
                    Text(localizer.t.settingsUpdateAction).frame(maxWidth: .infinity)
                }
                .buttonStyle(.filled)
            }
            .padding(20)
            .background(AppTheme.surfaceRaised, in: RoundedRectangle(cornerRadius: AppTheme.sheetRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppTheme.sheetRadius, style: .continuous)
                    .strokeBorder(AppTheme.border, lineWidth: 1)
            }
            .padding(.horizontal, 20)
            .accessibilityAddTraits(.isModal)
        }
    }
}
