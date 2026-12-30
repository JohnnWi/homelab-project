import SwiftUI
import LocalAuthentication
import UIKit

// Maps to app/(tabs)/settings/index.tsx

struct SettingsView: View {
    @Environment(ServicesStore.self) private var servicesStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(Localizer.self) private var localizer

    @State private var showDisableSecurityAlert = false
    @State private var showChangePinFlow = false
    @State private var changePinStep: ChangePinStep = .currentPin
    @State private var currentPinInput = ""
    @State private var newPinInput = ""
    @State private var confirmPinInput = ""
    @State private var changePinError: String? = nil
    @State private var showDebugLogs = false
    @State private var showDebugAuthPin = false
    @State private var debugAuthPin = ""
    @State private var debugAuthError: String? = nil
    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    Group {
                        VStack(spacing: 24) {
                            // Title
                            HStack {
                                Text(localizer.t.tabSettings).font(.largeTitle.weight(.semibold)).foregroundStyle(AppTheme.text).accessibilityAddTraits(.isHeader)
                                Spacer()
                            }
                            .padding(.top, 8)

                            updateBannerSection
                            servicesSection
                            themeSection
                            appIconSection


                            languageSection
                            securitySection
                            backupSection
                            contactsSection
                            debugSection
                            versionSection
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button(localizer.t.confirm) {
                            endEditing()
                        }
                    }
                }
            }
            .onTapGesture { endEditing() }
            .navigationBarHidden(true)
        }
        .onAppear {
            Task {
                await settingsStore.checkForUpdatesIfNeeded()
            }
        }
        .sheet(isPresented: $showDebugLogs) {
            DebugLogsView()
        }
        .alert(localizer.t.securityEnterPin, isPresented: $showDebugAuthPin) {
            SecureField(localizer.t.securityEnterPinDesc, text: $debugAuthPin)
                .keyboardType(.numberPad)
            Button(localizer.t.cancel, role: .cancel) {
                debugAuthPin = ""
                debugAuthError = nil
            }
            Button(localizer.t.confirm) {
                if settingsStore.verifyPin(debugAuthPin) {
                    showDebugAuthPin = false
                    debugAuthPin = ""
                    debugAuthError = nil
                    showDebugLogs = true
                } else {
                    debugAuthError = localizer.t.securityWrongPin
                    debugAuthPin = ""
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        debugAuthError = nil
                    }
                }
            }
        } message: {
            Text(debugAuthError ?? localizer.t.debugLogsAuthMessage)
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var updateBannerSection: some View {
        if let latest = settingsStore.availableUpdateVersion {
            HomelabPanel(title: localizer.t.settingsUpdateBannerTitle, icon: "arrow.down.circle", spacing: AppTheme.innerPadding) {
                Text(String(format: localizer.t.settingsUpdateBannerBody, latest, appVersion))
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                HStack(spacing: AppTheme.tileSpacing) {
                    Button {
                        if let urlString = settingsStore.availableUpdateURL,
                           let url = URL(string: urlString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Text(localizer.t.settingsUpdateAction).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.filled)
                    Button {
                        settingsStore.dismissUpdateBanner()
                    } label: {
                        Text(localizer.t.settingsUpdateDismiss)
                            .font(.body.weight(.medium))
                            .foregroundStyle(AppTheme.accent)
                    }
                    .buttonStyle(.tile)
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(title.sentenceCased()).sectionLabel()
            VStack(spacing: 0, content: content).padding(.horizontal, AppTheme.padding).padding(.vertical, 4).panelSurface()
        }
    }

    private var themeSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.settingsTheme.sentenceCased()).sectionLabel()
            Picker(localizer.t.settingsTheme, selection: Binding(
                get: { settingsStore.theme },
                set: { mode in
                    settingsStore.theme = mode
                    HapticManager.light()
                }
            )) {
                ForEach(ThemeMode.allCases, id: \.self) { mode in
                    Text(themeLabel(mode)).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }


    @ViewBuilder
    private var appIconSection: some View {
        if UIApplication.shared.supportsAlternateIcons {
            section(localizer.t.settingsAppIcon) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: AppTheme.tileSpacing), count: 3), spacing: AppTheme.tileSpacing) {
                    ForEach(AppIconOption.allCases, id: \.self) { iconOption in
                        let selected = settingsStore.appIcon == iconOption
                        Button {
                            settingsStore.setAppIcon(iconOption)
                            HapticManager.light()
                        } label: {
                            appIconPreview(for: iconOption).frame(width: 56, height: 56).frame(maxWidth: .infinity).padding(.vertical, AppTheme.innerPadding).selectionOutline(selected).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(label(for: iconOption))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, AppTheme.tileSpacing)
            }
        }
    }

    private var languageSection: some View {
        section(localizer.t.settingsLanguage) {
            HStack(spacing: AppTheme.tileSpacing) {
                ForEach(Language.allCases, id: \.self) { lang in
                    let selected = settingsStore.language == lang
                    Button {
                        settingsStore.language = lang
                        localizer.language = lang
                        HapticManager.light()
                    } label: {
                        Text(lang.flagEmoji)
                            .font(.title)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .selectionOutline(selected)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(lang.displayName)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.vertical, AppTheme.tileSpacing)
        }
    }

    private func label(for icon: AppIconOption) -> String {
        switch icon {
        case .default:
            return localizer.t.settingsAppIconDefault
        case .dark:
            return localizer.t.settingsAppIconDark
        case .clearLight:
            return localizer.t.settingsAppIconClearLight
        case .clearDark:
            return localizer.t.settingsAppIconClearDark
        case .tintedLight:
            return localizer.t.settingsAppIconTintedLight
        case .tintedDark:
            return localizer.t.settingsAppIconTintedDark
        }
    }

    private var contactsSection: some View {
        section(localizer.t.settingsContacts) {
            ContactRow(
                title: localizer.t.settingsContactTelegram,
                iconUrl: "https://cdn.jsdelivr.net/gh/selfhst/icons/png/telegram.png",
                fallbackSystemName: "paperplane",
                url: "https://t.me/andreacipcip"
            )
            Hairline()
            ContactRow(
                title: localizer.t.settingsContactReddit,
                iconUrl: "https://cdn.jsdelivr.net/gh/selfhst/icons/png/reddit.png",
                fallbackSystemName: "bubble.left.and.bubble.right",
                url: "https://www.reddit.com/user/finalyxre/"
            )
            Hairline()
            ContactRow(
                title: localizer.t.settingsContactLinuxUpdate,
                iconUrl: "https://cdn.jsdelivr.net/gh/selfhst/icons/png/github.png",
                fallbackSystemName: "chevron.left.forwardslash.chevron.right",
                url: "https://github.com/JohnnWi/homelab-project"
            )
        }
    }

    @ViewBuilder
    private func appIconPreview(for icon: AppIconOption) -> some View {
        if let image = UIImage(named: icon.previewAssetName) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        } else {
            Image(systemName: settingsStore.appIcon == icon ? "app.badge.fill" : "app")
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(settingsStore.appIcon == icon ? AppTheme.accent : AppTheme.textMuted)
        }
    }

    private var versionSection: some View {
        section(localizer.t.settingsVersion) {
            PanelRow(title: appVersion) {
                IconTile(icon: "app.badge")
            } trailing: {
                EmptyView()
            }
        }
    }


    private var servicesSection: some View {
        section(localizer.t.settingsServices) {
            NavigationLink {
                AuthGatedConfiguredServicesView()
            } label: {
                PanelRow(title: localizer.t.settingsConfiguredServices) {
                    IconTile(icon: "server.rack")
                } trailing: {
                    if settingsStore.isPinSet {
                        Image(systemName: "lock")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .accessibilityHidden(true)
                    }
                    chevron
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(AppTheme.textMuted)
            .accessibilityHidden(true)
    }


    private var debugSection: some View {
        section(localizer.t.settingsDebug) {
            Button {
                HapticManager.light()
                if settingsStore.isPinSet {
                    showDebugAuthPin = true
                } else {
                    showDebugLogs = true
                }
            } label: {
                NavigationRow(icon: "terminal", title: localizer.t.settingsDebugLogs)
            }
            .buttonStyle(.plain)
        }
    }


    // MARK: - Security Section

    private var securitySection: some View {
        section(localizer.t.securityTitle) {
            if settingsStore.isPinSet {
                biometricRow

                Button {
                    changePinStep = .currentPin
                    currentPinInput = ""
                    newPinInput = ""
                    confirmPinInput = ""
                    changePinError = nil
                    showChangePinFlow = true
                } label: {
                    NavigationRow(icon: "key", title: localizer.t.securityChangePin)
                }
                .buttonStyle(.plain)
                Hairline()

                Button {
                    showDisableSecurityAlert = true
                } label: {
                    HStack(spacing: AppTheme.innerPadding) {
                        IconTile(icon: "lock.slash", tint: AppTheme.danger)
                        Text(localizer.t.securityDisable)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppTheme.danger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: AppTheme.minTarget)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    changePinStep = .newPin
                    currentPinInput = ""
                    newPinInput = ""
                    confirmPinInput = ""
                    changePinError = nil
                    showChangePinFlow = true
                    HapticManager.light()
                } label: {
                    NavigationRow(icon: "lock.open", title: localizer.t.securitySetupPin)
                }
                .buttonStyle(.plain)
            }
        }.alert(localizer.t.securityDisableConfirm, isPresented: $showDisableSecurityAlert) {
            Button(localizer.t.cancel, role: .cancel) { }
            Button(localizer.t.securityDisable, role: .destructive) {
                settingsStore.clearSecurity()
                HapticManager.medium()
            }
        } message: {
            Text(localizer.t.securityDisableMessage)
        }.fullScreenCover(isPresented: $showChangePinFlow) {
            changePinView
        }
    }

    @ViewBuilder
    private var biometricRow: some View {
        let context = LAContext()
        let canUseBiometric = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        let biometricLabel = context.biometryType == .faceID ? localizer.t.securityFaceId : localizer.t.securityTouchId
        if canUseBiometric {
            PanelRow(title: biometricLabel, detail: localizer.t.securityBiometricDesc) {
                IconTile(icon: context.biometryType == .faceID ? "faceid" : "touchid")
            } trailing: {
                Toggle(biometricLabel, isOn: Binding(
                    get: { settingsStore.biometricEnabled },
                    set: { settingsStore.biometricEnabled = $0 }
                )).labelsHidden().tint(AppTheme.accent)
            }
            Hairline()
        }
    }

    // MARK: - Backup Section

    private var backupSection: some View {
        section(localizer.t.backupTitle) {
            NavigationLink(destination: BackupView()) {
                NavigationRow(icon: "arrow.triangle.2.circlepath", title: localizer.t.backupTitle, detail: localizer.t.backupInfoDesc)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Change PIN Flow

    @ViewBuilder
    private var changePinView: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            VStack {
                HStack {
                    Button {
                        showChangePinFlow = false
                    } label: {
                        Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(AppTheme.text).frame(width: AppTheme.minTarget, height: AppTheme.minTarget).contentShape(Rectangle())
                    }
                    .accessibilityLabel(localizer.t.close)
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 8)

                switch changePinStep {
                case .currentPin:
                    PinEntryView(
                        pin: $currentPinInput,
                        title: localizer.t.securityCurrentPin,
                        subtitle: localizer.t.securityCurrentPinDesc,
                        errorMessage: changePinError,
                        onComplete: { pin in
                            if settingsStore.verifyPin(pin) {
                                changePinError = nil
                                currentPinInput = ""
                                withAnimation {
                                    changePinStep = .newPin
                                }
                            } else {
                                changePinError = localizer.t.securityWrongPin
                                currentPinInput = ""
                                HapticManager.error()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                    changePinError = nil
                                }
                            }
                        }
                    )

                case .newPin:
                    PinEntryView(
                        pin: $newPinInput,
                        title: localizer.t.securityNewPin,
                        subtitle: localizer.t.securityNewPinDesc,
                        onComplete: { _ in
                            withAnimation {
                                changePinStep = .confirmNewPin
                            }
                        }
                    )

                case .confirmNewPin:
                    PinEntryView(
                        pin: $confirmPinInput,
                        title: localizer.t.securityConfirmPin,
                        subtitle: localizer.t.securityConfirmPinDesc,
                        errorMessage: changePinError,
                        onComplete: { pin in
                            if pin == newPinInput {
                                do {
                                    try settingsStore.savePin(pin)
                                } catch {
                                    changePinError = error.localizedDescription
                                    return
                                }
                                HapticManager.success()
                                showChangePinFlow = false
                            } else {
                                changePinError = localizer.t.securityPinMismatch
                                confirmPinInput = ""
                                newPinInput = ""
                                HapticManager.error()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                    changePinError = nil
                                    withAnimation {
                                        changePinStep = .newPin
                                    }
                                }
                            }
                        }
                    )
                }
            }
        }
    }

    // MARK: - Helpers

    private func themeLabel(_ mode: ThemeMode) -> String {
        switch mode {
        case .dark: return localizer.t.settingsThemeDark
        case .light: return localizer.t.settingsThemeLight
        case .system: return localizer.t.settingsThemeAuto
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        if let version, !version.isEmpty {
            return version
        }
        return "—"
    }

}

// MARK: - ChangePinStep

enum ChangePinStep {
    case currentPin, newPin, confirmNewPin
}



// MARK: - Subviews

private extension View {
    /// One choice of a small set of pictures: the chosen one is outlined in the accent.
    func selectionOutline(_ selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.smallRadius, style: .continuous)
        return background(selected ? AppTheme.accent.opacity(0.12) : Color.clear, in: shape).overlay {
            shape.strokeBorder(selected ? AppTheme.accent : AppTheme.border, lineWidth: 1)
        }
    }
}

struct ContactRow: View {
    let title: String
    let iconUrl: String
    let fallbackSystemName: String
    let url: String

    var body: some View {
        Button {
            if let url = URL(string: url) {
                HapticManager.light()
                UIApplication.shared.open(url)
            }
        } label: {
            PanelRow(title: title) {
                AsyncImage(url: URL(string: iconUrl)) { phase in
                    if let image = phase.image {
                        image.resizable().renderingMode(.original).scaledToFit()
                    } else {
                        Image(systemName: fallbackSystemName)
                            .font(.body)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .frame(width: 24, height: 24)
                .frame(width: 40, height: 40)
                .iconTileBackground()
                .accessibilityHidden(true)
            } trailing: {
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ToastView: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AppTheme.background)
            .padding(.horizontal, AppTheme.padding)
            .padding(.vertical, AppTheme.innerPadding)
            .background(AppTheme.text, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
            .padding(.horizontal, AppTheme.padding)
            .padding(.bottom, 24)
    }
}

// MARK: - Debug Log View

struct DebugLogsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Localizer.self) private var localizer
    @State private var logStore = LogStore.shared
    @State private var showCopiedBanner = false
    @State private var scrollProxy: ScrollViewProxy?

    // Filter state
    @State private var selectedLevels: Set<LogStore.LogLevel> = Set(LogStore.LogLevel.allCases)
    @State private var selectedSources: Set<String> = []
    @State private var searchText = ""
    @State private var showFilters = true

    // All unique sources currently in the log
    private var availableSources: [String] {
        Array(Set(logStore.entries.map { $0.source })).sorted()
    }

    private var filteredEntries: [LogStore.LogEntry] {
        let reversed = Array(logStore.entries.reversed())
        return reversed.filter { entry in
            // Level filter
            guard selectedLevels.contains(entry.level) else { return false }
            // Source filter (empty = show all)
            if !selectedSources.isEmpty && !selectedSources.contains(entry.source) {
                return false
            }
            // Text search
            if !searchText.isEmpty {
                let query = searchText.lowercased()
                return entry.message.lowercased().contains(query)
                    || entry.source.lowercased().contains(query)
                    || entry.level.rawValue.lowercased().contains(query)
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Filter section (animated)
                    if showFilters {
                        filterSection
                            .transition(.opacity)
                    }

                    // Count badge — always visible when there are logs
                    if !logStore.entries.isEmpty {
                        let filtered = filteredEntries
                        Text("\(filtered.count) / \(logStore.entries.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, AppTheme.padding)
                            .padding(.vertical, 4)
                    }

                    // Empty state — no logs at all
                    if logStore.entries.isEmpty {
                        Spacer()
                        StateMessage(icon: "doc.text", title: localizer.t.debugLogsEmpty)
                        Spacer()
                    }
                    // Empty state — filters too strict
                    else if filteredEntries.isEmpty {
                        Spacer()
                        StateMessage(icon: "line.3.horizontal.decrease.circle", title: localizer.t.debugLogsNoResults)
                        Spacer()
                    }
                    // Log list
                    else {
                        ScrollViewReader { proxy in
                            List {
                                ForEach(filteredEntries) { entry in
                                    logRow(entry).listRowBackground(Color.clear).listRowSeparatorTint(AppTheme.border).listRowInsets(EdgeInsets(top: 0, leading: AppTheme.padding, bottom: 0, trailing: AppTheme.padding)).id(entry.id)
                                }
                            }
                            .listStyle(.plain)
                            .scrollContentBackground(.hidden)
                            .onAppear { scrollProxy = proxy }
                        }
                    }
                }

                // Copied banner
                if showCopiedBanner {
                    VStack {
                        Spacer()
                        ToastView(message: localizer.t.debugLogsCopied).padding(.bottom, AppTheme.padding).transition(.opacity)
                    }
                    .ignoresSafeArea()
                    .zIndex(1)
                }
            }
            .navigationTitle(localizer.t.settingsDebugLogs)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(localizer.t.close) { dismiss() }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 4) {
                        // Scroll to newest
                        Button {
                            if let first = filteredEntries.first {
                                withAnimation(AppTheme.motion) {
                                    scrollProxy?.scrollTo(first.id, anchor: .top)
                                }
                            }
                            HapticManager.light()
                        } label: {
                            Image(systemName: "arrow.up.to.line")
                        }

                        // Toggle filters
                        Button {
                            withAnimation(AppTheme.motion) {
                                showFilters.toggle()
                            }
                            HapticManager.light()
                        } label: {
                            Image(systemName: showFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        }

                        // Copy logs
                        Button {
                            copyLogs()
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }

                        // Clear logs
                        Button {
                            logStore.clear()
                            HapticManager.light()
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(AppTheme.danger)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Filter Section

    private var filterSection: some View {
        VStack(spacing: AppTheme.tileSpacing) {
            SearchField(prompt: localizer.t.debugLogsSearchPlaceholder, text: $searchText).padding(.horizontal, AppTheme.padding)

            chipRow {
                ForEach(LogStore.LogLevel.allCases, id: \.rawValue) { level in
                    levelChip(level)
                }
            }

            if availableSources.count > 1 {
                chipRow {
                    ForEach(availableSources, id: \.self) { source in
                        sourceChip(source)
                    }
                }
            }
        }
        .padding(.vertical, AppTheme.tileSpacing)
    }

    private func chipRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing, content: content).padding(.horizontal, AppTheme.padding)
        }
    }

    // MARK: - Level chip

    private func levelChip(_ level: LogStore.LogLevel) -> some View {
        let isSelected = selectedLevels.contains(level)
        return FilterChip(title: level.rawValue, icon: level.icon, iconTint: colorForLevel(level), selected: isSelected) {
            withAnimation(AppTheme.motion) {
                if isSelected {
                    selectedLevels.remove(level)
                } else {
                    selectedLevels.insert(level)
                }
            }
            HapticManager.light()
        }
    }

    // MARK: - Source chip

    private func sourceChip(_ source: String) -> some View {
        let isSelected = selectedSources.contains(source)
        return FilterChip(title: source, selected: isSelected) {
            withAnimation(AppTheme.motion) {
                if isSelected {
                    selectedSources.remove(source)
                } else {
                    selectedSources.insert(source)
                }
            }
            HapticManager.light()
        }
    }

    // MARK: - Log Row

    private func logRow(_ entry: LogStore.LogEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: entry.level.icon)
                    .font(.caption)
                    .foregroundStyle(colorForLevel(entry.level))
                    .accessibilityHidden(true)
                Text(entry.level.rawValue)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                Text(entry.formattedTime)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
                Spacer(minLength: 0)
                Tag(entry.source)
            }
            Text(entry.message)
                .font(.caption.monospaced())
                .foregroundStyle(AppTheme.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
    }

    // MARK: - Helpers

    private func colorForLevel(_ level: LogStore.LogLevel) -> Color {
        switch level {
        case .debug: return AppTheme.textMuted
        case .info: return AppTheme.info
        case .warn: return AppTheme.warning
        case .error: return AppTheme.danger
        case .network: return AppTheme.violet
        }
    }

    private func copyLogs() {
        UIPasteboard.general.string = logStore.export()
        HapticManager.success()
        withAnimation {
            showCopiedBanner = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation {
                showCopiedBanner = false
            }
        }
    }
}
