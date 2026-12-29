import SwiftUI

struct ProxmoxHAView: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var resources: [ProxmoxHAResource] = []
    @State private var groups: [ProxmoxHAGroup] = []
    @State private var replicationJobs: [ProxmoxReplicationJob] = []
    @State private var state: LoadableState<Void> = .idle

    private let proxmoxColor = ServiceType.proxmox.colors.primary

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .proxmox,
            instanceId: instanceId,
            state: state,
            onRefresh: fetchData
        ) {
            summarySection

            if !resources.isEmpty {
                resourcesSection
            }

            if !groups.isEmpty {
                groupsSection
            }

            if !replicationJobs.isEmpty {
                replicationSection
            }
        }
        .navigationTitle(localizer.t.proxmoxHaReplication)
        .navigationBarTitleDisplayMode(.inline)
        .task { await fetchData() }
    }

    // MARK: - Summary

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.proxmoxOverview.sentenceCased())
                .sectionLabel()

            HStack(spacing: 10) {
                summaryCard(icon: "shield.lefthalf.filled", label: localizer.t.proxmoxHaResources, value: "\(resources.count)", color: proxmoxColor)
                summaryCard(icon: "person.3.fill", label: localizer.t.proxmoxHaGroups, value: "\(groups.count)", color: AppTheme.info)
                summaryCard(icon: "arrow.triangle.2.circlepath", label: localizer.t.proxmoxReplicationJobs, value: "\(replicationJobs.count)", color: AppTheme.violet)
            }
        }
    }

    private func summaryCard(icon: String, label: String, value: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
            Text(value)
                .font(.title2.weight(.semibold).monospacedDigit())
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .panelSurface()
    }

    // MARK: - HA Resources

    private var resourcesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(localizer.t.proxmoxHaResources) (\(resources.count))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)

            VStack(spacing: 0) {
                ForEach(resources) { res in
                    HStack(spacing: 10) {
                        IconTile(icon: res.resourceType == "vm" ? "desktopcomputer" : "shippingbox.fill", tint: proxmoxColor, size: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(res.sid)
                                    .font(.subheadline.weight(.semibold))
                                if let group = res.group, !group.isEmpty {
                                    Tag(group, color: proxmoxColor)
                                }
                            }
                            HStack(spacing: 6) {
                                if let state = res.state {
                                    Text(state)
                                        .font(.caption2)
                                        .foregroundStyle(state == "started" ? AppTheme.running : AppTheme.textMuted)
                                }
                                if let status = res.status, !status.isEmpty {
                                    Text("· \(status)")
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            if let maxRestart = res.max_restart {
                                Text("↻ \(maxRestart)")
                                    .font(.caption2.weight(.medium).monospaced())
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                            if let maxRelocate = res.max_relocate {
                                Text("⇄ \(maxRelocate)")
                                    .font(.caption2.weight(.medium).monospaced())
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    if res.id != resources.last?.id {
                        Divider().padding(.leading, 50)
                    }
                }
            }
            .panelSurface()
        }
    }

    // MARK: - HA Groups

    private var groupsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(localizer.t.proxmoxHaGroups) (\(groups.count))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)

            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "person.3.fill")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.info)
                        Text(group.group)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if group.restricted == 1 {
                            ToneBadge(tone: .warning, label: localizer.t.proxmoxRestricted)
                        }
                    }

                    if !group.nodeList.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "server.rack")
                                .font(.caption2)
                                .foregroundStyle(AppTheme.textMuted)
                            Text(group.nodeList.joined(separator: ", "))
                                .font(.caption2)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }

                    if let comment = group.comment, !comment.isEmpty {
                        Text(comment)
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                    }

                    HStack(spacing: 12) {
                        if group.nofailback == 1 {
                            Label(localizer.t.proxmoxNoFailback, systemImage: "arrow.uturn.backward.circle")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }
                }
                .padding(AppTheme.innerPadding)
                .panelSurface()
            }
        }
    }

    // MARK: - Replication

    private var replicationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(localizer.t.proxmoxReplicationJobs) (\(replicationJobs.count))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textMuted)

            VStack(spacing: 0) {
                ForEach(replicationJobs) { job in
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.caption)
                            .foregroundStyle(job.isEnabled ? AppTheme.violet : AppTheme.textMuted)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(job.id)
                                    .font(.subheadline.weight(.semibold))
                                if !job.isEnabled {
                                    ToneBadge(tone: .error, label: localizer.t.proxmoxDisabled)
                                }
                            }
                            HStack(spacing: 4) {
                                if let source = job.source {
                                    Text(source)
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                Image(systemName: "arrow.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppTheme.textMuted)
                                if let target = job.target {
                                    Text(target)
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                            if let schedule = job.schedule {
                                Text(schedule)
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                        }

                        Spacer()

                        if let error = job.error, !error.isEmpty {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(AppTheme.danger)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    if job.id != replicationJobs.last?.id {
                        Divider().padding(.leading, 30)
                    }
                }
            }
            .panelSurface()
        }
    }

    // MARK: - Data

    private func fetchData() async {
        state = .loading
        guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else {
            state = .error(.notConfigured)
            return
        }

        do {
            resources = try await client.getHAResources()
            groups = try await client.getHAGroups()
            replicationJobs = try await client.getReplicationJobs()
            state = .loaded(())
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }
}
