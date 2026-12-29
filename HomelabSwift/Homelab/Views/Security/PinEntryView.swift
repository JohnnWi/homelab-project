import SwiftUI
import LocalAuthentication

struct PinEntryView: View {
    @Environment(Localizer.self) private var localizer

    @Binding var pin: String
    let title: String
    let subtitle: String
    var errorMessage: String? = nil
    var onComplete: ((String) -> Void)?
    var showBiometric: Bool = false
    var onBiometricTap: (() -> Void)? = nil
    var lockoutSeconds: Int = 0

    private let pinLength = 6
    private let buttonSize: CGFloat = 72


    private var isLockedOut: Bool { lockoutSeconds > 0 }

    private var lockoutMessage: String {
        String(format: localizer.t.securityLockoutMessage, lockoutSeconds)
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 40)

            // Header
            VStack(spacing: 12) {
                IconTile(icon: "lock", size: 56)
                Text(title)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            // PIN dots
            HStack(spacing: 14) {
                ForEach(0..<pinLength, id: \.self) { index in
                    Circle()
                        .fill(index < pin.count ? AppTheme.accent : Color.clear)
                        .overlay {
                        Circle()
                            .strokeBorder(index < pin.count ? AppTheme.accent : AppTheme.outline, lineWidth: 1.5)
                    }
                    .frame(width: 14, height: 14)
                    .animation(AppTheme.motion, value: pin.count)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue("\(pin.count) / \(pinLength)")
            .padding(.vertical, 4)
            .modifier(ShakeModifier(shaking: errorMessage != nil))

            // Error message / Lockout timer
            if isLockedOut {
                HStack(spacing: 6) {
                    Image(systemName: "lock.slash")
                        .font(.subheadline)
                        .accessibilityHidden(true)
                    Text(lockoutMessage).font(.subheadline.weight(.medium).monospacedDigit())
                }
                .foregroundStyle(AppTheme.danger)
                .transition(.opacity)
            } else if let error = errorMessage {
                Text(error).font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.danger)
                    .transition(.opacity)
            }

            Spacer(minLength: 16)

            // Number pad
            VStack(spacing: 16) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 24) {
                        ForEach(1...3, id: \.self) { col in
                            let number = row * 3 + col
                            numberButton(String(number))
                        }
                    }
                }

                // Last row: biometric, 0, delete
                HStack(spacing: 24) {
                    if showBiometric {
                        Button {
                            onBiometricTap?()
                        } label: {
                            let context = LAContext()
                            let icon = context.biometryType == .faceID ? "faceid" : "touchid"
                            keypadKey(Image(systemName: icon), filled: false)
                        }
                        .buttonStyle(.plain)
                        .disabled(isLockedOut)
                        .accessibilityLabel(LAContext().biometryType == .faceID ? localizer.t.securityFaceId : localizer.t.securityTouchId)
                    } else {
                        Color.clear
                            .frame(width: buttonSize, height: buttonSize)
                    }

                    numberButton("0")

                    Button {
                        if !pin.isEmpty {
                            pin.removeLast()
                        }
                        HapticManager.light()
                    } label: {
                        keypadKey(Image(systemName: "delete.left"), filled: false)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLockedOut)
                    .accessibilityLabel(localizer.t.delete)
                }
            }
            .padding(.bottom, 16)
        }
    }

    private func numberButton(_ digit: String) -> some View {
        Button {
            guard !isLockedOut, pin.count < pinLength else { return }
            pin.append(digit)
            HapticManager.light()
            if pin.count == pinLength {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    onComplete?(pin)
                }
            }
        } label: {
            keypadKey(Text(digit).font(.title.monospacedDigit()), filled: true)
        }
        .buttonStyle(.plain)
        .disabled(isLockedOut)
    }

    private func keypadKey(_ label: some View, filled: Bool) -> some View {
        label.font(.title2).foregroundStyle(AppTheme.text).frame(width: buttonSize, height: buttonSize).background(filled ? AppTheme.surfaceHigh : Color.clear, in: Circle()).contentShape(Circle()).opacity(isLockedOut ? 0.4 : 1)
    }
}

struct ShakeModifier: ViewModifier {
    var shaking: Bool
    @State private var shakeOffset: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(x: shakeOffset)
            .onChange(of: shaking) { _, newValue in
                if newValue {
                    withAnimation(AppTheme.motion.repeatCount(3, autoreverses: true)) {
                        shakeOffset = 8
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
                        withAnimation(AppTheme.motion) {
                            shakeOffset = 0
                        }
                    }
                }
            }
    }
}
