import SwiftUI

// MARK: - Meters

/// Horizontal gauge from zero to full. The figure is always written next to it by the caller.
struct Meter: View {
    /// 0–100. Anything outside is clamped, a non-finite value draws an empty track.
    let percent: Double
    let fill: Color
    var height: CGFloat = 6

    private var fraction: CGFloat {
        percent.isFinite ? CGFloat(min(max(percent / 100, 0), 1)) : 0
    }

    var body: some View {
        Capsule()
            .fill(AppTheme.track)
            .frame(height: height)
            .overlay {
                GeometryReader { geometry in
                    if fraction > 0 {
                        Capsule()
                            .fill(fill)
                            .frame(width: max(geometry.size.width * fraction, height))
                            .animation(AppTheme.chartMotion, value: fraction)
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

/// Label, optional detail and percentage above a thin meter. Colour appears past a threshold.
struct MeterRow: View {
    let label: String
    let percent: Double
    var icon: String? = nil
    var detail: String? = nil
    var accent: Color = AppTheme.accent
    /// Storage thresholds (85/95) instead of the ones for CPU and memory (70/90).
    var capacity = false

    private func color(_ normal: Color) -> Color {
        capacity ? AppTheme.capacityColor(percent, normal: normal) : AppTheme.loadColor(percent, normal: normal)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: AppTheme.tileSpacing) {
                if let icon {
                    Image(systemName: icon)
                        .font(.caption)
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let detail {
                    Text(detail)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
                Text(Formatters.formatPercent(percent))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(color(AppTheme.text))
            }
            Meter(percent: percent, fill: color(accent))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Used of total with the percentage, and the meter below.
struct CapacityFigures: View {
    let used: String
    let total: String
    let percent: Double?
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.innerPadding) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(used)
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.text)
                Text("/ \(total)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
                Spacer(minLength: AppTheme.tileSpacing)
                if let percent {
                    Text(Formatters.formatPercent(percent))
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(AppTheme.capacityColor(percent, normal: AppTheme.text))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            if let percent {
                Meter(percent: percent, fill: AppTheme.capacityColor(percent, normal: accent), height: 8)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One mark per instance, in list order: a problem has a position, not only a count.
/// Marks that are not healthy are taller, so they stand out without colour.
struct StatusRail: View {
    let tones: [StatusTone]
    let description: String
    var height: CGFloat = 20

    var body: some View {
        HStack(alignment: .bottom, spacing: tones.count > 24 ? 2 : 4) {
            ForEach(tones.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: AppTheme.markRadius, style: .continuous)
                    .fill(tones[index].color)
                    .frame(height: tones[index] == .ok ? height * 0.6 : height)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: height, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
    }
}

/// Part of a whole or of the largest item: name and figure above a thin meter.
struct ShareRow: View {
    let label: String
    let value: String
    let percent: Double
    var icon: String? = nil
    var detail: String? = nil
    var tint: Color = AppTheme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: AppTheme.tileSpacing) {
                if let icon {
                    Image(systemName: icon)
                        .font(.subheadline)
                        .foregroundStyle(tint)
                        .frame(width: 20)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: AppTheme.tileSpacing)
                if let detail {
                    Text(detail)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
                Text(value)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            Meter(percent: percent, fill: tint, height: 4)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// Healthy out of total for a set of systems, with a mark per system and a badge per problem.
struct InstancesSummary: View {
    let label: String
    let tones: [StatusTone]
    let okLabel: String
    var problems: [(tone: StatusTone, label: String)] = []

    var body: some View {
        let healthy = tones.filter { $0 == .ok }.count
        HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(healthy, format: .number)
                    .font(.title.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.text)
                    .contentTransition(.numericText())
                Text("/ \(tones.count)")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(1)
                    .padding(.leading, 4)
            }
            if !tones.isEmpty {
                StatusRail(tones: tones, description: "\(healthy) \(okLabel)")
            }
            if !problems.isEmpty {
                HStack(spacing: AppTheme.tileSpacing) {
                    ForEach(problems, id: \.label) { ToneBadge(tone: $0.tone, label: $0.label) }
                }
            }
        }
    }
}

// MARK: - Charts

/// Names of the series under a chart: a line sample and the name in the text colour.
struct ChartLegend: View {
    let items: [(label: String, color: Color)]

    var body: some View {
        HStack(spacing: AppTheme.padding) {
            ForEach(items, id: \.label) { item in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(item.color)
                        .frame(width: 12, height: 3)
                    Text(item.label)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension Color {
    /// Fill under a line: the series colour fading out, never stronger than 18%.
    var chartFill: LinearGradient {
        LinearGradient(colors: [opacity(0.18), opacity(0)], startPoint: .top, endPoint: .bottom)
    }
}
