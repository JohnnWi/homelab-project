import SwiftUI

// MARK: - Dockhand Mini Pill

struct DockhandMiniPill: View {
    let text: String
    let tint: Color

    var body: some View {
        Tag(text, color: tint)
    }
}

// MARK: - Dockhand Section Title

struct DockhandSectionTitle: View {
    let title: String
    let trailing: String?

    var body: some View {
        HStack {
            Text(title).sectionLabel()
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
    }
}

// MARK: - Dockhand Placeholder

struct DockhandPlaceholder: View {
    let text: String

    var body: some View {
        PanelNote(text)
            .padding(AppTheme.padding)
            .panelSurface()
    }
}

// MARK: - Dockhand Resource Chip

// MARK: - Dockhand Resource Stat Card

struct DockhandResourceStatCard: View {
    let title: String
    let value: Int

    var body: some View {
        MetricTile(label: title, value: "\(value)")
    }
}

// MARK: - Dockhand Container Card

struct DockhandContainerCard: View {
    let container: DockhandContainerInfo
    let action: () -> Void

    private var tone: StatusTone {
        container.isIssue ? .error : AppTheme.statusTone(for: container.state)
    }

    var body: some View {
        let health = (container.health ?? "").lowercased()

        Button(action: action) {
            PanelRow(title: container.name, detail: [container.image, container.portsSummary].filter { !$0.isEmpty && $0 != "-" }.joined(separator: "\n")) {
                IconTile(icon: "shippingbox", tint: tone == .ok ? ServiceType.dockhand.colors.primary : tone.color)
            } trailing: {
                VStack(alignment: .trailing, spacing: 4) {
                    StatusMark(tone: tone, label: container.state.capitalized)
                    if health.contains("unhealthy") || health.contains("fail") {
                        ToneBadge(tone: .error, label: health.capitalized)
                    } else if health.contains("starting") {
                        ToneBadge(tone: .warning, label: health.capitalized)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, AppTheme.padding)
            .padding(.vertical, AppTheme.tileSpacing)
            .panelSurface(highlight: container.isIssue ? AppTheme.danger.opacity(0.45) : nil)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Dockhand Stack Card

struct DockhandStackCard: View {
    let stack: DockhandStackInfo
    let action: () -> Void

    var body: some View {
        let status = stack.status.lowercased()
        let running = status.contains("running") || status.contains("up")

        Button(action: action) {
            PanelRow(title: stack.name, detail: (stack.source?.isEmpty == false ? stack.source : stack.status) ?? stack.status) {
                IconTile(icon: "square.3.layers.3d", tint: running ? ServiceType.dockhand.colors.primary : AppTheme.unknown)
            } trailing: {
                StatusMark(tone: running ? .ok : .unknown, label: stack.status.capitalized)
                Text(stack.services, format: .number)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.text)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, AppTheme.padding)
            .padding(.vertical, AppTheme.tileSpacing)
            .panelSurface()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Dockhand Detail Row

struct DockhandDetailRow: View {
    let label: String
    let value: String

    var body: some View {
        KeyValueRow(label: label, value: value)
            .textSelection(.enabled)
    }
}

// MARK: - Dockhand Detail Action Button

struct DockhandDetailActionButton: View {
    let title: String
    let icon: String
    let tint: Color
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        ActionTile(icon: icon, label: title, tint: enabled ? tint : AppTheme.textMuted, action: action)
            .disabled(!enabled)
    }
}

// MARK: - Dockhand Stack Action Button
