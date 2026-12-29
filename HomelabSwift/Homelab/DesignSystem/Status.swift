import SwiftUI

/// The only meanings a status colour may carry. Always paired with a glyph or a label.
enum StatusTone: Sendable, CaseIterable {
    case ok, warning, error, info, unknown

    var color: Color {
        switch self {
        case .ok:      return AppTheme.running
        case .warning: return AppTheme.warning
        case .error:   return AppTheme.danger
        case .info:    return AppTheme.info
        case .unknown: return AppTheme.unknown
        }
    }

    /// Each tone has its own glyph: the meaning survives without colour vision.
    var symbol: String {
        switch self {
        case .ok:      return "checkmark"
        case .warning: return "exclamationmark"
        case .error:   return "xmark"
        case .info:    return "info"
        case .unknown: return "minus"
        }
    }

    /// Larger mark for messages and state screens.
    var filledSymbol: String {
        switch self {
        case .ok:      return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error:   return "xmark.octagon.fill"
        case .info:    return "info.circle.fill"
        case .unknown: return "minus.circle.fill"
        }
    }
}

// MARK: - Badges

/// Glyph and label on the tone's tint, for a state that is the subject of the panel.
struct ToneBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    let tone: StatusTone
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: tone.symbol)
                .font(.caption2.weight(.bold))
                .accessibilityHidden(true)
            Text(label)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
        }
        .foregroundStyle(tone.color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            tone.color.opacity(colorScheme == .dark ? 0.16 : 0.12),
            in: RoundedRectangle(cornerRadius: AppTheme.chipRadius, style: .continuous)
        )
    }
}

/// Compact mark for the expected state. `label` is read by VoiceOver.
struct StatusDot: View {
    let tone: StatusTone
    var label: String? = nil
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(tone.color)
            .frame(width: size, height: size)
            .accessibilityLabel(label ?? "")
            .accessibilityHidden(label == nil)
    }
}

/// End of a row: a dot for the expected state, glyph and words for anything else.
struct StatusMark: View {
    let tone: StatusTone
    let label: String

    var body: some View {
        if tone == .ok {
            StatusDot(tone: tone, label: label)
        } else {
            ToneBadge(tone: tone, label: label)
        }
    }
}

/// Neutral label for a property that is not a status: protocol, category, version.
struct Tag: View {
    let label: String
    var color: Color = AppTheme.textMuted

    init(_ label: String, color: Color = AppTheme.textMuted) {
        self.label = label
        self.color = color
    }

    var body: some View {
        Text(label)
            .font(.caption2.weight(.medium))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                color.opacity(0.12),
                in: RoundedRectangle(cornerRadius: AppTheme.chipRadius, style: .continuous)
            )
    }
}

/// Tag with a symbol, for options that are turned on: SSL, cache, protocol.
struct FeatureTag: View {
    let icon: String
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .accessibilityHidden(true)
            Text(label)
                .lineLimit(1)
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(AppTheme.textMuted)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            AppTheme.surfaceHigh,
            in: RoundedRectangle(cornerRadius: AppTheme.chipRadius, style: .continuous)
        )
    }
}

/// Message that concerns the whole screen: something failed, is partial or needs attention.
struct Notice<Action: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let tone: StatusTone
    let text: String
    @ViewBuilder let action: () -> Action

    init(tone: StatusTone, text: String, @ViewBuilder action: @escaping () -> Action) {
        self.tone = tone
        self.text = text
        self.action = action
    }

    var body: some View {
        HStack(spacing: AppTheme.innerPadding) {
            Image(systemName: tone.filledSymbol)
                .font(.body)
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(AppTheme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            action()
        }
        .padding(AppTheme.innerPadding)
        .background {
            RoundedRectangle(cornerRadius: AppTheme.smallRadius, style: .continuous)
                .fill(tone.color.opacity(colorScheme == .dark ? 0.16 : 0.12))
                // Opaque base: a notice can float over scrolling content.
                .background(
                    AppTheme.background,
                    in: RoundedRectangle(cornerRadius: AppTheme.smallRadius, style: .continuous)
                )
        }
    }
}

extension Notice where Action == EmptyView {
    init(tone: StatusTone, text: String) {
        self.init(tone: tone, text: text) { EmptyView() }
    }
}

// MARK: - States named by the servers

struct StatusBadge: View {
    let status: String
    var compact: Bool = false

    @Environment(Localizer.self) private var localizer

    private var localizedStatus: String {
        switch status.lowercased() {
        case "running": return localizer.t.portainerRunning
        case "exited", "stopped", "dead": return localizer.t.portainerStopped
        case "paused": return localizer.t.healthchecksPaused
        case "healthy": return localizer.t.portainerHealthy
        case "unhealthy": return localizer.t.portainerUnhealthy
        case "up": return localizer.t.beszelUp
        case "down": return localizer.t.beszelDown
        case "grace": return localizer.t.healthchecksGrace
        case "new": return localizer.t.healthchecksNew
        default: return status.capitalized
        }
    }

    var body: some View {
        let tone = AppTheme.statusTone(for: status)
        if compact {
            StatusMark(tone: tone, label: localizedStatus)
        } else {
            ToneBadge(tone: tone, label: localizedStatus)
        }
    }
}

struct SystemStatusBadge: View {
    let isOnline: Bool

    var body: some View {
        StatusBadge(status: isOnline ? "up" : "down")
    }
}
