import SwiftUI

struct ProxmoxBackupJobsView: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var jobs: [ProxmoxBackupJob] = []
    @State private var state: LoadableState<Void> = .idle
    @State private var triggeringJobId: String?
    @State private var triggerError: String?

    private let proxmoxColor = ServiceType.proxmox.colors.primary

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .proxmox,
            instanceId: instanceId,
            state: state,
            onRefresh: fetchData
        ) {
            summarySection

            jobsSection
        }
        .navigationTitle(localizer.t.proxmoxBackupJobs)
        .navigationBarTitleDisplayMode(.inline)
        .alert(localizer.t.error, isPresented: .init(
            get: { triggerError != nil },
            set: { if !$0 { triggerError = nil } }
        )) {
            Button(localizer.t.done) { triggerError = nil }
        } message: {
            Text(triggerError ?? "")
        }
        .task { await fetchData() }
    }

    // MARK: - Summary

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.proxmoxOverview.sentenceCased())
                .sectionLabel()

            HStack(spacing: 10) {
                summaryCard(
                    icon: "clock.badge.checkmark.fill",
                    label: localizer.t.proxmoxTotalJobs,
                    value: "\(jobs.count)",
                    color: proxmoxColor
                )
                summaryCard(
                    icon: "checkmark.circle.fill",
                    label: localizer.t.proxmoxActive,
                    value: "\(jobs.filter { $0.isEnabled }.count)",
                    color: AppTheme.running
                )
                summaryCard(
                    icon: "pause.circle.fill",
                    label: localizer.t.proxmoxDisabled,
                    value: "\(jobs.filter { !$0.isEnabled }.count)",
                    color: AppTheme.textMuted
                )
            }
        }
    }

    private func summaryCard(icon: String, label: String, value: String, color: Color) -> some View {
        MetricTile(label: label, value: value, icon: icon, tint: color)
    }

    // MARK: - Jobs List

    private var jobsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localizer.t.proxmoxScheduledJobs)
                .sectionLabel()

            if jobs.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.title2)
                            .foregroundStyle(AppTheme.textMuted)
                        Text(localizer.t.proxmoxNoBackupJobs)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .padding(.vertical, 30)
                    Spacer()
                }
                .panelSurface()
            } else {
                ForEach(jobs) { job in
                    jobCard(job)
                }
            }
        }
    }

    private func jobCard(_ job: ProxmoxBackupJob) -> some View {
        HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(spacing: AppTheme.tileSpacing) {
                PanelRow(title: job.id, detail: job.schedule) {
                    IconTile(icon: job.isEnabled ? "clock.badge.checkmark" : "clock.badge.xmark", tint: job.isEnabled ? proxmoxColor : AppTheme.unknown)
                } trailing: {
                    if !job.isEnabled {
                        ToneBadge(tone: .unknown, label: localizer.t.proxmoxDisabled)
                    }
                    if let mode = job.mode {
                        Tag(mode.capitalized)
                    }
                }

                Button {
                    Task { await triggerJob(job) }
                } label: {
                    Group {
                        if triggeringJobId == job.id {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.body)
                                .foregroundStyle(proxmoxColor)
                        }
                    }
                    .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                    .contentShape(Rectangle())
                }
                .disabled(triggeringJobId != nil)
                .buttonStyle(.plain)
                .accessibilityLabel(localizer.t.actionStart)
            }

            VStack(spacing: 0) {
                if let storage = job.storage, !storage.isEmpty {
                    KeyValueRow(label: localizer.t.proxmoxStorage, value: storage)
                }
                if let compress = job.compress, !compress.isEmpty {
                    KeyValueRow(label: localizer.t.proxmoxCompress, value: compress.uppercased())
                }
                if let node = job.node, !node.isEmpty {
                    KeyValueRow(label: localizer.t.proxmoxNodes, value: node)
                }
                if job.backupAll {
                    KeyValueRow(label: localizer.t.proxmoxScope, value: localizer.t.proxmoxAllGuests)
                } else if let pool = job.pool, !pool.isEmpty {
                    KeyValueRow(label: localizer.t.proxmoxPool, value: pool)
                } else if !job.vmidList.isEmpty {
                    KeyValueRow(label: localizer.t.proxmoxVmidLabel + "s", value: job.vmidList.joined(separator: ", "))
                }
                if let mailto = job.mailto, !mailto.isEmpty {
                    KeyValueRow(label: localizer.t.proxmoxNotify, value: mailto)
                }
            }
        }
    }

    // MARK: - Data

    private func fetchData() async {
        state = .loading
        do {
            guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else {
                state = .error(.notConfigured)
                return
            }
            jobs = try await client.getBackupJobs()
            state = .loaded(())
        } catch let apiError as APIError {
            state = .error(apiError)
        } catch {
            state = .error(.custom(error.localizedDescription))
        }
    }

    // MARK: - Trigger Job

    private func triggerJob(_ job: ProxmoxBackupJob) async {
        triggeringJobId = job.id
        triggerError = nil
        do {
            guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else {
                triggerError = localizer.t.proxmoxClientNotConfigured
                triggeringJobId = nil
                return
            }
            var pending = try await client.triggerBackupJob(jobId: job.id)
            var failures: [String] = []
            while !pending.isEmpty {
                try await Task.sleep(for: .seconds(3))
                for index in pending.indices.reversed() {
                    let (id, task) = pending[index]
                    if let node = task.node {
                        do {
                            let status = try await client.getTaskStatus(node: node, upid: task.upid)
                            if status.isRunning { continue }
                            if !status.isOk { failures.append("Guest \(id): \(status.exitstatus ?? "Backup failed")") }
                        } catch {
                            failures.append("Guest \(id): \(error.localizedDescription)")
                        }
                    } else {
                        failures.append("Guest \(id): missing task node")
                    }
                    pending.remove(at: index)
                }
            }
            if !failures.isEmpty {
                triggerError = failures.joined(separator: "\n")
                triggeringJobId = nil
                HapticManager.error()
                return
            }
            HapticManager.success()
        } catch {
            triggerError = error.localizedDescription
            HapticManager.error()
        }
        triggeringJobId = nil
    }
}
