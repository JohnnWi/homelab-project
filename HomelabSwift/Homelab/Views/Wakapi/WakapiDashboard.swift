import SwiftUI
import Charts

/// One hue, from no activity to the busiest day.
private let wakapiHeatmapColors: [Color] = {
    let accent = ServiceType.wakapi.colors.primary
    return [AppTheme.surfaceHighest, accent.opacity(0.3), accent.opacity(0.5), accent.opacity(0.75), accent]
}()

private struct WakapiActivityPoint: Identifiable {
    let date: Date
    let totalSeconds: Double

    var id: TimeInterval { date.timeIntervalSince1970 }
    var totalHours: Double { totalSeconds / 3600 }
}

private struct WakapiHeatmapCell {
    let level: Int
    let totalSeconds: Double
}

private struct WakapiActivitySnapshot {
    let recentPoints: [WakapiActivityPoint]
    let averageSeconds: Double
    let activeDays: Int
    let bestDay: WakapiActivityPoint?
    let heatmapWeeks: [[WakapiHeatmapCell]]
}



private enum WakapiDateParser {
    static func fractionalFormatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }

    static func regularFormatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }

    static func plainDateFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    static func parse(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        return fractionalFormatter().date(from: value)
            ?? regularFormatter().date(from: value)
            ?? plainDateFormatter().date(from: value)
    }
}

