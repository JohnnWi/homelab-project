import SwiftUI

struct ProxmoxCephView: View {
    let instanceId: UUID
    let nodeName: String

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var cephStatus: ProxmoxCephStatus?
    @State private var cephPools: [ProxmoxCephPool] = []
    @State private var cephOSDs: [ProxmoxCephOSDNode] = []
    @State private var state: LoadableState<Void> = .idle

    private let proxmoxColor = ServiceType.proxmox.colors.primary

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .proxmox,
            instanceId: instanceId,
            state: state,
            onRefresh: fetchData
        ) {
            if let status = cephStatus {
                healthSection(status)
                clusterInfoSection(status)
                if !cephOSDs.isEmpty {
                    osdSection
                }

                if let pgmap = status.pgmap {
                    usageSection(pgmap)
                    performanceSection(pgmap)
                }

                if !cephPools.isEmpty {
                    poolsSection
                }
            }
        }
        .navigationTitle("\(localizer.t.proxmoxCeph) - \(nodeName)")
        .navigationBarTitleDisplayMode(.inline)
        .task { await fetchData() }
    }

    // MARK: - Health

    private func healthSection(_ status: ProxmoxCephStatus) -> some View {
        let health = status.health
        let tone: StatusTone = health?.isHealthy == true ? .ok : (health?.isWarning == true ? .warning : (health == nil ? .unknown : .error))
        let checks = health?.checks ?? [:]

        return HomelabPanel(title: localizer.t.proxmoxClusterHealth, icon: "checkmark.shield", accent: proxmoxColor, spacing: AppTheme.innerPadding) {
            ToneBadge(tone: tone, label: health?.status ?? localizer.t.proxmoxUnknown)
        } content: {
            VStack(spacing: 0) {
                if let monCount = status.monmap?.num_mons {
                    KeyValueRow(label: localizer.t.proxmoxMonsLabel, value: "\(monCount)")
                }
                if let osdmap = status.osdmap {
                    KeyValueRow(label: "\(localizer.t.proxmoxOsdLabel)s up", value: "\(osdmap.num_up_osds ?? 0)/\(osdmap.num_osds ?? 0)")
                }
                if let quorum = status.quorum_names, !quorum.isEmpty {
                    KeyValueRow(label: "Quorum", value: quorum.joined(separator: ", "))
                }
            }
            if status.osdmap?.full == true {
                Notice(tone: .error, text: localizer.t.proxmoxFull)
            }
            if status.osdmap?.nearfull == true {
                Notice(tone: .warning, text: localizer.t.proxmoxNearFull)
            }
            if !checks.isEmpty {
                Hairline()
                PanelRows(checks.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending })) { key in
                    if let check = checks[key] {
                        PanelRow(title: key, detail: check.summary?.message, detailLines: 4) {
                            StatusDot(tone: check.severity == "HEALTH_WARN" ? .warning : .error, label: check.severity ?? key)
                        } trailing: {
                            EmptyView()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Cluster Info

    private func clusterInfoSection(_ status: ProxmoxCephStatus) -> some View {
        HomelabPanel(title: localizer.t.proxmoxClusterInfo, icon: "square.stack.3d.up", accent: proxmoxColor, spacing: 0) {
            KeyValueRow(label: localizer.t.proxmoxMon, value: "\(status.monmap?.num_mons ?? 0)")
            KeyValueRow(label: localizer.t.proxmoxOsd, value: "\(status.osdmap?.num_up_osds ?? 0)/\(status.osdmap?.num_osds ?? 0)")
            KeyValueRow(label: localizer.t.proxmoxPlacementGroup, value: "\(status.pgmap?.num_pgs ?? 0)")
        }
    }

    // MARK: - Usage

    private var osdSection: some View {
        HomelabPanel(title: "\(localizer.t.proxmoxOsdLabel)s", icon: "internaldrive", accent: proxmoxColor) {
            HeaderCount(value: cephOSDs.count)
        } content: {
            PanelRows(cephOSDs.filter { $0.type == "osd" }.sorted { $0.osdId < $1.osdId }) { osd in
                PanelRow(
                    title: osd.name ?? "osd.\(osd.osdId)",
                    detail: [
                        osd.crush_weight.map { "\(localizer.t.proxmoxCrushWeight) \(String(format: "%.2f", $0))" },
                        osd.reweight.map { "\(localizer.t.proxmoxReweight) \(String(format: "%.2f", $0))" }
                    ].compactMap { $0 }.joined(separator: " · ")
                ) {
                    StatusMark(
                        tone: osd.status == "up" ? .ok : (osd.status == nil ? .unknown : .error),
                        label: (osd.status ?? localizer.t.proxmoxUnknown).capitalized
                    )
                }
            }
        }
    }

    private func usageSection(_ pgmap: ProxmoxCephPGMap) -> some View {
        let total = pgmap.bytes_total ?? 0
        let used = pgmap.bytes_used ?? 0
        let avail = pgmap.bytes_avail ?? 0

        return HomelabPanel(title: localizer.t.proxmoxStorageUsage, icon: "externaldrive", accent: proxmoxColor, spacing: AppTheme.innerPadding) {
            CapacityFigures(
                used: Formatters.formatBytes(Double(used)),
                total: Formatters.formatBytes(Double(total)),
                percent: total > 0 ? Double(used) / Double(total) * 100 : nil,
                accent: proxmoxColor
            )
            KeyValueRow(label: localizer.t.proxmoxAvailable, value: Formatters.formatBytes(Double(avail)))
        }
    }

    // MARK: - Performance

    private func performanceSection(_ pgmap: ProxmoxCephPGMap) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            Text(localizer.t.proxmoxPerformance).sectionLabel()
            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                perfCard(label: localizer.t.proxmoxRead, value: Formatters.formatBytes(Double(pgmap.read_bytes_sec ?? 0)) + "/s", icon: "arrow.down")
                perfCard(label: localizer.t.proxmoxWrite, value: Formatters.formatBytes(Double(pgmap.write_bytes_sec ?? 0)) + "/s", icon: "arrow.up")
                perfCard(label: localizer.t.proxmoxReadIops, value: "\(pgmap.read_op_per_sec ?? 0)", icon: "arrow.down.right")
                perfCard(label: localizer.t.proxmoxWriteIops, value: "\(pgmap.write_op_per_sec ?? 0)", icon: "arrow.up.right")
            }
        }
    }

    // MARK: - Pools

    private var poolsSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.gridSpacing) {
            Text("\(localizer.t.proxmoxPools) (\(cephPools.count))").sectionLabel()
            ForEach(cephPools) { pool in
                HomelabPanel(title: pool.pool_name ?? "\(localizer.t.proxmoxPool) \(pool.pool ?? 0)", icon: "tray.2", accent: proxmoxColor, spacing: 4) {
                    if let type = pool.type {
                        Tag(type)
                    }
                } content: {
                    if let percent = pool.percent_used {
                        MeterRow(label: localizer.t.proxmoxStorageUsage, percent: percent * 100, detail: pool.bytes_used.map { Formatters.formatBytes(Double($0)) }, accent: proxmoxColor, capacity: true)
                    } else if let bytesUsed = pool.bytes_used {
                        KeyValueRow(label: localizer.t.detailUsed.capitalized, value: Formatters.formatBytes(Double(bytesUsed)))
                    }
                    KeyValueRow(label: localizer.t.proxmoxSizeLabel, value: "\(pool.size ?? 0)")
                    KeyValueRow(label: "\(localizer.t.proxmoxPgLabel)s", value: "\(pool.pg_num ?? 0)")
                    if let crushRule = pool.crush_rule_name {
                        KeyValueRow(label: localizer.t.proxmoxCrushRule, value: crushRule)
                    }
                }
            }
        }
    }

    // MARK: - Helper Views

    private func perfCard(label: String, value: String, icon: String) -> some View {
        MetricTile(label: label, value: value, icon: icon, tint: proxmoxColor)
    }

    // MARK: - Data

    private func fetchData() async {
        state = .loading
        do {
            guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else {
                state = .error(.notConfigured)
                return
            }
            cephStatus = try await client.getCephStatus(node: nodeName)
            cephPools = (try? await client.getCephPools(node: nodeName)) ?? []
            cephOSDs = (try? await client.getCephOSDs(node: nodeName).nodes) ?? []
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}
