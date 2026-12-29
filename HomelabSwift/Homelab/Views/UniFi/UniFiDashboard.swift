import SwiftUI
import Charts

struct UniFiDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedInstanceId: UUID
    @State private var selectedSiteId: String?
    @State private var data: UniFiDashboardData?
    @State private var state: LoadableState<Void> = .idle
    @State private var isPreview = false
    @State private var isViewVisible = false
    @State private var isFetchingDashboard = false
    @State private var selectedWANDate: Date?

    private let color = ServiceType.unifiNetwork.colors.primary

    init(instanceId: UUID, _previewData: UniFiDashboardData? = nil) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
        if let preview = _previewData {
            _data = State(initialValue: preview)
            _state = State(initialValue: .loaded(()))
            _isPreview = State(initialValue: true)
        }
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .unifiNetwork,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchDashboard(forceLoading: false) }
        ) {

            if let data {
                let scoped = data.scoped(to: selectedSiteId)
                if data.sites.count > 1 {
                    siteFilterBar(data.sites)
                }
                heroCard(scoped, totalSiteCount: data.sites.count)
                alertsRow(scoped)
                operationsBoard(scoped)
                if !scoped.ispMetrics.isEmpty { wanHealthCard(scoped) }
                overviewBoard(scoped)
                if scoped.mode == .localNetwork, !scoped.devices.isEmpty {
                    fabricBoard(scoped)
                }
                if scoped.mode == .localNetwork, !scoped.clients.isEmpty {
                    clientExperienceBoard(scoped)
                }
                if selectedSiteId == nil, data.sites.count > 1 {
                    siteDistributionCard(data.sites)
                }
                if scoped.mode == .localNetwork, !scoped.devices.isEmpty {
                    topologyPreviewCard(scoped)
                }
                if scoped.mode == .localNetwork,
                   scoped.devices.contains(where: { $0.liveTrafficBytesPerSecond != nil }) || scoped.clients.contains(where: { $0.liveTrafficBytesPerSecond != nil }) {
                    liveTrafficCard(scoped)
                }
                devicesNavCard(scoped, sites: scoped.sites)
                if scoped.mode == .localNetwork { clientsNavCard(scoped, sites: scoped.sites) }
                if selectedSiteId == nil || scoped.sites.count > 1 {
                    sitesSection(scoped.sites)
                }
                if scoped.mode == .localNetwork && !scoped.networks.isEmpty { networksSection(scoped.networks) }
                if !scoped.hosts.isEmpty { hostsSection(scoped.hosts) }
            }
        }
        .navigationTitle(ServiceType.unifiNetwork.displayName)
        .task { await fetchDashboard() }
        .onAppear { isViewVisible = true }
        .onDisappear { isViewVisible = false }
        .onChange(of: selectedInstanceId) { _, _ in
            data = nil
            selectedSiteId = nil
            selectedWANDate = nil
            Task { await fetchDashboard() }
        }
        .task(id: autoRefreshTaskKey) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(autoRefreshInterval))
                guard !Task.isCancelled else { break }
                guard scenePhase == .active, isViewVisible, !isPreview else { continue }
                await fetchDashboard(forceLoading: false)
            }
        }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .unifiNetwork)
        data = nil
    }

    // MARK: - Site Filter

    private func siteFilterBar(_ sites: [UniFiSite]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                siteChip(
                    title: localizer.t.unifiAllSites,
                    subtitle: "\(sites.count) \(localizer.t.unifiSites.lowercased())",
                    selected: selectedSiteId == nil
                ) {
                    selectedWANDate = nil
                    selectedSiteId = nil
                }

                ForEach(sites) { site in
                    siteChip(
                        title: site.displayName,
                        subtitle: "\(site.totalClients) \(localizer.t.unifiClients.lowercased())",
                        selected: selectedSiteId == site.siteId
                    ) {
                        selectedWANDate = nil
                        selectedSiteId = site.siteId
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func siteChip(title: String, subtitle: String, selected: Bool, action: @escaping () -> Void) -> some View {
        FilterChip(title: subtitle.isEmpty ? title : "\(title) · \(subtitle)", selected: selected, tint: color) {
            HapticManager.light()
            action()
        }
    }

    // MARK: - Hero Card

    private func heroCard(_ data: UniFiDashboardData, totalSiteCount: Int) -> some View {
        let currentSite = data.primarySite
        let latestWAN = data.latestWAN?.wan
        return HomelabPanel(spacing: AppTheme.gridSpacing) {
            HStack(alignment: .top, spacing: AppTheme.gridSpacing) {
                ServiceIconTile(type: .unifiNetwork, size: 60)
                VStack(alignment: .leading, spacing: 4) {
                    Text(heroTitle(data, totalSiteCount: totalSiteCount))
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(2)
                    Text(data.mode == .siteManager ? localizer.t.unifiSiteManager : localizer.t.unifiLocalNetwork)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                    if let isp = data.primarySite?.ispName ?? data.latestWAN?.wan?.ispName {
                        Text(isp)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            statusPill(data.offlineDevices == 0 && data.criticalAlerts == 0)
            if let currentSite {
                heroContextRow(site: currentSite)
            }
            HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                miniMetric(localizer.t.unifiDevices, value: "\(data.onlineDevices)/\(max(data.totalDevices, data.onlineDevices))", icon: "server.rack")
                miniMetric(localizer.t.unifiClients, value: "\(data.totalClients)", icon: "person.2")
                miniMetric(localizer.t.unifiSites, value: "\(data.sites.count)", icon: "building.2")
            }
            .fixedSize(horizontal: false, vertical: true)
            if let latestWAN {
                LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                    MetricTile(label: localizer.t.unifiLatency, value: formatMilliseconds(latestWAN.avgLatency))
                    MetricTile(label: localizer.t.unifiUptime, value: formatPercent(latestWAN.uptime))
                    MetricTile(label: localizer.t.unifiDownload, value: formatMbps(latestWAN.downloadKbps))
                    MetricTile(label: localizer.t.unifiUpload, value: formatMbps(latestWAN.uploadKbps))
                }
            }
        }
    }

    private func heroTitle(_ data: UniFiDashboardData, totalSiteCount: Int) -> String {
        if let selectedSiteId, let site = data.sites.first(where: { $0.siteId == selectedSiteId }) {
            return site.displayName
        }
        if totalSiteCount > 1 {
            return currentInstance?.displayLabel ?? ServiceType.unifiNetwork.displayName
        }
        return data.primarySite?.displayName ?? currentInstance?.displayLabel ?? ServiceType.unifiNetwork.displayName
    }

    // MARK: - Alerts Row

    @ViewBuilder
    private func alertsRow(_ data: UniFiDashboardData) -> some View {
        if data.pendingUpdates > 0 || data.criticalAlerts > 0 || data.unauthorizedGuests > 0 {
            VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
                if data.criticalAlerts > 0 {
                    Notice(tone: .warning, text: String(format: localizer.t.unifiCriticalAlertsFormat, data.criticalAlerts))
                }
                if data.unauthorizedGuests > 0 {
                    Notice(tone: .warning, text: String(format: localizer.t.unifiUnauthorizedGuestsFormat, data.unauthorizedGuests))
                }
                if data.pendingUpdates > 0 {
                    Notice(tone: .info, text: String(format: localizer.t.unifiPendingUpdatesFormat, data.pendingUpdates))
                }
            }
        }
    }

    private func heroContextRow(site: UniFiSite) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing) {
                if let gateway = site.gatewayName {
                    FeatureTag(icon: "wifi.router", label: gateway)
                }
                if let timezone = site.meta?.timezone {
                    FeatureTag(icon: "clock", label: timezone)
                }
            }
        }
    }

    // MARK: - Operations Board

    private func operationsBoard(_ data: UniFiDashboardData) -> some View {
        let latestWAN = data.latestWAN?.wan
        let ports = data.devices.flatMap(\.ports)
        let activePorts = ports.filter { $0.up == true }.count
        let poeDraw = ports.compactMap(\.poePowerWatts).reduce(0, +)
        let liveTraffic = data.devices.compactMap(\.liveTrafficBytesPerSecond).reduce(0, +)
            + data.clients.compactMap(\.liveTrafficBytesPerSecond).reduce(0, +)
        let wirelessQuality = averageInt(data.clients.compactMap(\.wifiExperience))
        let attentionCount = data.offlineDevices + data.pendingUpdates + data.criticalAlerts + data.unauthorizedGuests

        return VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.unifiOperations).sectionLabel()
            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                MetricTile(
                    label: localizer.t.unifiWan,
                    value: latestWAN.map { formatMilliseconds($0.avgLatency) } ?? data.primarySite?.statistics?.percentages?.wanUptime.map { formatPercent($0) } ?? "—",
                    detail: latestWAN.map { "\(localizer.t.unifiPacketLoss): \(formatPercent($0.packetLoss))" } ?? localizer.t.unifiInternetHealth,
                    icon: "network",
                    tint: (latestWAN?.packetLoss ?? 0) > 0 ? AppTheme.warning : color
                )
                MetricTile(
                    label: localizer.t.unifiDevices,
                    value: "\(data.onlineDevices)/\(max(data.totalDevices, data.onlineDevices))",
                    detail: data.pendingUpdates > 0 ? String(format: localizer.t.unifiPendingUpdatesFormat, data.pendingUpdates) : localizer.t.statusOnline,
                    icon: "server.rack",
                    tint: data.offlineDevices > 0 ? AppTheme.warning : color
                )
                MetricTile(
                    label: localizer.t.unifiClients,
                    value: "\(data.totalClients)",
                    detail: "\(data.wirelessClients) \(localizer.t.unifiWifiClients.lowercased()) · \(data.wiredClients) \(localizer.t.unifiWiredClients.lowercased())",
                    icon: "person.2",
                    tint: wirelessQuality.map(qualityTint(for:)) ?? color
                )
                MetricTile(
                    label: localizer.t.unifiLan,
                    value: data.mode == .localNetwork ? "\(activePorts)" : "\(data.hosts.count)",
                    detail: data.mode == .localNetwork
                        ? "\(data.networks.count) \(localizer.t.unifiNetworks.lowercased()) · \(poeDraw > 0 ? String(format: "%.1f W PoE", poeDraw) : rateString(liveTraffic))"
                        : "\(data.sites.count) \(localizer.t.unifiSites.lowercased())",
                    icon: "point.3.connected.trianglepath.dotted",
                    tint: color
                )
            }
            if attentionCount > 0 {
                ToneBadge(tone: .warning, label: "\(attentionCount) \(localizer.t.unifiNeedsAttention.lowercased())")
            }
        }
    }

    // MARK: - Overview Board

    private func overviewBoard(_ data: UniFiDashboardData) -> some View {
        let aps = data.devices.filter { UniFiDeviceClassifier.isAP($0) }.count
        let switches = data.devices.filter { UniFiDeviceClassifier.isSwitch($0) }.count
        let gateways = data.devices.filter { UniFiDeviceClassifier.isGateway($0) }.count
        let clientTotal = Double(max(data.totalClients, 1))

        return VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
            HomelabPanel(title: localizer.t.unifiClients, icon: "person.2", accent: color, spacing: 4) {
                ShareRow(
                    label: localizer.t.unifiWifiClients,
                    value: "\(data.wirelessClients)",
                    percent: Double(data.wirelessClients) / clientTotal * 100,
                    icon: "wifi",
                    tint: color
                )
                ShareRow(
                    label: localizer.t.unifiWiredClients,
                    value: "\(data.wiredClients)",
                    percent: Double(data.wiredClients) / clientTotal * 100,
                    icon: "cable.connector",
                    tint: AppTheme.info
                )
            }
            HomelabPanel(title: localizer.t.summaryTitle, icon: "square.stack.3d.up", accent: color, spacing: 0) {
                KeyValueRow(label: localizer.t.unifiAPs, value: "\(aps)")
                KeyValueRow(label: localizer.t.unifiSwitches, value: "\(switches)")
                KeyValueRow(label: localizer.t.unifiGateways, value: "\(gateways)")
                KeyValueRow(label: localizer.t.unifiSites, value: "\(data.sites.count)")
                if data.mode == .localNetwork {
                    KeyValueRow(label: localizer.t.unifiNetworks, value: "\(data.networks.count)")
                }
                if !data.hosts.isEmpty {
                    KeyValueRow(label: localizer.t.unifiHosts, value: "\(data.hosts.count)")
                }
            }
        }
    }

    // MARK: - Fabric Board

    private func fabricBoard(_ data: UniFiDashboardData) -> some View {
        let radios = data.devices.flatMap(\.radios)
        let radioQualities = radios.compactMap(\.satisfaction)
        let averageQuality = radioQualities.isEmpty ? nil : Int((radioQualities.reduce(0, +) / Double(radioQualities.count)).rounded())
        let apCount = data.devices.filter { UniFiDeviceClassifier.isAP($0) }.count
        let ports = data.devices.flatMap(\.ports)
        let poePorts = ports.filter { ($0.poePowerWatts ?? 0) > 0 }
        let poeCapablePorts = ports.filter { $0.poeEnabled == true || $0.poePowerWatts != nil || $0.poeMode != nil }
        let poeDraw = poePorts.compactMap(\.poePowerWatts).reduce(0, +)
        let uplinks = ports.filter { $0.isUplink == true }
        let activeUplinks = uplinks.filter { $0.up == true }
        let fastestUplink = uplinks.compactMap(\.speedMbps).max()
        let uplinkTraffic = uplinks.compactMap(\.liveTrafficBytesPerSecond).reduce(0, +)

        return HomelabPanel(title: localizer.t.unifiFabric, icon: "point.3.filled.connected.trianglepath.dotted", accent: color, spacing: AppTheme.innerPadding) {
            fabricRow(
                title: localizer.t.unifiCoverage,
                value: averageQuality.map { Formatters.formatPercent(Double($0)) } ?? "—",
                subtitle: "\(apCount) \(localizer.t.unifiAPs) · \(radios.count) \(localizer.t.unifiWifiRadios.lowercased())",
                tint: qualityTint(for: averageQuality),
                icon: "wifi",
                progress: averageQuality.map { Double($0) / 100.0 }
            )
            Hairline()
            fabricRow(
                title: "PoE",
                value: poeDraw > 0 ? String(format: "%.1f W", poeDraw) : "—",
                subtitle: "\(poePorts.count) / \(max(poeCapablePorts.count, poePorts.count)) \(localizer.t.unifiPorts.lowercased())",
                tint: color,
                icon: "bolt",
                progress: poeCapablePorts.isEmpty ? nil : Double(poePorts.count) / Double(max(poeCapablePorts.count, 1))
            )
            Hairline()
            fabricRow(
                title: localizer.t.unifiUplinks,
                value: "\(activeUplinks.count)",
                subtitle: "\(formatLinkSpeed(fastestUplink)) · \(uplinkTraffic > 0 ? rateString(uplinkTraffic) : localizer.t.unifiThroughput.lowercased())",
                tint: color,
                icon: "arrow.up.to.line",
                progress: nil
            )
        }
    }

    // MARK: - Client Experience

    private func clientExperienceBoard(_ data: UniFiDashboardData) -> some View {
        let wirelessClients = data.clients.filter {
            $0.type?.uppercased() == "WIRELESS" || $0.accessPointName != nil || $0.signalStrength != nil || $0.wifiExperience != nil
        }
        let averageExperience = averageInt(wirelessClients.compactMap(\.wifiExperience))
        let averageSignal = averageInt(wirelessClients.compactMap { $0.signalStrength.map(Double.init) })
        let busiestClient = data.clients
            .compactMap { client -> (UniFiClient, Double)? in
                guard let total = client.liveTrafficBytesPerSecond else { return nil }
                return (client, total)
            }
            .sorted { $0.1 > $1.1 }
            .first
        let rankedAPs = data.devices
            .filter { UniFiDeviceClassifier.isAP($0) }
            .sorted { lhs, rhs in
                let lhsLoad = lhs.clientCount ?? lhs.radios.compactMap(\.clientCount).reduce(0, +)
                let rhsLoad = rhs.clientCount ?? rhs.radios.compactMap(\.clientCount).reduce(0, +)
                if lhsLoad != rhsLoad {
                    return lhsLoad > rhsLoad
                }
                let lhsQuality = averageInt(lhs.radios.compactMap(\.satisfaction)) ?? 0
                let rhsQuality = averageInt(rhs.radios.compactMap(\.satisfaction)) ?? 0
                return lhsQuality > rhsQuality
            }
        let totalGuests = data.clients.filter(\.isGuestUnauthorized).count

        return HomelabPanel(title: localizer.t.unifiClientExperience, icon: "wifi", accent: color, spacing: AppTheme.innerPadding) {
            fabricRow(
                title: localizer.t.unifiQuality,
                value: averageExperience.map { Formatters.formatPercent(Double($0)) } ?? "—",
                subtitle: "\(wirelessClients.count) \(localizer.t.unifiWifiClients.lowercased()) · \(totalGuests) \(localizer.t.unifiGuestUnauthorized.lowercased())",
                tint: qualityTint(for: averageExperience),
                icon: "gauge.with.dots.needle.67percent",
                progress: averageExperience.map { Double($0) / 100.0 }
            )
            Hairline()
            fabricRow(
                title: localizer.t.unifiSignal,
                value: averageSignal.map { "\($0) dBm" } ?? "—",
                subtitle: rankedAPs.first.map { "\($0.displayName) · \(($0.clientCount ?? $0.radios.compactMap(\.clientCount).reduce(0, +))) \(localizer.t.unifiClients.lowercased())" } ?? localizer.t.unifiNoClients,
                tint: signalTint(for: averageSignal),
                icon: "dot.radiowaves.left.and.right",
                progress: signalProgress(for: averageSignal)
            )
            if let busiestClient {
                Hairline()
                PanelRow(
                    title: busiestClient.0.displayName,
                    detail: joined([busiestClient.0.accessPointName, busiestClient.0.networkName])
                ) {
                    iconBox("arrow.up.arrow.down", tint: color)
                } trailing: {
                    VStack(alignment: .trailing, spacing: 2) {
                        rateLabel(busiestClient.1)
                        if let experience = busiestClient.0.wifiExperience {
                            Text("\(Int(experience.rounded()))% \(localizer.t.unifiQuality.lowercased())")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }
                }
            }
            if !rankedAPs.isEmpty {
                Hairline()
                Text(localizer.t.unifiWifiRadios).sectionLabel()
                ForEach(Array(rankedAPs.prefix(3))) { accessPoint in
                    accessPointQualityRow(accessPoint)
                }
            }
        }
    }

    // MARK: - Site Distribution

    private func siteDistributionCard(_ sites: [UniFiSite]) -> some View {
        HomelabPanel(title: localizer.t.unifiSiteDistribution, icon: "chart.bar", accent: color, spacing: AppTheme.innerPadding) {
            HeaderCount(value: sites.count)
        } content: {
            Chart(sites) { site in
                BarMark(
                    x: .value(localizer.t.unifiSites, site.displayName),
                    y: .value(localizer.t.unifiClients, site.totalClients)
                )
                .foregroundStyle(color)
                .position(by: .value("Metric", localizer.t.unifiClients))
                .cornerRadius(AppTheme.markRadius)

                BarMark(
                    x: .value(localizer.t.unifiSites, site.displayName),
                    y: .value(localizer.t.unifiDevices, max((site.counts.totalDevice ?? 0) - site.offlineDevices, 0))
                )
                .foregroundStyle(AppTheme.info)
                .position(by: .value("Metric", localizer.t.unifiDevices))
                .cornerRadius(AppTheme.markRadius)
            }
            .frame(height: 180)
            .chartYAxis { AxisMarks(position: .leading) }

            ChartLegend(items: [(localizer.t.unifiClients, color), (localizer.t.unifiDevices, AppTheme.info)])

            PanelRows(sites) { site in
                PanelRow(
                    title: site.displayName,
                    detail: "\(site.totalClients) \(localizer.t.unifiClients.lowercased()) · \(site.counts.totalDevice ?? 0) \(localizer.t.unifiDevices.lowercased())"
                ) {
                    iconBox("building.2", tint: selectedSiteId == site.siteId ? AppTheme.accent : color)
                } trailing: {
                    if let uptime = site.statistics?.percentages?.wanUptime {
                        Text(Formatters.formatPercent(uptime))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppTheme.text)
                    } else if site.offlineDevices > 0 {
                        ToneBadge(tone: .warning, label: "\(site.offlineDevices)")
                    }
                }
            }
        }
    }

    // MARK: - Live Traffic

    private func liveTrafficCard(_ data: UniFiDashboardData) -> some View {
        let rankedDevices = data.devices
            .compactMap { device -> (UniFiDevice, Double)? in
                guard let total = device.liveTrafficBytesPerSecond else { return nil }
                return (device, total)
            }
            .sorted { $0.1 > $1.1 }
        let rankedClients = data.clients
            .compactMap { client -> (UniFiClient, Double)? in
                guard let total = client.liveTrafficBytesPerSecond else { return nil }
                return (client, total)
            }
            .sorted { $0.1 > $1.1 }
        let topDevices = Array(rankedDevices.prefix(4))
        let topClients = Array(rankedClients.prefix(4))
        let aggregateTraffic = topDevices.map(\.1).reduce(0, +) + topClients.map(\.1).reduce(0, +)

        return HomelabPanel(title: localizer.t.unifiTrafficNow, icon: "arrow.up.arrow.down", accent: color, spacing: AppTheme.innerPadding) {
            if aggregateTraffic > 0 {
                rateLabel(aggregateTraffic)
            }
        } content: {
            if !topDevices.isEmpty {
                Text(localizer.t.unifiDevices).sectionLabel()
                ForEach(topDevices, id: \.0.id) { lane in
                    trafficDeviceRow(device: lane.0, value: lane.1, maximum: topDevices.first?.1 ?? lane.1)
                }
            }
            if !topClients.isEmpty {
                if !topDevices.isEmpty { Hairline() }
                Text(localizer.t.unifiClients).sectionLabel()
                ForEach(topClients, id: \.0.id) { lane in
                    trafficClientRow(client: lane.0, value: lane.1, maximum: topClients.first?.1 ?? lane.1)
                }
            }
        }
    }

    // MARK: - Topology Preview

    private func topologyPreviewCard(_ data: UniFiDashboardData) -> some View {
        let gateway = data.devices.first(where: { UniFiDeviceClassifier.isGateway($0) }) ?? data.devices.first
        let children = topologyChildren(for: gateway, in: data.devices)
        let aggregateTraffic = data.devices.compactMap(\.liveTrafficBytesPerSecond).reduce(0, +).nilIfZero

        return HomelabPanel(title: localizer.t.unifiTopology, icon: "point.3.connected.trianglepath.dotted", accent: color, spacing: AppTheme.innerPadding) {
            if let aggregateTraffic {
                rateLabel(aggregateTraffic)
            }
        } content: {
            if let gateway {
                topologyNode(gateway, emphasis: true)
                    .frame(maxWidth: .infinity)

                if !children.isEmpty {
                    GeometryReader { geometry in
                        let segment = geometry.size.width / CGFloat(children.count)

                        ZStack(alignment: .topLeading) {
                            ForEach(Array(children.enumerated()), id: \.element.id) { index, child in
                                let x = segment * (CGFloat(index) + 0.5)

                                Path { path in
                                    path.move(to: CGPoint(x: geometry.size.width / 2, y: 0))
                                    path.addLine(to: CGPoint(x: x, y: 48))
                                }
                                .stroke(
                                    child.liveTrafficBytesPerSecond != nil ? color : AppTheme.outline,
                                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: child.liveTrafficBytesPerSecond != nil ? [] : [5, 5])
                                )

                                topologyNode(child)
                                    .frame(width: min(110, segment - 8))
                                    .position(x: x, y: 96)
                            }
                        }
                    }
                    .frame(height: 146)

                    Hairline()
                    PanelRows(children) { child in
                        topologyLinkRow(child)
                    }
                }
            }
        }
    }

    // MARK: - Devices Nav Card

    private func devicesNavCard(_ data: UniFiDashboardData, sites: [UniFiSite]) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.unifiDevices)
                .sectionLabel()
            NavigationLink(destination: UniFiDevicesView(instanceId: selectedInstanceId, initialDevices: data.devices, sites: sites, selectedSiteId: selectedSiteId)) {
                HStack(spacing: AppTheme.innerPadding) {
                    ServiceIconTile(type: .unifiNetwork)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(data.onlineDevices) / \(max(data.totalDevices, data.onlineDevices)) \(localizer.t.statusOnline)")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(AppTheme.text)
                        deviceTypeSummary(data.devices)
                    }
                    Spacer(minLength: 0)
                    if data.pendingUpdates > 0 {
                        ToneBadge(tone: .info, label: String(format: localizer.t.unifiPendingUpdatesFormat, data.pendingUpdates))
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                        .accessibilityHidden(true)
                }
                .padding(AppTheme.padding)
                .panelSurface()
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func deviceTypeSummary(_ devices: [UniFiDevice]) -> some View {
        let aps = devices.filter { UniFiDeviceClassifier.isAP($0) }.count
        let switches = devices.filter { UniFiDeviceClassifier.isSwitch($0) }.count
        let gateways = devices.filter { UniFiDeviceClassifier.isGateway($0) }.count
        let parts = [
            aps > 0 ? "\(aps) \(localizer.t.unifiAPs)" : nil,
            switches > 0 ? "\(switches) \(localizer.t.unifiSwitches)" : nil,
            gateways > 0 ? "\(gateways) \(localizer.t.unifiGateways)" : nil
        ].compactMap { $0 }
        if !parts.isEmpty {
            Text(parts.joined(separator: "  •  "))
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
        }
    }

    // MARK: - Clients Nav Card

    private func clientsNavCard(_ data: UniFiDashboardData, sites: [UniFiSite]) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.unifiClients)
                .sectionLabel()
            NavigationLink(destination: UniFiClientsView(instanceId: selectedInstanceId, initialClients: data.clients, sites: sites, selectedSiteId: selectedSiteId, onRefresh: { self.data = $0 })) {
                HStack(spacing: AppTheme.innerPadding) {
                    IconTile(icon: "person.2", tint: color)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(data.totalClients) \(localizer.t.unifiClients)")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(AppTheme.text)
                        Text("\(data.wirelessClients) \(localizer.t.unifiWifiClients) · \(data.wiredClients) \(localizer.t.unifiWiredClients)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    Spacer(minLength: 0)
                    if data.unauthorizedGuests > 0 {
                        ToneBadge(tone: .warning, label: "\(data.unauthorizedGuests) \(localizer.t.unifiGuest)")
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                        .accessibilityHidden(true)
                }
                .padding(AppTheme.padding)
                .panelSurface()
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - WAN Health Card

    private func wanHealthCard(_ data: UniFiDashboardData) -> some View {
        let points = data.ispMetrics.flatMap(\.periods).sorted { $0.date < $1.date }.suffix(96)
        let pointsArray = Array(points)
        let hasThroughput = points.contains { $0.wan?.downloadKbps != nil || $0.wan?.uploadKbps != nil }
        let selectedPoint = wanSelection(in: pointsArray)

        return HomelabPanel(title: localizer.t.unifiInternetHealth, icon: "waveform.path.ecg", accent: color, spacing: AppTheme.padding) {
            if let selectedPoint {
                Text(selectedPoint.date.formatted(.dateTime.hour().minute()))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
            }
        } content: {
            if let latest = (selectedPoint ?? data.latestWAN)?.wan {
                VStack(spacing: 0) {
                    KeyValueRow(label: localizer.t.unifiLatency, value: formatMilliseconds(latest.avgLatency))
                    KeyValueRow(label: localizer.t.unifiPacketLoss, value: formatPercent(latest.packetLoss))
                    KeyValueRow(label: localizer.t.unifiUptime, value: formatPercent(latest.uptime))
                    if hasThroughput {
                        KeyValueRow(label: localizer.t.unifiDownload, value: formatMbps(latest.downloadKbps))
                        KeyValueRow(label: localizer.t.unifiUpload, value: formatMbps(latest.uploadKbps))
                    }
                }
            }
            latencyChart(pointsArray, selectedPoint: selectedPoint)
            if hasThroughput {
                Hairline()
                throughputChart(pointsArray, selectedPoint: selectedPoint)
            }
        }
    }

    private func latencyChart(_ points: [UniFiISPMetricPoint], selectedPoint: UniFiISPMetricPoint?) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.unifiLatency).sectionLabel()

            Chart(points) { point in
                if let latency = point.wan?.avgLatency {
                    AreaMark(x: .value(localizer.t.unifiTime, point.date), y: .value(localizer.t.unifiLatency, latency))
                        .foregroundStyle(color.chartFill)
                        .interpolationMethod(.monotone)
                    LineMark(x: .value(localizer.t.unifiTime, point.date), y: .value(localizer.t.unifiLatency, latency))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .interpolationMethod(.monotone)
                }

                if selectedPoint?.id == point.id, let latency = point.wan?.avgLatency {
                    RuleMark(x: .value(localizer.t.unifiTime, point.date))
                        .foregroundStyle(AppTheme.outline)
                    PointMark(x: .value(localizer.t.unifiTime, point.date), y: .value(localizer.t.unifiLatency, latency))
                        .foregroundStyle(color)
                        .symbolSize(54)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis { AxisMarks(position: .leading) }
            .transaction { $0.animation = nil }
            .chartOverlay { wanScrubber($0, points: points) }
            .frame(height: 120)
        }
    }

    private func wanScrubber(_ proxy: ChartProxy, points: [UniFiISPMetricPoint]) -> some View {
        GeometryReader { geometry in
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { value in
                            updateWANSelection(at: value.location, proxy: proxy, geometry: geometry, points: points)
                        }
                        .onEnded { _ in
                            selectedWANDate = nil
                        }
                )
        }
    }

    private func throughputChart(_ points: [UniFiISPMetricPoint], selectedPoint: UniFiISPMetricPoint?) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.unifiThroughput).sectionLabel()

            Chart(points) { point in
                if let download = point.wan?.downloadKbps {
                    LineMark(
                        x: .value(localizer.t.unifiTime, point.date),
                        y: .value(localizer.t.unifiThroughput, download / 1000),
                        series: .value("Series", "download")
                    )
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.monotone)
                }
                if let upload = point.wan?.uploadKbps {
                    LineMark(
                        x: .value(localizer.t.unifiTime, point.date),
                        y: .value(localizer.t.unifiThroughput, upload / 1000),
                        series: .value("Series", "upload")
                    )
                    .foregroundStyle(AppTheme.violet)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.monotone)
                }
                if selectedPoint?.id == point.id {
                    RuleMark(x: .value(localizer.t.unifiTime, point.date))
                        .foregroundStyle(AppTheme.outline)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis { AxisMarks(position: .leading) }
            .transaction { $0.animation = nil }
            .chartOverlay { wanScrubber($0, points: points) }
            .frame(height: 120)

            ChartLegend(items: [(localizer.t.unifiDownload, color), (localizer.t.unifiUpload, AppTheme.violet)])
        }
    }

    // MARK: - Sites Section

    private func sitesSection(_ sites: [UniFiSite]) -> some View {
        HomelabPanel(title: localizer.t.unifiSites, icon: "building.2", accent: color) {
            HeaderCount(value: sites.count)
        } content: {
            PanelRows(sites) { site in
                PanelRow(title: site.displayName, detail: joined([site.gatewayName, site.meta?.timezone])) {
                    if site.offlineDevices > 0 {
                        ToneBadge(tone: .warning, label: "\(site.offlineDevices)")
                    }
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(site.totalClients, format: .number)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppTheme.text)
                        Text(localizer.t.unifiClients)
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
            }
        }
    }

    // MARK: - Networks Section

    private func networksSection(_ networks: [UniFiNetwork]) -> some View {
        HomelabPanel(title: localizer.t.unifiNetworks, icon: "network", accent: color) {
            HeaderCount(value: networks.count)
        } content: {
            PanelRows(networks) { network in
                PanelRow(
                    title: network.displayName,
                    detail: joined([network.ipSubnet, network.vlanId.map { "\(localizer.t.unifiVlan) \($0)" }])
                ) {
                    if network.isGuestNetwork {
                        ToneBadge(tone: .info, label: localizer.t.unifiGuest)
                    }
                    if network.dhcpEnabled == true {
                        Tag(localizer.t.unifiDhcp)
                    }
                }
            }
        }
    }

    // MARK: - Hosts Section

    private func hostsSection(_ hosts: [UniFiHost]) -> some View {
        HomelabPanel(title: localizer.t.unifiHosts, icon: "server.rack", accent: color) {
            HeaderCount(value: hosts.count)
        } content: {
            PanelRows(hosts) { host in
                PanelRow(title: host.displayName, detail: joined([host.ipAddress, host.reportedState?.version])) {
                    StatusMark(tone: host.isConnected ? .ok : .warning, label: host.state.capitalized)
                }
            }
        }
    }

    // MARK: - Shared Components

    private var currentInstance: ServiceInstance? {
        servicesStore.instance(id: selectedInstanceId)
    }

    private var currentAuthMode: UniFiAuthMode {
        currentInstance?.unifiAuthMode ?? .siteManager
    }

    private var autoRefreshTaskKey: String {
        "\(selectedInstanceId.uuidString):\(currentAuthMode.rawValue)"
    }

    private var autoRefreshInterval: Double {
        currentAuthMode == .localNetwork ? 30 : 75
    }

    private func iconBox(_ systemName: String, tint: Color) -> some View {
        IconTile(icon: systemName, tint: tint, size: 36)
    }

    private func statusPill(_ ok: Bool) -> some View {
        ToneBadge(tone: ok ? .ok : .warning, label: ok ? localizer.t.statusOnline : localizer.t.unifiNeedsAttention)
    }

    private func miniMetric(_ title: String, value: String, icon: String) -> some View {
        MetricTile(label: title, value: value, icon: icon, tint: color)
    }

    /// Figure of the network with its context, and a meter when it is a share of something.
    private func fabricRow(title: String, value: String, subtitle: String, tint: Color, icon: String, progress: Double?) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(spacing: AppTheme.innerPadding) {
                Image(systemName: icon)
                    .font(.body)
                    .foregroundStyle(tint)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                    Text(subtitle)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(value)
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            if let progress {
                Meter(percent: min(max(progress, 0), 1) * 100, fill: tint)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func joined(_ values: [String?]) -> String {
        values
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func rateLabel(_ value: Double) -> some View {
        Text(rateString(value))
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(AppTheme.text)
            .contentTransition(.numericText())
    }

    private func accessPointQualityRow(_ device: UniFiDevice) -> some View {
        let quality = averageInt(device.radios.compactMap(\.satisfaction))
        let load = device.clientCount ?? device.radios.compactMap(\.clientCount).reduce(0, +)

        return VStack(alignment: .leading, spacing: 4) {
            PanelRow(title: device.displayName, detail: "\(load) \(localizer.t.unifiClients.lowercased())") {
                UniFiDeviceGlyph(device: device, size: 18, compact: true)
            } trailing: {
                Text(quality.map { Formatters.formatPercent(Double($0)) } ?? "—")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.text)
            }
            if let quality {
                Meter(percent: Double(quality), fill: qualityTint(for: quality), height: 4)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func trafficDeviceRow(device: UniFiDevice, value: Double, maximum: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            PanelRow(title: device.displayName, detail: device.model ?? device.kindLabel) {
                UniFiDeviceGlyph(device: device, size: 18, compact: true)
            } trailing: {
                rateLabel(value)
            }
            trafficBar(value: value, maximum: maximum, tint: color)
        }
    }

    private func trafficClientRow(client: UniFiClient, value: Double, maximum: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            PanelRow(title: client.displayName, detail: joined([client.accessPointName, client.networkName])) {
                iconBox("iphone", tint: AppTheme.info)
            } trailing: {
                rateLabel(value)
            }
            trafficBar(value: value, maximum: maximum, tint: AppTheme.info)
        }
    }

    private func trafficBar(value: Double, maximum: Double, tint: Color) -> some View {
        Meter(percent: maximum > 0 ? min(max(value / maximum, 0), 1) * 100 : 0, fill: tint, height: 4)
    }

    // MARK: - Formatters

    private func formatMilliseconds(_ value: Double?) -> String {
        guard let value else { return localizer.t.notAvailable }
        return "\(Int(value.rounded())) ms"
    }

    private func formatPercent(_ value: Double?) -> String {
        guard let value else { return localizer.t.notAvailable }
        return Formatters.formatPercent(value)
    }

    private func formatMbps(_ kbps: Double?) -> String {
        guard let kbps, kbps > 0 else { return localizer.t.notAvailable }
        let mbps = kbps / 1000.0
        if mbps < 1 { return String(format: "%.0f kbps", kbps) }
        return String(format: "%.1f Mbps", mbps)
    }

    private func rateString(_ bytesPerSecond: Double) -> String {
        "\(Formatters.formatBytes(bytesPerSecond))/s"
    }

    private func formatLinkSpeed(_ mbps: Int?) -> String {
        guard let mbps, mbps > 0 else { return localizer.t.notAvailable }
        if mbps >= 1000 {
            return String(format: "%.1f Gbps", Double(mbps) / 1000.0)
        }
        return "\(mbps) Mbps"
    }

    private func wanSelection(in points: [UniFiISPMetricPoint]) -> UniFiISPMetricPoint? {
        guard let selectedWANDate else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selectedWANDate)) < abs($1.date.timeIntervalSince(selectedWANDate)) }
    }

    private func nearestWANDate(to date: Date, in points: [UniFiISPMetricPoint]) -> Date? {
        points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }?.date
    }

    private func updateWANSelection(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy, points: [UniFiISPMetricPoint]) {
        guard let plotFrame = proxy.plotFrame else { return }
        let plotRect = geometry[plotFrame]
        let clampedX = min(max(location.x, plotRect.minX), plotRect.maxX)
        let relativeX = clampedX - plotRect.minX
        guard let date = proxy.value(atX: relativeX, as: Date.self) else { return }
        let snapped = nearestWANDate(to: date, in: points)
        guard snapped != selectedWANDate else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            selectedWANDate = snapped
        }
    }

    private func topologyChildren(for gateway: UniFiDevice?, in devices: [UniFiDevice]) -> [UniFiDevice] {
        let children = devices
            .filter { device in
                guard device.id != gateway?.id else { return false }
                if let gateway {
                    if device.uplinkDeviceName == gateway.displayName || device.uplinkDeviceName == gateway.name || device.uplinkDeviceName == gateway.model {
                        return true
                    }
                    if UniFiDeviceClassifier.isSwitch(device) || UniFiDeviceClassifier.isAP(device) {
                        return true
                    }
                }
                return !UniFiDeviceClassifier.isGateway(device)
            }
            .sorted { lhs, rhs in
                (lhs.liveTrafficBytesPerSecond ?? 0) > (rhs.liveTrafficBytesPerSecond ?? 0)
            }
        return Array(children.prefix(4))
    }

    private func topologyNode(_ device: UniFiDevice, emphasis: Bool = false) -> some View {
        VStack(spacing: AppTheme.tileSpacing) {
            UniFiDeviceGlyph(
                device: device,
                size: emphasis ? 24 : 18,
                compact: !emphasis,
                boxSize: emphasis ? 72 : 48
            )

            VStack(spacing: 2) {
                Text(device.displayName)
                    .font(emphasis ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                Text(device.model ?? device.kindLabel)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func topologyLinkRow(_ device: UniFiDevice) -> some View {
        let uplink = device.ports.first(where: { $0.isUplink == true })
        let uplinkSpeed = device.uplink?.speedMbps ?? uplink?.speedMbps

        return PanelRow(title: device.displayName, detail: joined([uplink?.displayName, formatLinkSpeed(uplinkSpeed)])) {
            UniFiDeviceGlyph(device: device, size: 18, compact: true)
        } trailing: {
            if let traffic = device.liveTrafficBytesPerSecond {
                rateLabel(traffic)
            }
        }
    }

    private func averageInt(_ values: [Double]) -> Int? {
        guard !values.isEmpty else { return nil }
        return Int((values.reduce(0, +) / Double(values.count)).rounded())
    }

    private func qualityTint(for value: Int?) -> Color {
        guard let value else { return AppTheme.textMuted }
        switch value {
        case 90...: return AppTheme.running
        case 75..<90: return color
        case 60..<75: return AppTheme.warning
        default: return AppTheme.danger
        }
    }

    private func signalTint(for dbm: Int?) -> Color {
        guard let dbm else { return AppTheme.textMuted }
        switch dbm {
        case (-55)...: return AppTheme.running
        case (-67)..<(-55): return color
        case (-75)..<(-67): return AppTheme.warning
        default: return AppTheme.danger
        }
    }

    private func signalProgress(for dbm: Int?) -> Double? {
        guard let dbm else { return nil }
        let clamped = min(max(dbm, -90), -40)
        return Double(clamped + 90) / 50.0
    }

    // MARK: - Fetch

    private func fetchDashboard(forceLoading: Bool = true) async {
        guard !isPreview else { return }
        guard !isFetchingDashboard else { return }
        guard let client = await servicesStore.unifiClient(instanceId: selectedInstanceId) else {
            if forceLoading || data == nil {
                state = .error(.notConfigured)
            }
            return
        }
        isFetchingDashboard = true
        defer { isFetchingDashboard = false }

        if forceLoading || data == nil {
            state = .loading
        }
        do {
            let fresh = try await client.getDashboard()
            if let selectedSiteId, !fresh.sites.contains(where: { $0.siteId == selectedSiteId }) {
                self.selectedSiteId = nil
            }
            data = fresh
            state = .loaded(())
        } catch let apiError as APIError {
            if forceLoading || data == nil {
                state = .error(apiError)
            }
        } catch {
            if forceLoading || data == nil {
                state = .error(.networkError(error))
            }
        }
    }
}

private extension Double {
    var nilIfZero: Double? {
        self > 0 ? self : nil
    }
}

// MARK: - Mock data for preview

extension UniFiDashboardData {
    static func demo(mode: UniFiAuthMode) -> UniFiDashboardData {
        let decoder = JSONDecoder()

        let sitesJSON = """
        [
          {"siteId":"casa","hostId":"host1","meta":{"desc":"Casa","timezone":"Europe/Rome"},"statistics":{"counts":{"wifiClient":29,"wiredClient":12,"guestClient":1,"totalDevice":8,"offlineDevice":1,"pendingUpdateDevice":2,"criticalNotification":0},"gateway":{"shortname":"UDM-Pro"},"ispInfo":{"name":"Fastweb"},"percentages":{"wanUptime":99.97}}},
          {"siteId":"studio","hostId":"host2","meta":{"desc":"Studio","timezone":"Europe/Rome"},"statistics":{"counts":{"wifiClient":11,"wiredClient":6,"guestClient":0,"totalDevice":5,"offlineDevice":0,"pendingUpdateDevice":1,"criticalNotification":1},"gateway":{"shortname":"UXG-Max"},"ispInfo":{"name":"TIM Business"},"percentages":{"wanUptime":100.0}}}
        ]
        """
        let sites = try! decoder.decode([UniFiSite].self, from: Data(sitesJSON.utf8))

        let devicesJSON = """
        [
          {"id":"d1","siteId":"casa","updateAvailable":false,"uidb":{"_id":"d1","name":"UDM-Pro","model":"UDM-Pro","type":"udm","ip":"192.168.1.1","mac":"78:45:58:aa:bb:01","state":"online","firmwareVersion":"3.2.12","site_id":"casa","serial":"UDM0001","num_sta":42,"rx_bytes-r":5242880,"tx_bytes-r":1441792,"cpu":21,"mem":48,"temperature":53,"uplink":{"name":"ISP WAN","speed":2500,"full_duplex":true,"rx_bytes-r":5242880,"tx_bytes-r":1441792},"port_table":[{"port_idx":1,"name":"WAN","up":true,"speed":2500,"is_uplink":true,"rx_bytes-r":5242880,"tx_bytes-r":1441792},{"port_idx":9,"name":"Port 9","up":true,"speed":1000,"rx_bytes-r":262144,"tx_bytes-r":131072},{"port_idx":10,"name":"Port 10","up":true,"speed":1000,"rx_bytes-r":131072,"tx_bytes-r":65536}]}},
          {"id":"d2","siteId":"casa","uidb":{"_id":"d2","name":"USW-24-PoE","model":"USW-24-PoE","type":"usw","ip":"192.168.1.2","mac":"78:45:58:aa:bb:02","state":"online","firmwareVersion":"6.6.61","site_id":"casa","serial":"USW0002","rx_bytes-r":1572864,"tx_bytes-r":786432,"port_table":[{"port_idx":1,"name":"Uplink","up":true,"speed":1000,"is_uplink":true,"rx_bytes-r":1572864,"tx_bytes-r":786432},{"port_idx":5,"name":"PoE Cam","up":true,"speed":1000,"poe_power":6.4,"poe_enable":true,"rx_bytes-r":196608,"tx_bytes-r":98304},{"port_idx":7,"name":"NAS","up":true,"speed":1000,"rx_bytes-r":786432,"tx_bytes-r":655360}]}}
          ,
          {"id":"d3","siteId":"casa","updateAvailable":true,"uidb":{"_id":"d3","name":"UAP Soggiorno","model":"UAP-AC-Pro","type":"uap","ip":"192.168.1.3","mac":"78:45:58:aa:bb:03","state":"online","firmwareVersion":"6.6.55","site_id":"casa","serial":"UAP0003","num_sta":19,"rx_bytes-r":786432,"tx_bytes-r":655360,"temperature":47,"radio_table":[{"radio":"5G","channel":44,"channel_width":80,"num_sta":14,"satisfaction":96},{"radio":"2G","channel":1,"channel_width":20,"num_sta":5,"satisfaction":91}]}},
          {"id":"d4","siteId":"casa","updateAvailable":true,"uidb":{"_id":"d4","name":"UAP Studio","model":"U7-Pro","type":"uap","ip":"192.168.1.4","mac":"78:45:58:aa:bb:04","state":"online","firmwareVersion":"7.0.10","site_id":"casa","serial":"UAP0004","num_sta":12,"rx_bytes-r":917504,"tx_bytes-r":524288}},
          {"id":"d5","siteId":"casa","uidb":{"_id":"d5","name":"USW-Flex Mini","model":"USW-Flex-Mini","type":"usw","ip":"192.168.1.6","mac":"78:45:58:aa:bb:06","state":"online","firmwareVersion":"6.6.61","site_id":"casa","serial":"USW0005","port_table":[{"port_idx":1,"name":"Uplink","up":true,"speed":1000,"is_uplink":true},{"port_idx":2,"name":"TV","up":true,"speed":1000,"rx_bytes-r":32768,"tx_bytes-r":16384}]}},
          {"id":"d6","siteId":"casa","uidb":{"_id":"d6","name":"UAP Cantina","model":"UAP-AC-Lite","type":"uap","ip":"192.168.1.7","mac":"78:45:58:aa:bb:07","state":"offline","firmwareVersion":"6.5.28","site_id":"casa","serial":"UAP0006"}},
          {"id":"d7","siteId":"studio","uidb":{"_id":"d7","name":"UXG-Max","model":"UXG-Max","type":"gateway","ip":"10.1.0.1","mac":"78:45:58:aa:bb:11","state":"online","firmwareVersion":"4.1.3","site_id":"studio","serial":"UXG0007","rx_bytes-r":1048576,"tx_bytes-r":524288,"cpu":17,"mem":39,"temperature":49,"uplink":{"name":"Fiber WAN","speed":1000,"full_duplex":true,"rx_bytes-r":1048576,"tx_bytes-r":524288},"port_table":[{"port_idx":1,"name":"WAN","up":true,"speed":1000,"is_uplink":true,"rx_bytes-r":1048576,"tx_bytes-r":524288},{"port_idx":2,"name":"LAN","up":true,"speed":2500,"rx_bytes-r":524288,"tx_bytes-r":262144}]}},
          {"id":"d8","siteId":"studio","uidb":{"_id":"d8","name":"USW-Lite-16-PoE","model":"USW-Lite-16-PoE","type":"usw","ip":"10.1.0.2","mac":"78:45:58:aa:bb:12","state":"online","firmwareVersion":"6.6.61","site_id":"studio","serial":"USW0008","port_table":[{"port_idx":1,"name":"Uplink","up":true,"speed":1000,"is_uplink":true},{"port_idx":3,"name":"Door Access","up":true,"speed":1000,"poe_power":4.2,"poe_enable":true},{"port_idx":4,"name":"Camera","up":true,"speed":1000,"poe_power":7.8,"poe_enable":true,"rx_bytes-r":131072,"tx_bytes-r":65536}]}},
          {"id":"d9","siteId":"studio","uidb":{"_id":"d9","name":"U7 Wall Studio","model":"U7-Wall","type":"uap","ip":"10.1.0.3","mac":"78:45:58:aa:bb:13","state":"online","firmwareVersion":"7.0.10","site_id":"studio","serial":"UAP0009","num_sta":6,"rx_bytes-r":393216,"tx_bytes-r":327680}}
        ]
        """
        let devices = try! decoder.decode([UniFiDevice].self, from: Data(devicesJSON.utf8))

        let host = UniFiHost(
            id: "host1", hardwareId: "udm-pro-001", type: "udm-pro",
            ipAddress: "192.168.1.1", owner: true, isBlocked: nil,
            reportedState: UniFiReportedState(name: "UDM-Pro Casa", hostname: "udm-pro-casa",
                                              state: "connected", version: "3.2.12", firmwareVersion: nil)
        )
        let studioHost = UniFiHost(
            id: "host2", hardwareId: "uxg-max-002", type: "uxg-max",
            ipAddress: "10.1.0.1", owner: true, isBlocked: nil,
            reportedState: UniFiReportedState(name: "UXG Max Studio", hostname: "uxg-max-studio",
                                              state: "connected", version: "4.1.3", firmwareVersion: nil)
        )

        let isoFmt = ISO8601DateFormatter()
        let now = Date()
        let casaPoints: [UniFiISPMetricPoint] = (0..<96).map { i in
            let date = Calendar.current.date(byAdding: .minute, value: -(96 - i) * 15, to: now)!
            let spike = i % 23 == 0
            return UniFiISPMetricPoint(
                metricTime: isoFmt.string(from: date),
                data: UniFiISPMetricData(wan: UniFiWANMetric(
                    avgLatency: spike ? Double.random(in: 42...68) : Double.random(in: 8...18),
                    maxLatency: spike ? 80 : 24,
                    packetLoss: spike ? 1.2 : 0.0,
                    uptime: 99.97, downtime: 0.03,
                    downloadKbps: Double.random(in: 200000...270000),
                    uploadKbps: Double.random(in: 85000...130000),
                    ispName: "Fastweb"
                ))
            )
        }
        let studioPoints: [UniFiISPMetricPoint] = (0..<96).map { i in
            let date = Calendar.current.date(byAdding: .minute, value: -(96 - i) * 15, to: now)!
            let spike = i % 31 == 0
            return UniFiISPMetricPoint(
                metricTime: isoFmt.string(from: date),
                data: UniFiISPMetricData(wan: UniFiWANMetric(
                    avgLatency: spike ? Double.random(in: 25...40) : Double.random(in: 6...12),
                    maxLatency: spike ? 52 : 18,
                    packetLoss: spike ? 0.4 : 0.0,
                    uptime: 100.0, downtime: 0,
                    downloadKbps: Double.random(in: 85000...140000),
                    uploadKbps: Double.random(in: 40000...65000),
                    ispName: "TIM Business"
                ))
            )
        }
        let ispMetrics = [
            UniFiISPMetricSeries(metricType: "isp", periods: casaPoints, hostId: "host1", siteId: "casa"),
            UniFiISPMetricSeries(metricType: "isp", periods: studioPoints, hostId: "host2", siteId: "studio")
        ]

        if mode == .siteManager {
            return UniFiDashboardData(
                mode: .siteManager,
                hosts: [host, studioHost],
                sites: sites,
                devices: devices,
                clients: [],
                ispMetrics: ispMetrics,
                networks: []
            )
        }

        let clientsJSON = """
        [
          {"id":"c1","name":"MacBook Pro Andrea","siteId":"casa","ipAddress":"192.168.1.101","macAddress":"a4:83:e7:01:02:03","type":"WIRELESS","networkName":"LAN","rxBytes":3254512640,"txBytes":982345678,"ap_name":"UAP Soggiorno","signal":-53,"experience":98,"rx_bytes-r":65536,"tx_bytes-r":131072},
          {"id":"c2","name":"iPhone Andrea","siteId":"casa","ipAddress":"192.168.1.102","macAddress":"a4:83:e7:04:05:06","type":"WIRELESS","networkName":"LAN","rxBytes":445123456,"txBytes":123456789,"ap_name":"UAP Studio","signal":-61,"experience":95,"rx_bytes-r":32768,"tx_bytes-r":49152},
          {"id":"c3","name":"iPad Pro","siteId":"casa","ipAddress":"192.168.1.103","macAddress":"a4:83:e7:07:08:09","type":"WIRELESS","networkName":"LAN","rxBytes":234567890,"txBytes":45678901,"ap_name":"UAP Studio","signal":-58,"experience":94},
          {"id":"c4","name":"TV Samsung","siteId":"casa","ipAddress":"192.168.1.104","macAddress":"dc:a6:32:10:11:12","type":"WIRED","networkName":"LAN","rxBytes":8765432100,"txBytes":123456},
          {"id":"c5","name":"NAS Synology DS923+","siteId":"casa","ipAddress":"192.168.1.105","macAddress":"00:11:32:13:14:15","type":"WIRED","networkName":"LAN","rxBytes":15234567890,"txBytes":9876543210,"rx_bytes-r":524288,"tx_bytes-r":458752},
          {"id":"c6","name":"Door Controller","siteId":"studio","ipAddress":"10.1.0.20","macAddress":"b8:27:eb:16:17:18","type":"WIRED","networkName":"Office","rxBytes":987654321,"txBytes":456789012},
          {"id":"c7","name":"Meeting Room Display","siteId":"studio","ipAddress":"10.1.0.21","macAddress":"cc:dd:ee:19:20:21","type":"WIRELESS","networkName":"Office","rxBytes":12345678,"txBytes":3456789,"ap_name":"U7 Wall Studio","signal":-47,"experience":99,"rx_bytes-r":16384,"tx_bytes-r":8192},
          {"id":"c8","name":"Studio iPhone","siteId":"studio","ipAddress":"10.1.0.22","macAddress":"18:b4:30:22:23:24","type":"WIRELESS","networkName":"Office","rxBytes":5678901,"txBytes":2345678,"ap_name":"U7 Wall Studio","signal":-55,"experience":96},
          {"id":"c9","name":"iPhone Marco","siteId":"casa","ipAddress":"192.168.100.1","macAddress":"ff:ee:dd:25:26:27","type":"WIRELESS","networkName":"Guest","rxBytes":45678901,"txBytes":12345678,"access":{"type":"GUEST","authorized":false},"ap_name":"UAP Soggiorno","signal":-67,"experience":88}
        ]
        """
        let clients = try! decoder.decode([UniFiClient].self, from: Data(clientsJSON.utf8))

        let casaNetworksJSON = """
        [
          {"_id":"n1","name":"LAN","purpose":"corporate","ip_subnet":"192.168.1.0/24","dhcpdEnabled":true},
          {"_id":"n2","name":"IoT","purpose":"corporate","vlan_id":10,"ip_subnet":"10.0.10.0/24","dhcpdEnabled":true},
          {"_id":"n3","name":"Ospiti","purpose":"guest","vlan_id":100,"ip_subnet":"192.168.100.0/24","dhcpdEnabled":true}
        ]
        """
        let studioNetworksJSON = """
        [
          {"_id":"n4","name":"Office","purpose":"corporate","ip_subnet":"10.1.0.0/24","dhcpdEnabled":true},
          {"_id":"n5","name":"Devices","purpose":"corporate","vlan_id":20,"ip_subnet":"10.1.20.0/24","dhcpdEnabled":true}
        ]
        """
        let casaNetworks = try! decoder.decode([UniFiNetwork].self, from: Data(casaNetworksJSON.utf8)).map { $0.withSiteId("casa") }
        let studioNetworks = try! decoder.decode([UniFiNetwork].self, from: Data(studioNetworksJSON.utf8)).map { $0.withSiteId("studio") }
        let networks = casaNetworks + studioNetworks

        return UniFiDashboardData(
            mode: .localNetwork,
            hosts: [],
            sites: sites,
            devices: devices,
            clients: clients,
            ispMetrics: [],
            networks: networks
        )
    }
}

// MARK: - Preview

#Preview("UniFi – Site Manager") {
    NavigationStack {
        UniFiDashboard(instanceId: UUID(), _previewData: .demo(mode: .siteManager))
    }
    .environment(Localizer(language: .en))
    .environment(ServicesStore())
}

#Preview("UniFi – Local Network") {
    NavigationStack {
        UniFiDashboard(instanceId: UUID(), _previewData: .demo(mode: .localNetwork))
    }
    .environment(Localizer(language: .en))
    .environment(ServicesStore())
}
