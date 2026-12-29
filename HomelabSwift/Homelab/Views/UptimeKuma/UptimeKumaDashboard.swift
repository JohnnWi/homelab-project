import SwiftUI

struct UptimeKumaDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer


    @State private var selectedInstanceId: UUID
    @State private var state: LoadableState<Void> = .idle
    @State private var dashboard: UptimeKumaDashboardData?

    private let kumaColor = ServiceType.uptimeKuma.colors.primary

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .uptimeKuma,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchDashboard(showLoading: false) }
        ) {
            overviewCard

            monitorsSection
        }
        .navigationTitle(ServiceType.uptimeKuma.displayName)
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
            dashboard = nil
            await fetchDashboard(showLoading: true)
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .uptimeKuma)
    }

    @ViewBuilder
    private var overviewCard: some View {
        let data = dashboard
        let monitors = data?.monitors ?? []
        let counts: [(StatusTone, Int, String)] = [
            (.error, data?.down ?? 0, localizer.t.uptimeKumaDown),
            (.warning, data?.pending ?? 0, localizer.t.uptimeKumaPending),
            (.info, data?.maintenance ?? 0, localizer.t.uptimeKumaMaintenance),
            (.unknown, data?.unknown ?? 0, localizer.t.uptimeKumaUnknown)
        ]
        let problems: [(tone: StatusTone, label: String)] = counts
            .filter { $0.1 > 0 }
            .map { (tone: $0.0, label: "\($0.1) \($0.2)") }

        InstancesSummary(
            label: localizer.t.uptimeKumaMonitors,
            tones: monitors.map { tone(for: $0.state) },
            okLabel: localizer.t.uptimeKumaUp,
            problems: problems
        )

        HStack(spacing: AppTheme.tileSpacing) {
            MetricTile(
                label: localizer.t.uptimeKumaUp,
                value: (data?.healthyPercent ?? 0).formatted(.percent.precision(.fractionLength(0))),
                icon: "waveform.path.ecg",
                tint: kumaColor
            )
            MetricTile(
                label: localizer.t.uptimeKumaAvgLatency,
                value: latencyText(data?.averageResponseTimeMs),
                icon: "timer",
                tint: kumaColor
            )
        }

        if let expiring = data?.expiringCertificates, expiring > 0 {
            Notice(tone: .warning, text: "\(localizer.t.uptimeKumaCertExpiring): \(expiring)")
        }
    }

    private var monitorsSection: some View {
        let monitors = dashboard?.monitors ?? []
        return Group {
            if monitors.isEmpty {
                if !state.isLoading {
                    StateMessage(icon: "waveform.path.ecg", title: localizer.t.uptimeKumaNoMonitors)
                }
            } else {
                HomelabPanel(title: localizer.t.uptimeKumaMonitors, icon: "waveform.path.ecg", accent: kumaColor) {
                    HeaderCount(value: monitors.count)
                } content: {
                    PanelRows(monitors) { monitor in
                        monitorRow(monitor)
                    }
                }
            }
        }
    }

    private func monitorRow(_ monitor: UptimeKumaMonitor) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: AppTheme.tileSpacing) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(monitor.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(2)
                    if let target = monitor.target {
                        Text(target)
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                StatusMark(tone: tone(for: monitor.state), label: label(for: monitor.state))
            }
            HStack(spacing: AppTheme.padding) {
                figure(localizer.t.uptimeKumaResponseTime, latencyText(monitor.responseTimeMs), tone: nil)
                if monitor.certDaysRemaining != nil {
                    figure(localizer.t.uptimeKumaCertDays, certText(monitor.certDaysRemaining), tone: certTone(monitor.certDaysRemaining))
                }
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func figure(_ title: String, _ value: String, tone: StatusTone?) -> some View {
        HStack(spacing: 4) {
            if let tone {
                Image(systemName: tone.filledSymbol)
                    .foregroundStyle(tone.color)
                    .accessibilityHidden(true)
            }
            Text(title).foregroundStyle(AppTheme.textMuted)
            Text(value)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(AppTheme.text)
        }
        .font(.caption)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func tone(for state: UptimeKumaMonitorState) -> StatusTone {
        switch state {
        case .up: return .ok
        case .down: return .error
        case .pending: return .warning
        case .maintenance: return .info
        case .unknown: return .unknown
        }
    }

    private func label(for state: UptimeKumaMonitorState) -> String {
        switch state {
        case .up: return localizer.t.uptimeKumaUp
        case .down: return localizer.t.uptimeKumaDown
        case .pending: return localizer.t.uptimeKumaPending
        case .maintenance: return localizer.t.uptimeKumaMaintenance
        case .unknown: return localizer.t.uptimeKumaUnknown
        }
    }

    private func certTone(_ days: Int?) -> StatusTone? {
        guard let days else { return nil }
        if days <= 7 { return .error }
        if days <= 14 { return .warning }
        return nil
    }

    private func certText(_ days: Int?) -> String {
        guard let days else { return localizer.t.notAvailable }
        return "\(days)d"
    }

    private func latencyText(_ value: Double?) -> String {
        guard let value else { return localizer.t.notAvailable }
        return "\(Int(value.rounded())) ms"
    }

    private func fetchDashboard(showLoading: Bool) async {
        guard let client = await servicesStore.uptimeKumaClient(instanceId: selectedInstanceId) else {
            state = .error(.notConfigured)
            return
        }

        if showLoading { state = .loading }
        do {
            dashboard = try await client.getDashboard()
            servicesStore.markInstanceReachable(selectedInstanceId)
            state = .loaded(())
        } catch {
            state = .error(APIError.custom(error.localizedDescription))
        }
    }
}
