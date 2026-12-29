import SwiftUI

struct ProxmoxNetworkView: View {
    let instanceId: UUID
    let nodeName: String

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var networks: [ProxmoxNetwork] = []
    @State private var dns: ProxmoxDNS?
    @State private var state: LoadableState<Void> = .idle

    private let proxmoxColor = ServiceType.proxmox.colors.primary

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .proxmox,
            instanceId: instanceId,
            state: state,
            onRefresh: fetchData
        ) {
            // DNS section
            if let dns {
                dnsSection(dns)
            }

            // Interfaces
            interfacesSection
        }
        .navigationTitle("\(localizer.t.proxmoxNetwork) - \(nodeName)")
        .navigationBarTitleDisplayMode(.inline)
        .task { await fetchData() }
    }

    // MARK: - DNS Section

    private func dnsSection(_ dns: ProxmoxDNS) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.proxmoxDns)
                .sectionLabel()

            VStack(spacing: 0) {
                if let search = dns.search, !search.isEmpty {
                    infoRow(label: localizer.t.proxmoxSearchDomain, value: search)
                    Hairline().padding(.leading, 16)
                }
                if let dns1 = dns.dns1, !dns1.isEmpty {
                    infoRow(label: "\(localizer.t.proxmoxDns) 1", value: dns1)
                    if dns.dns2 != nil || dns.dns3 != nil {
                        Hairline().padding(.leading, 16)
                    }
                }
                if let dns2 = dns.dns2, !dns2.isEmpty {
                    infoRow(label: "\(localizer.t.proxmoxDns) 2", value: dns2)
                    if dns.dns3 != nil {
                        Hairline().padding(.leading, 16)
                    }
                }
                if let dns3 = dns.dns3, !dns3.isEmpty {
                    infoRow(label: "\(localizer.t.proxmoxDns) 3", value: dns3)
                }
            }
            .panelSurface()
        }
    }

    // MARK: - Interfaces Section

    private var interfacesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(localizer.t.proxmoxInterfaces) (\(networks.count))")
                .sectionLabel()

            if networks.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "network.slash")
                            .font(.title2)
                            .foregroundStyle(AppTheme.textMuted)
                        Text(localizer.t.proxmoxNoNetworkInterfaces)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .padding(.vertical, 30)
                    Spacer()
                }
                .panelSurface()
            } else {
                ForEach(sortedNetworks) { net in
                    interfaceCard(net)
                }
            }
        }
    }

    private var sortedNetworks: [ProxmoxNetwork] {
        networks.sorted { a, b in
            let typeOrder = ["bridge": 0, "bond": 1, "eth": 2, "vlan": 3]
            let aOrder = typeOrder[a.type ?? ""] ?? 4
            let bOrder = typeOrder[b.type ?? ""] ?? 4
            if aOrder != bOrder { return aOrder < bOrder }
            return a.iface < b.iface
        }
    }

    private func interfaceCard(_ net: ProxmoxNetwork) -> some View {
        HomelabPanel(spacing: AppTheme.innerPadding) {
            PanelRow(
                title: net.iface,
                detail: [net.type, net.method, net.isAutostart ? localizer.t.proxmoxAutostart : nil].compactMap { $0 }.joined(separator: " · ")
            ) {
                IconTile(icon: net.typeIcon, tint: net.isActive ? proxmoxColor : AppTheme.unknown)
            } trailing: {
                StatusMark(tone: net.isActive ? .ok : .unknown, label: net.isActive ? localizer.t.proxmoxActive : localizer.t.proxmoxInactive)
            }

            VStack(spacing: 0) {
                if let cidr = net.cidr, !cidr.isEmpty {
                    miniRow(label: localizer.t.proxmoxCidr, value: cidr)
                } else {
                    if let address = net.address, !address.isEmpty {
                        miniRow(label: localizer.t.proxmoxAddress, value: address)
                    }
                    if let netmask = net.netmask, !netmask.isEmpty {
                        miniRow(label: localizer.t.proxmoxNetmask, value: netmask)
                    }
                }
                if let gateway = net.gateway, !gateway.isEmpty {
                    miniRow(label: localizer.t.proxmoxGateway, value: gateway)
                }
                if let addr6 = net.address6, !addr6.isEmpty {
                    miniRow(label: localizer.t.proxmoxIpv6, value: net.cidr6 ?? addr6)
                    if let gw6 = net.gateway6, !gw6.isEmpty {
                        miniRow(label: localizer.t.proxmoxIpv6Gateway, value: gw6)
                    }
                }
                if let ports = net.bridge_ports, !ports.isEmpty {
                    miniRow(label: localizer.t.proxmoxBridgePorts, value: ports)
                }
                if let slaves = net.slaves, !slaves.isEmpty {
                    miniRow(label: localizer.t.proxmoxBondSlaves, value: slaves)
                }
                if let bondMode = net.bond_mode, !bondMode.isEmpty {
                    miniRow(label: localizer.t.proxmoxBondMode, value: bondMode)
                }
            }

            if let comment = net.comments, !comment.isEmpty {
                PanelNote(comment)
            }
        }
    }

    // MARK: - Helpers

    private func infoRow(label: String, value: String) -> some View {
        KeyValueRow(label: label, value: value)
            .padding(.horizontal, AppTheme.padding)
    }

    private func miniRow(label: String, value: String) -> some View {
        KeyValueRow(label: label, value: value, monospaced: true)
    }

    // MARK: - Data

    private func fetchData() async {
        state = .loading
        do {
            guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else {
                state = .error(.notConfigured)
                return
            }
            async let netsTask = client.getNetworks(node: nodeName)
            async let dnsTask = client.getNodeDNS(node: nodeName)
            networks = try await netsTask
            dns = try await dnsTask
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}
