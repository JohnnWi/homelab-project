import SwiftUI

// MARK: - Loading

/// Placeholder that pulses between 100% and 55% opacity: the only looping animation of the app.
struct SkeletonLoader: View {
    var height: CGFloat = 80
    var cornerRadius: CGFloat = AppTheme.chipRadius
    @State private var isDimmed = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(AppTheme.surfaceHigh)
            .frame(height: height)
            .opacity(isDimmed ? 0.55 : 1)
            .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: isDimmed)
            .onAppear { isDimmed = true }
            .accessibilityHidden(true)
    }
}

struct SkeletonStatCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SkeletonLoader(height: 24)
                .frame(maxWidth: 88)
            SkeletonLoader(height: 12)
                .frame(maxWidth: 120)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.innerPadding)
        .panelSurface(cornerRadius: AppTheme.smallRadius)
    }
}

struct SkeletonRow: View {
    var body: some View {
        HStack(spacing: 12) {
            SkeletonLoader(height: 40, cornerRadius: AppTheme.smallRadius)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 8) {
                SkeletonLoader(height: 14)
                    .frame(maxWidth: 180)
                SkeletonLoader(height: 10)
                    .frame(maxWidth: 120)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: AppTheme.minTarget)
    }
}

/// First load of a screen: the outline of the summary, the metrics and a list.
struct LoadingScreen: View {
    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.gridSpacing) {
                SkeletonRow()
                    .padding(AppTheme.padding)
                    .panelSurface()
                LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                    ForEach(0..<4) { _ in SkeletonStatCard() }
                }
                VStack(spacing: AppTheme.innerPadding) {
                    ForEach(0..<3) { _ in SkeletonRow() }
                }
                .padding(AppTheme.padding)
                .panelSurface()
            }
            .padding(AppTheme.padding)
        }
        .scrollDisabled(true)
        .accessibilityHidden(true)
    }
}

/// First load of a screen that is only a list.
struct SkeletonList: View {
    var body: some View {
        VStack(spacing: AppTheme.innerPadding) {
            ForEach(0..<6) { _ in SkeletonRow() }
        }
        .padding(AppTheme.padding)
        .panelSurface()
        .padding(AppTheme.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.background)
        .accessibilityHidden(true)
    }
}

 /// Rows still loading inside a page or a sheet that already shows its header.
struct SkeletonPanel: View {
    var rows = 4

    var body: some View {
        VStack(spacing: AppTheme.innerPadding) {
            ForEach(0..<rows, id: \.self) { _ in SkeletonRow() }
        }
        .padding(AppTheme.padding)
        .panelSurface()
        .accessibilityHidden(true)
    }
}

// MARK: - Empty and error

/// Empty or failed screen: icon, title, one sentence and at most one action.
struct StateMessage<Action: View>: View {
    let icon: String
    let title: String
    let message: String?
    let tone: StatusTone?
    @ViewBuilder let action: () -> Action

    init(
        icon: String,
        title: String,
        message: String? = nil,
        tone: StatusTone? = nil,
        @ViewBuilder action: @escaping () -> Action
    ) {
        self.icon = icon
        self.title = title
        self.message = message
        self.tone = tone
        self.action = action
    }

    var body: some View {
        VStack(spacing: AppTheme.padding) {
            Image(systemName: icon)
                .font(.title2.weight(.medium))
                .foregroundStyle(tone?.color ?? AppTheme.textMuted)
                .frame(width: 60, height: 60)
                .background(
                    tone.map { $0.color.opacity(0.12) } ?? AppTheme.surfaceHigh,
                    in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                if let message {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)

            action()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 32)
    }
}

extension StateMessage where Action == EmptyView {
    init(icon: String, title: String, message: String? = nil, tone: StatusTone? = nil) {
        self.init(icon: icon, title: title, message: message, tone: tone) { EmptyView() }
    }
}
