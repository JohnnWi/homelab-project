import SwiftUI
import LocalAuthentication

// MARK: - PIN Setup (shown on first launch)

struct PinSetupView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(Localizer.self) private var localizer


    var onComplete: () -> Void

    @State private var step: SetupStep = .welcome
    @State private var firstPin = ""
    @State private var confirmPin = ""
    @State private var errorMessage: String? = nil

    private enum SetupStep {
        case welcome, ask, create, confirm
    }



    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 40)

                Group {
                    switch step {
                    case .welcome:
                        welcomeView
                            .transition(.opacity)

                    case .ask:
                        askView
                            .transition(.opacity)

                    case .create:
                        PinEntryView(
                            pin: $firstPin,
                            title: localizer.t.securitySetupPin,
                            subtitle: localizer.t.securitySetupPinDesc,
                            errorMessage: nil,
                            onComplete: { _ in
                                withAnimation {
                                    step = .confirm
                                }
                            }
                        )
                        .transition(.opacity)

                    case .confirm:
                        PinEntryView(
                            pin: $confirmPin,
                            title: localizer.t.securityConfirmPin,
                            subtitle: localizer.t.securityConfirmPinDesc,
                            errorMessage: errorMessage,
                            onComplete: { pin in
                                if pin == firstPin {
                                    do {
                                        try settingsStore.savePin(pin)
                                    } catch {
                                        errorMessage = error.localizedDescription
                                        return
                                    }
                                    HapticManager.success()
                                    checkAndEnableBiometric()
                                } else {
                                    errorMessage = localizer.t.securityPinMismatch
                                    HapticManager.error()
                                    confirmPin = ""
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                        errorMessage = nil
                                    }
                                }
                            }
                        )
                        .transition(.opacity)
                    }
                }

                Spacer()
            }
            .animation(AppTheme.motion, value: step)
        }
    }

    // MARK: - Views

    private var welcomeView: some View {
        VStack(spacing: 32) {
            Spacer(minLength: 20)
            if let icon = UIImage(named: "AppIconImage") {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 120, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.sheetRadius, style: .continuous))
                    .accessibilityHidden(true)
            } else {
                onboardingIcon("house")
            }
            introText(title: localizer.t.onboardingWelcome, message: localizer.t.onboardingWelcomeDesc)
            Spacer()
            Button {
                HapticManager.light()
                withAnimation(AppTheme.motion) {
                    step = .ask
                }
            } label: {
                Text(localizer.t.onboardingWelcomeButton).frame(maxWidth: .infinity)
            }
            .buttonStyle(.filled)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 32)
        .frame(maxWidth: 480)
    }

    private func onboardingIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 44, weight: .medium))
            .foregroundStyle(AppTheme.accent)
            .frame(width: 96, height: 96)
            .background(AppTheme.surfaceHigh, in: RoundedRectangle(cornerRadius: AppTheme.sheetRadius, style: .continuous))
            .accessibilityHidden(true)
    }

    private func introText(title: String, message: String) -> some View {
        VStack(spacing: AppTheme.innerPadding) {
            Text(title)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(AppTheme.text)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body)
                .foregroundStyle(AppTheme.textMuted)
        }
        .multilineTextAlignment(.center)
    }

    private var askView: some View {
        VStack(spacing: 32) {
            Spacer(minLength: 20)
            onboardingIcon("lock.shield")
            introText(title: localizer.t.securityTitle, message: localizer.t.onboardingAskPin)
            Spacer()
            VStack(spacing: AppTheme.tileSpacing) {
                Button {
                    HapticManager.light()
                    withAnimation(AppTheme.motion) {
                        step = .create
                    }
                } label: {
                    Text(localizer.t.onboardingAskPinYes).frame(maxWidth: .infinity)
                }
                .buttonStyle(.filled)

                Button {
                    HapticManager.light()
                    completeSetup()
                } label: {
                    Text(localizer.t.onboardingAskPinNo)
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppTheme.accent)
                        .frame(maxWidth: .infinity, minHeight: AppTheme.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 32)
        .frame(maxWidth: 480)
    }

    // MARK: - Helpers

    private func checkAndEnableBiometric() {
        let context = LAContext()
        var error: NSError?

        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            let reason = localizer.t.securityBiometricReason
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, authenticationError in
                DispatchQueue.main.async {
                    if success {
                        settingsStore.biometricEnabled = true
                    } else {
                        settingsStore.biometricEnabled = false
                    }
                    completeSetup()
                }
            }
        } else {
            completeSetup()
        }
    }

    private func completeSetup() {
        settingsStore.hasCompletedOnboarding = true
        onComplete()
    }
}
