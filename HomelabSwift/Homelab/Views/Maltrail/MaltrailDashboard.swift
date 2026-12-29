import SwiftUI
import Charts

struct MaltrailDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedInstanceId: UUID
    @State private var selectedDate: Date?
    @State private var dashboard: MaltrailDashboardData?
    @State private var selectedEvent: MaltrailEvent?
    @State private var state: LoadableState<Void> = .idle

    private let maltrailColor = ServiceType.maltrail.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .maltrail,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchDashboard(showLoading: false) }
        ) {
            overviewCard
            countsCard
            eventsSection
        }
        .navigationTitle(ServiceType.maltrail.displayName)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await fetchDashboard(showLoading: false) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(state.isLoading)
                .accessibilityLabel(localizer.t.refresh)
            }
        }
        .task(id: selectedInstanceId) {
            selectedDate = nil
            dashboard = nil
            await fetchDashboard(showLoading: true)
        }
        .sheet(item: $selectedEvent) { event in
            eventDetailSheet(event)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .maltrail)
    }

    private var overviewCard: some View {
        let latest = dashboard?.latestCount
        return VStack(spacing: AppTheme.tileSpacing) {
            MetricTile(
                label: localizer.t.maltrailLatestDay,
                value: Formatters.formatNumber(latest?.count ?? 0),
                detail: latest?.displayDate ?? localizer.t.notAvailable,
                icon: "exclamationmark.shield",
                tint: maltrailColor
            )
            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                MetricTile(label: localizer.t.maltrailTotalFindings, value: Formatters.formatNumber(dashboard?.totalFindings ?? 0), icon: "sum", tint: maltrailColor)
                MetricTile(label: localizer.t.maltrailEvents, value: Formatters.formatNumber(dashboard?.events.count ?? 0), icon: "list.bullet", tint: AppTheme.info)
            }
        }
    }

    private var countsCard: some View {
        let points = recentCountPoints
        return HomelabPanel(title: localizer.t.maltrailDailyCounts, icon: "chart.bar.xaxis", accent: maltrailColor, spacing: AppTheme.innerPadding) {
            HeaderCount(value: dashboard?.counts.count ?? 0)
        } content: {
            if points.isEmpty {
                PanelNote(localizer.t.maltrailNoCounts)
            } else {
                Chart(points) { point in
                    BarMark(
                        x: .value(localizer.t.maltrailSelectedDate, point.date, unit: .day),
                        y: .value(localizer.t.maltrailFindings, point.count)
                    )
                    .foregroundStyle(maltrailColor)
                    .cornerRadius(4)
                }
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .frame(height: 170)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppTheme.tileSpacing) {
                        ForEach(points.reversed()) { point in
                            dateChip(point)
                        }
                    }
                }
            }
        }
    }

    private var eventsSection: some View {
        let events = dashboard?.events ?? []
        return LazyVStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(localizer.t.maltrailEvents, systemImage: "exclamationmark.shield.fill")
                    .sectionLabel()
                Spacer()
                Text("\(events.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(maltrailColor)
            }

            if events.isEmpty {
                emptyState(title: localizer.t.maltrailNoEvents, icon: "shield.slash")
                    .panelSurface()
            } else {
                ForEach(events) { event in
                    eventCard(event)
                }
            }
        }
    }

    private var recentCountPoints: [MaltrailCountPoint] {
        Array((dashboard?.counts ?? []).prefix(14)).sorted { $0.timestamp < $1.timestamp }
    }

    private func dateChip(_ point: MaltrailCountPoint) -> some View {
        FilterChip(title: point.displayDate, count: point.count, selected: point.apiDate == selectedApiDate, tint: maltrailColor) {
            HapticManager.light()
            selectedDate = point.date
            Task { await fetchDashboard(showLoading: false) }
        }
    }

    private func eventCard(_ event: MaltrailEvent) -> some View {
        let properties = [event.protocolName?.uppercased(), event.sensor].compactMap { $0 }.filter { !$0.isEmpty }
        return Button {
            selectedEvent = event
        } label: {
            VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
                HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppTheme.text)
                            .lineLimit(2)
                        Text(event.route)
                            .font(.caption.monospaced())
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    ToneBadge(tone: severityTone(event.normalizedSeverity), label: event.normalizedSeverity.capitalized)
                }
                HStack(spacing: AppTheme.tileSpacing) {
                    ForEach(properties, id: \.self) { Tag($0) }
                    if let timestamp = event.timestamp, !timestamp.isEmpty {
                        Text(timestamp)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppTheme.padding)
            .panelSurface()
        }
        .buttonStyle(.plain)
    }

    private func eventDetailSheet(_ event: MaltrailEvent) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
                    VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
                        ToneBadge(tone: severityTone(event.normalizedSeverity), label: event.normalizedSeverity.capitalized)
                        Text(event.title)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(AppTheme.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(event.route)
                            .font(.footnote.monospaced())
                            .foregroundStyle(AppTheme.textMuted)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppTheme.padding)
                    .panelSurface()

                    detailGrid(event)

                    if !event.rawFields.isEmpty {
                        HomelabPanel(title: localizer.t.maltrailEventDetails, icon: "list.bullet.rectangle", accent: maltrailColor, spacing: 0) {
                            ForEach(event.rawFields.sorted(by: { $0.key.localizedStandardCompare($1.key) == .orderedAscending }), id: \.key) { key, value in
                                detailRow(title: key, value: value)
                            }
                        }
                    }
                }
                .padding(AppTheme.padding)
            }
            .background(AppTheme.background)
            .navigationTitle(localizer.t.maltrailEvents)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localizer.t.done) {
                        selectedEvent = nil
                    }
                }
            }
        }
    }

    private func detailGrid(_ event: MaltrailEvent) -> some View {
        VStack(spacing: 0) {
            detailRow(title: localizer.t.maltrailSource, value: event.source ?? "—")
            detailRow(title: localizer.t.maltrailDestination, value: event.destination ?? "—")
            detailRow(title: localizer.t.maltrailTrail, value: event.trail ?? "—")
            detailRow(title: localizer.t.maltrailProtocol, value: event.protocolName ?? "—")
            detailRow(title: localizer.t.maltrailSensor, value: event.sensor ?? "—")
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    private func detailRow(title: String, value: String) -> some View {
        KeyValueRow(label: title, value: value.isEmpty ? "—" : value)
            .textSelection(.enabled)
    }

    private func severityTone(_ value: String) -> StatusTone {
        let normalized = value.lowercased()
        if normalized.contains("crit") || normalized.contains("high") || normalized.contains("severe") {
            return .error
        }
        if normalized.contains("medium") || normalized.contains("warn") {
            return .warning
        }
        if normalized.contains("low") || normalized.contains("info") {
            return .info
        }
        return .unknown
    }

    private func emptyState(title: String, icon: String) -> some View {
        StateMessage(icon: icon, title: title)
    }

    private var selectedApiDate: String? {
        selectedDate.map(MaltrailDateFormatting.apiDayString)
    }

    private func fetchDashboard(showLoading: Bool) async {
        if showLoading {
            state = .loading
        }

        guard let client = await servicesStore.maltrailClient(instanceId: selectedInstanceId) else {
            state = .error(.notConfigured)
            return
        }

        do {
            let response = try await client.getDashboard(selectedDate: selectedDate)
            if selectedDate == nil {
                selectedDate = response.selectedDate
            }
            dashboard = response
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}
