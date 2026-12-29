import SwiftUI

// MARK: - Design tokens
// Values are documented in docs/design-system.md and shared with Android:
// change them there and on both platforms together. Colours live in Assets.xcassets/Theme
// with a light and a dark variant, so they follow the theme chosen in the app.

enum AppTheme {
    // MARK: Brand

    static let accent = Color("AccentColor")
    static var primary: Color { accent }
    /// Text and symbols on a filled button. Dark in dark mode, where accents are light.
    static let onAccent = Color("ThemeOnAccent")

    // MARK: Status — always paired with a glyph or a label

    static let running = Color("StatusOk")
    static let warning = Color("StatusWarning")
    static let danger = Color("StatusError")
    static let info = Color("StatusInfo")
    /// Stopped on purpose, not reported, being checked.
    static let unknown = Color("StatusUnknown")
    static var paused: Color { info }
    static var created: Color { info }

    /// Categories only (a data series, a resource type): it carries no status meaning.
    static let violet = Color("ThemeViolet")

    // MARK: Surfaces

    static let background = Color("ThemeBackground")
    static let surface = Color("ThemePanel")
    /// Tiles and rows inside a panel.
    static let surfaceRaised = Color("ThemePanelRaised")
    /// Neutral icon tiles and placeholders.
    static let surfaceHigh = Color("ThemeSurfaceHigh")
    /// Neutral badges.
    static let surfaceHighest = Color("ThemeSurfaceHighest")
    /// The empty part of a meter.
    static let track = Color("ThemeTrack")
    static let border = Color("ThemeBorder")
    static let outline = Color("ThemeOutline")

    // MARK: Text

    static let text = Color("ThemeText")
    static let textMuted = Color("ThemeTextMuted")
    static var textSecondary: Color { textMuted }

    // MARK: Shape

    static let markRadius: CGFloat = 4
    static let chipRadius: CGFloat = 8
    static let smallRadius: CGFloat = 12
    static let fieldRadius: CGFloat = 16
    static let cardRadius: CGFloat = 20
    static let sheetRadius: CGFloat = 28

    // MARK: Spacing

    static let padding: CGFloat = 16
    static let innerPadding: CGFloat = 12
    static let gridSpacing: CGFloat = 12
    static let tileSpacing: CGFloat = 8
    /// Smallest touch target.
    static let minTarget: CGFloat = 44

    // MARK: Motion

    /// Selection, expansion and content changes.
    static let motion: Animation = .easeOut(duration: 0.2)
    /// A chart or a meter that reaches a new value.
    static let chartMotion: Animation = .easeOut(duration: 0.4)

    // MARK: State names sent by the servers

    static func statusTone(for state: String) -> StatusTone {
        switch state.lowercased() {
        case "up", "running", "healthy":       return .ok
        case "down", "dead", "unhealthy":      return .error
        case "grace":                          return .warning
        case "restarting":                     return .warning
        case "paused", "created", "new":       return .info
        // "exited" and "stopped" included: someone may have stopped it on purpose.
        default:                               return .unknown
        }
    }

    static func statusColor(for state: String) -> Color {
        statusTone(for: state).color
    }

    static func systemStatusColor(online: Bool) -> Color {
        online ? running : danger
    }

    // MARK: Thresholds

    /// Something that fills up (storage, quota): colour appears when it is worth a look.
    static func capacityColor(_ percent: Double, normal: Color) -> Color {
        if percent >= 95 { return danger }
        if percent >= 85 { return warning }
        return normal
    }

    /// CPU and memory run hot earlier than a disk fills up.
    static func loadColor(_ percent: Double, normal: Color) -> Color {
        if percent >= 90 { return danger }
        if percent >= 70 { return warning }
        return normal
    }
}

// MARK: - Service accents

extension Color {
    /// Accent for text, icons and meters: the brand colour, moved towards black (light) or
    /// white (dark) only as far as it takes to reach 4.5:1 on a panel.
    static func serviceAccent(light: UInt32, dark: UInt32) -> Color {
        let lightColor = SRGB(light).readable(on: SRGB(0xFFFFFF), towards: 0)
        let darkColor = SRGB(dark).readable(on: SRGB(0x131C20), towards: 1)
        return adaptive(light: lightColor.uiColor(), dark: darkColor.uiColor())
    }

    /// Tile behind a service logo.
    static func serviceTile(light: UInt32, dark: UInt32) -> Color {
        adaptive(light: SRGB(light).uiColor(alpha: 0.10), dark: SRGB(dark).uiColor(alpha: 0.16))
    }

    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    static func adaptiveStatusColor(for state: String) -> Color {
        AppTheme.statusColor(for: state)
    }
}

private struct SRGB {
    let red: Double
    let green: Double
    let blue: Double

    init(_ hex: UInt32) {
        red = Double(hex >> 16 & 0xFF) / 255
        green = Double(hex >> 8 & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    private init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    private var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func readable(on panel: SRGB, towards target: Double) -> SRGB {
        let panelLuminance = panel.luminance
        for step in 0...20 {
            let amount = Double(step) * 0.04
            let candidate = SRGB(
                red: red + (target - red) * amount,
                green: green + (target - green) * amount,
                blue: blue + (target - blue) * amount
            )
            let luminance = candidate.luminance
            let contrast = (max(luminance, panelLuminance) + 0.05) / (min(luminance, panelLuminance) + 0.05)
            if contrast >= 4.5 { return candidate }
        }
        return SRGB(red: target, green: target, blue: target)
    }

    func uiColor(alpha: Double = 1) -> UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}