struct WakapiDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer


    @State private var selectedInstanceId: UUID
    @State private var summary: WakapiSummary?
    @State private var recentActivity: WakapiDailySummariesResponse?
    @State private var state: LoadableState<Void> = .idle
    @State private var selectedInterval: WakapiInterval = .today
    @State private var activeFilter: WakapiSummaryFilter?

    private let wakapiColor = ServiceType.wakapi.colors.primary

    enum WakapiInterval: String, CaseIterable, Identifiable {
        case today = "today"
        case yesterday = "yesterday"
        case last7Days = "last_7_days"
        case last30Days = "last_30_days"
        case last6Months = "last_6_months"
        case lastYear = "last_year"
        case allTime = "all_time"

        var id: String { rawValue }

        func label(using t: Translations) -> String {
            switch self {
            case .today: return t.wakapiIntervalToday
            case .yesterday: return t.wakapiIntervalYesterday
            case .last7Days: return t.wakapiIntervalLast7Days
            case .last30Days: return t.wakapiIntervalLast30Days
            case .last6Months: return t.wakapiIntervalLast6Months
            case .lastYear: return t.wakapiIntervalLastYear
            case .allTime: return t.wakapiIntervalAllTime
            }
        }
    }

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .wakapi,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: refreshAll
        ) {
            intervalPicker
            activeFilterBanner

            if let summary {
                overviewCard(summary)

                if let snapshot = activitySnapshot {
                    activityTrendCard(snapshot)
                    activityHeatmapCard(snapshot)
                }

                if let langs = summary.languages, !langs.isEmpty {
                    statListCard(
                        title: localizer.t.wakapiSectionLanguages,
                        icon: "curlybraces",
                        items: langs,
                        filterDimension: .language
                    )
                }

                if let projects = summary.projects, !projects.isEmpty {
                    statListCard(
                        title: localizer.t.wakapiSectionProjects,
                        icon: "folder",
                        items: projects,
                        filterDimension: .project
                    )
                }

                if let editors = summary.editors, !editors.isEmpty {
                    statListCard(
                        title: localizer.t.wakapiSectionEditors,
                        icon: "keyboard",
                        items: editors,
                        filterDimension: .editor
                    )
                }

                if let machines = summary.machines, !machines.isEmpty {
                    statListCard(
                        title: localizer.t.wakapiSectionMachines,
                        icon: "desktopcomputer",
                        items: machines,
                        filterDimension: .machine
                    )
                }

                if let oses = summary.operatingSystems, !oses.isEmpty {
                    statListCard(
                        title: localizer.t.wakapiSectionOperatingSystems,
                        icon: "laptopcomputer",
                        items: oses,
                        filterDimension: .operatingSystem
                    )
                }

                if let labels = summary.labels, !labels.isEmpty {
                    statListCard(
                        title: localizer.t.wakapiSectionLabels,
                        icon: "tag",
                        items: labels,
                        filterDimension: .label
                    )
                }

                if let categories = summary.categories, !categories.isEmpty {
                    statListCard(
                        title: localizer.t.wakapiSectionCategories,
                        icon: "square.grid.2x2",
                        items: categories
                    )
                }

                if let branches = summary.branches, !branches.isEmpty {
                    statListCard(
                        title: localizer.t.wakapiSectionBranches,
                        icon: "point.topleft.down.curvedto.point.bottomright.up",
                        items: branches
                    )
                }
            }
        }
        .navigationTitle(localizer.t.serviceWakapi)
        .task(id: fetchTaskKey) {
            await fetchSummary()
        }
        .task(id: activityTaskKey) {
            await fetchRecentActivity()
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .wakapi)
        summary = nil
        recentActivity = nil
        activeFilter = nil
    }

    private var intervalPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing) {
                ForEach(WakapiInterval.allCases) { interval in
                    FilterChip(title: interval.label(using: localizer.translations), selected: selectedInterval == interval, tint: wakapiColor) {
                        HapticManager.light()
                        withAnimation(AppTheme.motion) {
                            selectedInterval = interval
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var activeFilterBanner: some View {
        if let activeFilter {
            HStack(spacing: AppTheme.innerPadding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(localizer.t.wakapiActiveFilter)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                    Text(activeFilter.value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(localizer.t.wakapiClearFilter) {
                    HapticManager.light()
                    withAnimation(AppTheme.motion) {
                        self.activeFilter = nil
                        self.recentActivity = nil
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(wakapiColor)
                .frame(minHeight: AppTheme.minTarget)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppTheme.padding)
            .padding(.vertical, AppTheme.tileSpacing)
            .panelSurface()
        }
    }

    private func overviewCard(_ summary: WakapiSummary) -> some View {
        let total = summary.effectiveGrandTotal
        let hasActivity = total.totalSeconds ?? 0 > 0
        return HomelabPanel(title: localizer.t.wakapiTotalTimeCoded.sentenceCased(), icon: "timer", accent: wakapiColor) {
            if hasActivity {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(total.hours ?? 0)")
                        .font(.largeTitle.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppTheme.text)
                    Text(localizer.t.unitHours)
                        .font(.headline)
                        .foregroundStyle(AppTheme.textMuted)
                    Text("\(total.minutes ?? 0)")
                        .font(.largeTitle.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppTheme.text)
                    Text(localizer.t.unitMinutes)
                        .font(.headline)
                        .foregroundStyle(AppTheme.textMuted)
                }
                .accessibilityElement(children: .combine)
                Text(selectedInterval.label(using: localizer.translations))
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            } else {
                PanelNote(localizer.t.wakapiNoRecentActivity)
            }
        }
    }

    private func activityTrendCard(_ snapshot: WakapiActivitySnapshot) -> some View {
        HomelabPanel(title: localizer.t.wakapiRecentActivity.sentenceCased(), icon: "chart.bar", accent: wakapiColor, spacing: AppTheme.innerPadding) {
            Text(localizer.t.wakapiLast30DaysWindow)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
            Chart {
                ForEach(snapshot.recentPoints) { point in
                    BarMark(
                        x: .value("Day", point.date, unit: .day),
                        y: .value("Hours", point.totalHours)
                    )
                    .cornerRadius(2)
                    .foregroundStyle(point.date == snapshot.bestDay?.date ? wakapiColor : wakapiColor.opacity(0.5))
                }
                if snapshot.averageSeconds > 0 {
                    RuleMark(y: .value("Average", snapshot.averageSeconds / 3600))
                        .foregroundStyle(AppTheme.textMuted)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .frame(height: 180)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(AppTheme.border)
                    AxisValueLabel().font(.caption2).foregroundStyle(AppTheme.textMuted)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 7)) { value in
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            Text(activityAxisLabel(for: date))
                                .font(.caption2)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }
                }
            }
            VStack(spacing: 0) {
                KeyValueRow(
                    label: localizer.t.wakapiAveragePerDay,
                    value: recentActivity?.dailyAverage?.textIncludingOtherLanguage ?? recentActivity?.dailyAverage?.text ?? GrandTotal.format(totalSeconds: snapshot.averageSeconds)
                )
                KeyValueRow(label: localizer.t.jellystatActiveDays, value: "\(snapshot.activeDays) / \(snapshot.recentPoints.count)")
                KeyValueRow(label: localizer.t.wakapiBestDay, value: bestDayText(snapshot.bestDay))
            }
        }
    }

    private func bestDayText(_ point: WakapiActivityPoint?) -> String {
        guard let point, point.totalSeconds > 0 else { return "—" }
        return "\(GrandTotal.format(totalSeconds: point.totalSeconds)) · \(activityDateLabel(for: point))"
    }

    private func activityHeatmapCard(_ snapshot: WakapiActivitySnapshot) -> some View {
        HomelabPanel(title: localizer.t.wakapiActivityHeatmapTitle.sentenceCased(), icon: "square.grid.3x3.fill", accent: wakapiColor, spacing: AppTheme.innerPadding) {
            Text(localizer.t.wakapiLast20WeeksWindow)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 3) {
                    ForEach(snapshot.heatmapWeeks.indices, id: \.self) { week in
                        VStack(spacing: 3) {
                            ForEach(snapshot.heatmapWeeks[week].indices, id: \.self) { day in
                                heatmapCell(snapshot.heatmapWeeks[week][day].level)
                            }
                        }
                    }
                }
            }
            .defaultScrollAnchor(.trailing)
            .accessibilityHidden(true)
            HStack(spacing: 4) {
                Text(localizer.t.giteaLessActive)
                ForEach(wakapiHeatmapColors.indices, id: \.self) { heatmapCell($0) }
                Text(localizer.t.giteaMoreActive)
            }
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
            .accessibilityHidden(true)
        }
    }

    private func heatmapCell(_ level: Int) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(wakapiHeatmapColors[level])
            .frame(width: 13, height: 13)
    }

    private func statListCard(
        title: String,
        icon: String,
        items: [StatItem],
        filterDimension: WakapiSummaryFilter.Dimension? = nil
    ) -> some View {
        let sectionTotalSeconds = items.reduce(0) { $0 + $1.effectiveTotalSeconds }

        return HomelabPanel(title: title, icon: icon, accent: wakapiColor) {
            ForEach(items.prefix(5)) { item in
                statRow(
                    item: item,
                    filterDimension: filterDimension,
                    sectionTotalSeconds: sectionTotalSeconds
                )
            }
        }
    }

    @ViewBuilder
    private func statRow(
        item: StatItem,
        filterDimension: WakapiSummaryFilter.Dimension?,
        sectionTotalSeconds: Double
    ) -> some View {
        let row = statRowContent(item: item, sectionTotalSeconds: sectionTotalSeconds)

        if let filterDimension, let name = item.displayName, !name.isEmpty {
            Button {
                HapticManager.light()
                withAnimation(AppTheme.motion) {
                    activeFilter = WakapiSummaryFilter(dimension: filterDimension, value: name)
                    recentActivity = nil
                }
            } label: {
                row
            }
            .buttonStyle(.plain)
        } else {
            row
        }
    }

    private func statRowContent(item: StatItem, sectionTotalSeconds: Double) -> some View {
        ShareRow(
            label: item.displayName ?? localizer.t.unknown,
            value: item.displayText ?? formatTime(hours: item.effectiveHours, minutes: item.effectiveMinutes),
            percent: item.resolvedPercent(sectionTotalSeconds: sectionTotalSeconds),
            tint: wakapiColor
        )
        .contentShape(Rectangle())
    }

    private func formatTime(hours: Int?, minutes: Int?) -> String {
        let h = hours ?? 0
        let m = minutes ?? 0
        if h > 0 {
            return "\(h)\(localizer.t.unitHours) \(m)\(localizer.t.unitMinutes)"
        } else {
            return "\(m)\(localizer.t.unitMinutes)"
        }
    }

    private func activityAxisLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        return formatter.string(from: date)
    }

    private func activityDateLabel(for point: WakapiActivityPoint) -> String {
        activityAxisLabel(for: point.date)
    }

    private var fetchTaskKey: String {
        "\(selectedInstanceId.uuidString)-\(selectedInterval.rawValue)-\(activeFilter?.cacheKey ?? "none")"
    }

    private var activityTaskKey: String {
        "\(selectedInstanceId.uuidString)-activity-\(activeFilter?.cacheKey ?? "none")"
    }

    private var activitySnapshot: WakapiActivitySnapshot? {
        guard let recentActivity else { return nil }
        return buildActivitySnapshot(from: recentActivity)
    }

    private func fetchSummary(forceRefresh: Bool = false) async {
        do {
            if summary == nil {
                state = .loading
            }

            guard let client = await servicesStore.wakapiClient(instanceId: selectedInstanceId) else {
                state = .error(.notConfigured)
                return
            }

            let response = try await client.getSummary(
                interval: selectedInterval.rawValue,
                filter: activeFilter,
                forceRefresh: forceRefresh
            )

            withAnimation(AppTheme.motion) {
                self.summary = response
                self.state = .loaded(())
            }
        } catch let apiError as APIError {
            if summary == nil {
                state = .error(apiError)
            } else {
                state = .loaded(())
            }
        } catch {
            if summary == nil {
                state = .error(.custom(error.localizedDescription))
            } else {
                state = .loaded(())
            }
        }
    }

    private func fetchRecentActivity(forceRefresh: Bool = false) async {
        guard let client = await servicesStore.wakapiClient(instanceId: selectedInstanceId) else {
            recentActivity = nil
            return
        }

        do {
            let response = try await client.getDailySummaries(
                filter: activeFilter,
                forceRefresh: forceRefresh
            )
            withAnimation(AppTheme.motion) {
                recentActivity = response
            }
        } catch {
            recentActivity = nil
        }
    }

    private func refreshAll() async {
        async let summaryTask: Void = fetchSummary(forceRefresh: true)
        async let activityTask: Void = fetchRecentActivity(forceRefresh: true)
        _ = await (summaryTask, activityTask)
    }

    private func buildActivitySnapshot(from response: WakapiDailySummariesResponse) -> WakapiActivitySnapshot? {
        let calendar = Calendar.current
        let points = response.data.compactMap { entry -> WakapiActivityPoint? in
            guard
                let parsedDate = WakapiDateParser.parse(entry.range?.start)
                    ?? WakapiDateParser.parse(entry.range?.date)
                    ?? WakapiDateParser.parse(entry.range?.end)
            else {
                return nil
            }

            return WakapiActivityPoint(
                date: calendar.startOfDay(for: parsedDate),
                totalSeconds: max(entry.totalSeconds, 0.0)
            )
        }
        .sorted { $0.date < $1.date }

        guard !points.isEmpty else { return nil }

        let recentPoints = Array(points.suffix(30))
        let averageSeconds = recentPoints.isEmpty ? 0 : recentPoints.reduce(0) { $0 + $1.totalSeconds } / Double(recentPoints.count)
        let activeDays = recentPoints.filter { $0.totalSeconds > 0 }.count
        let bestDay = recentPoints.max { $0.totalSeconds < $1.totalSeconds }

        return WakapiActivitySnapshot(
            recentPoints: recentPoints,
            averageSeconds: averageSeconds,
            activeDays: activeDays,
            bestDay: bestDay,
            heatmapWeeks: buildHeatmapWeeks(from: points)
        )
    }

    private func buildHeatmapWeeks(from points: [WakapiActivityPoint]) -> [[WakapiHeatmapCell]] {
        let calendar = Calendar.current
        let totalsByDay = Dictionary(grouping: points, by: { calendar.startOfDay(for: $0.date) })
            .mapValues { $0.reduce(0) { $0 + $1.totalSeconds } }
        let maxTotal = max(totalsByDay.values.max() ?? 0.0, 1.0)
        let today = calendar.startOfDay(for: Date())
        let dayOfWeek = calendar.component(.weekday, from: today) - 1
        let weeksToShow = 20
        let totalDays = weeksToShow * 7 + dayOfWeek + 1
        let startDate = calendar.date(byAdding: .day, value: -(totalDays - 1), to: today) ?? today

        var weeks: [[WakapiHeatmapCell]] = []
        var currentWeek: [WakapiHeatmapCell] = []

        for offset in 0..<totalDays {
            guard let date = calendar.date(byAdding: .day, value: offset, to: startDate) else { continue }
            let day = calendar.startOfDay(for: date)
            let total = totalsByDay[day] ?? 0
            let level: Int
            if total <= 0 {
                level = 0
            } else {
                let ratio = total / maxTotal
                if ratio <= 0.25 {
                    level = 1
                } else if ratio <= 0.5 {
                    level = 2
                } else if ratio <= 0.75 {
                    level = 3
                } else {
                    level = 4
                }
            }

            currentWeek.append(WakapiHeatmapCell(level: level, totalSeconds: total))
            if currentWeek.count == 7 {
                weeks.append(currentWeek)
                currentWeek.removeAll(keepingCapacity: true)
            }
        }

        if !currentWeek.isEmpty {
            weeks.append(currentWeek)
        }

        return weeks
    }
}
