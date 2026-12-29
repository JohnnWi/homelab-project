import SwiftUI

// MARK: - Flexible Pill Row

struct FlexiblePillRow: View {
    let items: [String]

    var body: some View {
        Text(items.joined(separator: " · "))
            .font(.caption.monospacedDigit())
            .foregroundStyle(AppTheme.textMuted)
            .lineSpacing(2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Placeholder Card

struct PlaceholderCard: View {
    let title: String

    var body: some View {
        PanelNote(title)
            .padding(AppTheme.padding)
            .panelSurface()
    }
}

// MARK: - Section Header

// MARK: - Info Pill

// MARK: - Hero Badge
