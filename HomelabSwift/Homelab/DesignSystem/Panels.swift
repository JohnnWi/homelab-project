import SwiftUI

// MARK: - Surfaces
// One surface language: flat panels separated by a hairline. A surface placed inside another
// one becomes a tile by itself, so there is never a panel in a panel.

private struct SurfaceDepthKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {
    var surfaceDepth: Int {
        get { self[SurfaceDepthKey.self] }
        set { self[SurfaceDepthKey.self] = newValue }
    }
}

struct PanelSurface: ViewModifier {
    @Environment(\.surfaceDepth) private var depth

    /// `nil` follows the nesting: panel on the page, tile inside a panel.
    let cornerRadius: CGFloat?
    /// Replaces the hairline: selection or a status that concerns the whole panel.
    let highlight: Color?

    func body(content: Content) -> some View {
        let nested = depth > 0
        let radius = min(cornerRadius ?? .infinity, nested ? AppTheme.smallRadius : AppTheme.cardRadius)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        content
            .environment(\.surfaceDepth, depth + 1)
            .background(nested ? AppTheme.surfaceRaised : AppTheme.surface, in: shape)
            .overlay {
                shape.strokeBorder(highlight ?? AppTheme.border, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
    }
}

extension View {
    /// Flat panel with a hairline, without padding. Inside another panel it becomes a tile.
    func panelSurface(cornerRadius: CGFloat? = nil, highlight: Color? = nil) -> some View {
        modifier(PanelSurface(cornerRadius: cornerRadius, highlight: highlight))
    }

    /// Title of a group of panels or rows.
    func sectionLabel() -> some View {
        self
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppTheme.textMuted)
            .accessibilityAddTraits(.isHeader)
    }

    /// Colour of the page in forms and lists that keep the system layout.
    func pageBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
    }

    /// Page of a service: a short wash of its accent under the navigation bar.
    func servicePageBackground(_ accent: Color) -> some View {
        background {
            ServicePageBackground(accent: accent)
        }
    }
}

struct ServicePageBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    let accent: Color

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: accent.opacity(colorScheme == .dark ? 0.08 : 0.05), location: 0),
                .init(color: accent.opacity(0), location: 0.35)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .background(AppTheme.background)
        .ignoresSafeArea()
    }
}

// MARK: - Panel

/// The main container of a screen: optional header (icon, title, trailing item), then content.
struct HomelabPanel<Trailing: View, Content: View>: View {
    var title: String?
    var icon: String?
    var accent: Color
    var spacing: CGFloat
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    init(
        title: String? = nil,
        icon: String? = nil,
        accent: Color = AppTheme.accent,
        spacing: CGFloat = AppTheme.tileSpacing,
        @ViewBuilder trailing: @escaping () -> Trailing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.accent = accent
        self.spacing = spacing
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.innerPadding) {
            if let title {
                HStack(spacing: AppTheme.tileSpacing) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.body)
                            .foregroundStyle(accent)
                            .frame(minWidth: 20)
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: AppTheme.tileSpacing)
                    trailing()
                }
            }
            VStack(alignment: .leading, spacing: spacing, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }
}

extension HomelabPanel where Trailing == EmptyView {
    init(
        title: String? = nil,
        icon: String? = nil,
        accent: Color = AppTheme.accent,
        spacing: CGFloat = AppTheme.tileSpacing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(title: title, icon: icon, accent: accent, spacing: spacing, trailing: { EmptyView() }, content: content)
    }
}

/// Count at the end of a panel or section header.
struct HeaderCount: View {
    let value: Int

    var body: some View {
        Text(value, format: .number)
            .font(.subheadline.weight(.medium).monospacedDigit())
            .foregroundStyle(AppTheme.textMuted)
    }
}

// MARK: - Figures

