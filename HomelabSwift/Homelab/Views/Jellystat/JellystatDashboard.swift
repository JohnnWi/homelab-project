import Charts
import SwiftUI

struct JellystatDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var selectedInstanceId: UUID
    @State private var selectedDays: Int = 30
    @State private var state: LoadableState<Void> = .idle
    @State private var summary: JellystatWatchSummary?

    private let jellyColor = ServiceType.jellystat.colors.primary
    private let smoothAnimation = AppTheme.motion

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .jellystat,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchDashboard(force: true) }
        ) {
            heroCard

            if let summary {
                overviewUnifiedCard(summary)
                mediaTypesCard(summary)
                trendCard(summary)
            } else {
                emptyState
            }
        }
        .animation(smoothAnimation, value: selectedDays)
        .animation(smoothAnimation, value: summary?.totalViews ?? 0)
        .sensoryFeedback(.selection, trigger: selectedDays)
        .sensoryFeedback(.success, trigger: summary?.totalViews ?? 0)
        .navigationTitle(localizer.t.serviceJellystat)
        .task(id: "\(selectedInstanceId.uuidString)-\(selectedDays)") {
            await fetchDashboard(force: true)
        }
    }

    private func selectInstance(_ id: UUID) {
        withAnimation(AppTheme.motion) {
            selectedInstanceId = id
            servicesStore.setPreferredInstance(id: id, for: .jellystat)
            summary = nil
            state = .idle
        }
    }

    @ViewBuilder
    private var heroCard: some View {
        HStack(spacing: AppTheme.innerPadding) {
            ServiceIconTile(type: .jellystat, size: 60)
            VStack(alignment: .leading, spacing: 4) {
                Text(localizer.t.serviceJellystat)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                Text(localizer.t.jellystatOverviewSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(AppTheme.padding)
        .panelSurface()
        rangeSelectorRow
    }

    private var rangeSelectorRow: some View {
        HStack(spacing: AppTheme.tileSpacing) {
            ForEach([7, 30, 90], id: \.self) { days in
                FilterChip(title: "\(days)d", selected: selectedDays == days, tint: jellyColor) {
                    guard selectedDays != days else { return }
                    HapticManager.light()
                    selectedDays = days
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func overviewUnifiedCard(_ summary: JellystatWatchSummary) -> some View {
        let averageHours = summary.days > 0 ? summary.totalHours / Double(summary.days) : 0
        return LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
            MetricTile(
                label: localizer.t.jellystatWatchTime,
                value: formatHours(summary.totalHours),
                icon: "clock",
                tint: jellyColor
            )
            MetricTile(
                label: localizer.t.jellystatViews,
                value: Formatters.formatNumber(summary.totalViews),
                icon: "play.circle",
                tint: jellyColor
            )
            MetricTile(
                label: localizer.t.jellystatAvgPerDay,
                value: formatHours(averageHours),
                icon: "clock.arrow.circlepath",
                tint: jellyColor
            )
            MetricTile(
                label: localizer.t.jellystatActiveDays,
                value: "\(summary.activeDays)",
                detail: String(format: localizer.t.jellystatWindowDaysFormat, summary.days),
                icon: "calendar",
                tint: jellyColor
            )
            MetricTile(
                label: localizer.t.jellystatTopLibrary,
                value: summary.topLibraryName ?? "—",
                detail: summary.topLibraryName == nil ? localizer.t.jellystatNoActivity : formatHours(summary.topLibraryHours),
                icon: "building.columns",
                tint: jellyColor
            )
        }
    }

    private func mediaTypesCard(_ summary: JellystatWatchSummary) -> some View {
        let items = [
            MediaTypeMetric(title: localizer.t.jellystatSongs, value: summary.viewsByType.audio, symbol: "music.note"),
            MediaTypeMetric(title: localizer.t.jellystatMovies, value: summary.viewsByType.movie, symbol: "film"),
            MediaTypeMetric(title: localizer.t.jellystatEpisodes, value: summary.viewsByType.series, symbol: "tv"),
            MediaTypeMetric(title: localizer.t.jellystatOther, value: summary.viewsByType.other, symbol: "square.stack")
        ]
        let total = max(summary.viewsByType.totalViews, 1)

        return HomelabPanel(title: localizer.t.jellystatMediaTypeBreakdown, icon: "square.grid.2x2", accent: jellyColor, spacing: AppTheme.innerPadding) {
            ForEach(items) { item in
                ShareRow(
                    label: item.title,
                    value: Formatters.formatNumber(item.value),
                    percent: Double(item.value) / Double(total) * 100,
                    icon: item.symbol,
                    tint: jellyColor
                )
            }
        }
    }

    private func trendCard(_ summary: JellystatWatchSummary) -> some View {
        let points = Array(summary.points.enumerated())
        return HomelabPanel(title: localizer.t.jellystatRecentTrend, icon: "chart.bar", accent: jellyColor, spacing: AppTheme.innerPadding) {
            if points.isEmpty {
                PanelNote(localizer.t.jellystatNoDataForPeriod)
            } else {
                Chart(points, id: \.offset) { index, point in
                    BarMark(
                        x: .value(localizer.t.jellystatRecentTrend, index),
                        y: .value(localizer.t.jellystatWatchTime, point.totalDurationSeconds / 3600)
                    ).foregroundStyle(jellyColor).cornerRadius(2)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { value in
                        AxisValueLabel {
                            if let index = value.as(Int.self), summary.points.indices.contains(index) {
                                Text(shortDate(summary.points[index].key)).font(.caption2)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { value in
                        AxisGridLine().foregroundStyle(AppTheme.border)
                        AxisValueLabel {
                            if let hours = value.as(Double.self) {
                                Text(formatHours(hours)).font(.caption2)
                            }
                        }
                    }
                }
                .frame(height: 160)
                if let last = summary.points.last {
                    KeyValueRow(
                        label: shortDate(last.key),
                        value: "\(formatHours(last.totalDurationSeconds / 3600)) · \(String(format: localizer.t.jellystatViewsSuffix, last.totalViews))"
                    )
                }
            }
        }
    }

    private var emptyState: some View {
        StateMessage(icon: "chart.bar.xaxis", title: localizer.t.jellystatNoData)
    }

    private func fetchDashboard(force: Bool) async {
        if state.isLoading { return }
        if case .loaded = state, !force { return }

        state = .loading
        do {
            guard let client = await servicesStore.jellystatClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }
            let loaded = try await client.getWatchSummary(days: selectedDays)
            withAnimation(smoothAnimation) {
                summary = loaded
            }
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(JellystatAPIClient.statsNotFound(apiError)
                ? .custom(localizer.t.jellystatV1Required) : apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }

    private func formatHours(_ value: Double) -> String {
        if value > 0, value < 1 {
            let minutes = Int((value * 60).rounded(.down))
            if minutes <= 0 {
                return "<1m"
            }
            return "\(minutes)m"
        }
        if value >= 100 {
            return String(format: "%.0fh", value)
        }
        return String(format: "%.1fh", value)
    }

    private func shortDate(_ key: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")

        let formats = ["MMM d, yyyy", "MMM dd, yyyy", "yyyy-MM-dd", "yyyy/MM/dd"]
        for format in formats {
            parser.dateFormat = format
            if let date = parser.date(from: key) {
                let output = DateFormatter()
                output.locale = .current
                output.setLocalizedDateFormatFromTemplate("MMM d")
                return output.string(from: date)
            }
        }
        return key
    }
}

private struct MediaTypeMetric: Identifiable {
    let title: String
    let value: Int
    let symbol: String

    var id: String { title }
}