/// One figure: the value leads in the text colour, the label explains it, colour stays on the icon.
struct MetricTile: View {
    let label: String
    let value: String
    var detail: String? = nil
    var icon: String? = nil
    var tint: Color = AppTheme.accent
    /// A tile that filters the list below it.
    var selected: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.body)
                    .foregroundStyle(tint)
                    .frame(height: 20)
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
            }
            Text(value)
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(2)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(AppTheme.innerPadding)
        .panelSurface(cornerRadius: AppTheme.smallRadius, highlight: selected ? AppTheme.accent : nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Rows

/// Label on the left, value on the right. The value wraps instead of being cut.
struct KeyValueRow: View {
    let label: String
    let value: String
    var monospaced = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.padding) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textMuted)
            Text(value)
                .font(monospaced ? .footnote.monospaced() : .subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(AppTheme.text)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// List row: leading mark, title and detail, trailing value or badge.
struct PanelRow<Leading: View, Trailing: View>: View {
    let title: String
    let detail: String?
    let detailLines: Int
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    init(
        title: String,
        detail: String? = nil,
        detailLines: Int = 2,
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.detail = detail
        self.detailLines = detailLines
        self.leading = leading
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: AppTheme.innerPadding) {
            leading()
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(detailLines)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .frame(minHeight: AppTheme.minTarget)
        .padding(.vertical, 4)
    }
}

extension PanelRow where Leading == EmptyView {
    init(title: String, detail: String? = nil, detailLines: Int = 2, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.init(title: title, detail: detail, detailLines: detailLines, leading: { EmptyView() }, trailing: trailing)
    }
}

extension PanelRow where Leading == EmptyView, Trailing == EmptyView {
    init(title: String, detail: String? = nil, detailLines: Int = 2) {
        self.init(title: title, detail: detail, detailLines: detailLines, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

/// Rows of a panel separated by hairlines.
struct PanelRows<Item, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.row = row
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                if index > 0 { Hairline() }
                row(items[index])
            }
        }
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(AppTheme.border)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// Secondary line inside a panel: nothing to show, no permission, a section that failed.
struct PanelNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(AppTheme.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Icons

/// Icon on a neutral tile, at the start of a row or a card: the colour stays on the symbol.
struct IconTile: View {
    let icon: String
    var tint: Color = AppTheme.accent
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: icon)
            .font(size >= 40 ? .body.weight(.medium) : .subheadline.weight(.medium))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .iconTileBackground()
            .accessibilityHidden(true)
    }
}

extension View {
    func iconTileBackground() -> some View {
        background(
            AppTheme.surfaceHigh,
            in: RoundedRectangle(cornerRadius: AppTheme.smallRadius, style: .continuous)
        )
    }
}

/// Service logo on a tile in its brand colour: 40 in lists, 60 in a header, 80 in the connection form.
struct ServiceIconTile: View {
    let type: ServiceType
    var size: CGFloat = 40

    var body: some View {
        ServiceIconView(type: type, size: size * 0.62)
            .frame(width: size, height: size)
            .background(
                type.colors.bg,
                in: RoundedRectangle(
                    cornerRadius: size >= 60 ? AppTheme.fieldRadius : AppTheme.smallRadius,
                    style: .continuous
                )
            )
            .accessibilityHidden(true)
    }
}

// MARK: - Buttons

/// The main action of a screen: filled, one per screen.
struct FilledButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var tint: Color = AppTheme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? AppTheme.onAccent : AppTheme.textMuted)
            .tint(isEnabled ? AppTheme.onAccent : AppTheme.textMuted)
            .frame(minHeight: AppTheme.minTarget)
            .padding(.horizontal, AppTheme.padding)
            .background(
                isEnabled ? tint : AppTheme.surfaceHighest,
                in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
    }
}

/// Commands such as start, stop and restart: neutral surface, the colour stays on the symbol.
struct TileButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var minHeight: CGFloat = AppTheme.minTarget

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .panelSurface(cornerRadius: AppTheme.smallRadius)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.5)
    }
}

extension ButtonStyle where Self == FilledButtonStyle {
    static var filled: FilledButtonStyle { FilledButtonStyle() }
    static func filled(_ tint: Color) -> FilledButtonStyle { FilledButtonStyle(tint: tint) }
}

extension ButtonStyle where Self == TileButtonStyle {
    static var tile: TileButtonStyle { TileButtonStyle() }
}

/// One command of a group: icon over a short label.
struct ActionTile: View {
    let icon: String
    let label: String
    var tint: Color = AppTheme.accent
    var isLoading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .frame(height: 20)
                } else {
                    Image(systemName: icon)
                        .font(.body.weight(.medium))
                        .foregroundStyle(tint)
                        .frame(height: 20)
                }
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, AppTheme.tileSpacing)
            .padding(.vertical, AppTheme.innerPadding)
        }
        .buttonStyle(TileButtonStyle(minHeight: 64))
        .disabled(isLoading)
    }
}

/// Choice in a horizontal row of filters. The selected one has a filled tint and a border.
struct FilterChip: View {
    let title: String
    var icon: String? = nil
    var iconTint: Color? = nil
    var count: Int? = nil
    let selected: Bool
    var tint: Color = AppTheme.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.caption)
                        .foregroundStyle(iconTint ?? (selected ? tint : AppTheme.textMuted))
                }
                Text(title)
                    .lineLimit(1)
                if let count {
                    Text(count, format: .number)
                        .foregroundStyle(AppTheme.textMuted)
                        .monospacedDigit()
                }
            }
            .chipLabel(selected: selected, tint: tint)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension View {
    /// Look of a filter chip, for labels built by the caller.
    func chipLabel(selected: Bool, tint: Color = AppTheme.accent) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.chipRadius, style: .continuous)
        return self
            .font(.subheadline.weight(.medium))
            .foregroundStyle(selected ? tint : AppTheme.text)
            .padding(.horizontal, AppTheme.innerPadding)
            .frame(minHeight: 36)
            .background(selected ? tint.opacity(0.12) : AppTheme.surface, in: shape)
            .overlay { shape.strokeBorder(selected ? tint : AppTheme.border, lineWidth: 1) }
            // The drawn chip is 36 pt tall, the target 44.
            .padding(.vertical, 4)
            .contentShape(Rectangle())
    }
}

// MARK: - Text

/// Logs, configuration files, command output: monospaced and selectable.
struct CodeBlock: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption.monospaced())
            .foregroundStyle(AppTheme.text)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppTheme.innerPadding)
            .panelSurface(cornerRadius: AppTheme.smallRadius)
    }
}

// MARK: - Forms

/// Grouped form on the page and panel colours of the app.
struct HomelabForm<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        Form {
            Group(content: content)
                .listRowBackground(AppTheme.surface)
        }
        .pageBackground()
    }
}

/// Text field outside a form: outlined, radius `field`.
extension View {
    func fieldSurface(isFocused: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous)
        return self
            .padding(.horizontal, AppTheme.padding)
            .frame(minHeight: 50)
            .background(AppTheme.surface, in: shape)
            .overlay {
                shape.strokeBorder(isFocused ? AppTheme.accent : AppTheme.outline, lineWidth: isFocused ? 2 : 1)
                    .allowsHitTesting(false)
            }
    }
}
