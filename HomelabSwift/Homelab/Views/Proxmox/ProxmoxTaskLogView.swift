import SwiftUI

struct ProxmoxTaskLogView: View {
    let instanceId: UUID
    let nodeName: String
    let task: ProxmoxTask

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var logText: String = ""
    @State private var isLoading = true
    @State private var autoRefresh = true
    @State private var currentTaskStatus: ProxmoxTask?
    @State private var showAllLogs = false

    private let proxmoxColor = ServiceType.proxmox.colors.primary
    private let maxVisibleLines = 500
    private var displayTask: ProxmoxTask { currentTaskStatus ?? task }
    private var pollingTaskID: String { "\(task.upid)-\(autoRefresh)" }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    taskInfoCard
                    logOutputCard
                }
                .padding()
            }
        }
        .background(AppTheme.background)
        .navigationTitle(displayTask.type ?? localizer.t.proxmoxTaskLog)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if displayTask.isRunning {
                    Button {
                        autoRefresh.toggle()
                    } label: {
                        Image(systemName: autoRefresh ? "pause.circle.fill" : "play.circle.fill")
                            .foregroundStyle(proxmoxColor)
                    }
                }
            }
        }
        .task { await fetchLog() }
        .task(id: pollingTaskID) {
            // Track actual task status from API to avoid infinite polling
            if currentTaskStatus == nil {
                currentTaskStatus = task
            }
            guard autoRefresh && displayTask.isRunning else { return }
            while true {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { break }
                guard autoRefresh else { break }

                // Re-fetch task status from API to check if it actually completed
                if let currentStatus = currentTaskStatus,
                   let node = currentStatus.node,
                   let client = await servicesStore.proxmoxClient(instanceId: instanceId) {
                    do {
                        let freshStatus = try await client.getTaskStatus(node: node, upid: currentStatus.upid)
                        currentTaskStatus = freshStatus
                        await fetchLog()
                        guard freshStatus.isRunning else { break }
                    } catch {
                        break // Stop polling on error
                    }
                } else {
                    break
                }
            }
        }
    }

    // MARK: - Task Info Card

    private var taskInfoCard: some View {
        HomelabPanel(title: displayTask.type ?? localizer.t.proxmoxTaskLog, icon: "terminal", accent: ServiceType.proxmox.colors.primary, spacing: 0) {
            statusBadge
        } content: {
            Text(displayTask.upid)
                .font(.caption.monospaced())
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(2)
                .textSelection(.enabled)
                .padding(.bottom, AppTheme.tileSpacing)
            KeyValueRow(label: localizer.t.proxmoxNode, value: nodeName)
            KeyValueRow(label: localizer.t.proxmoxUser, value: displayTask.user ?? "—")
            KeyValueRow(label: localizer.t.proxmoxStartTime, value: displayTask.formattedStart)
            KeyValueRow(label: localizer.t.proxmoxDuration, value: displayTask.duration)
            if let exitstatus = displayTask.exitstatus, !displayTask.isRunning {
                KeyValueRow(label: localizer.t.proxmoxExitStatus, value: exitstatus)
            }
        }
    }

    private var statusBadge: some View {
        ToneBadge(tone: displayTask.isRunning ? .info : (displayTask.isOk ? .ok : .error), label: displayTask.isRunning ? localizer.t.proxmoxRunning : (displayTask.isOk ? localizer.t.proxmoxOk : localizer.t.error))
    }

    // MARK: - Log Output

    private var logOutputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(localizer.t.proxmoxLogOutput).sectionLabel()

                Spacer()

                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                }

                Button {
                    UIPasteboard.general.string = logText
                } label: {
                    Image(systemName: "doc.on.doc").font(.body).frame(width: AppTheme.minTarget, height: AppTheme.minTarget).accessibilityLabel(localizer.t.copy)
                }
            }

            ScrollView {
                if logText.isEmpty {
                    Text(localizer.t.proxmoxNoLogData)
                        .font(.caption.monospaced())
                        .foregroundStyle(AppTheme.textMuted)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    let allLines = logText.components(separatedBy: "\n")
                    let visibleLines = showAllLogs || allLines.count <= maxVisibleLines
                        ? allLines
                        : Array(allLines.prefix(maxVisibleLines))

                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(visibleLines.indices, id: \.self) { index in
                            colorizedLogLine(visibleLines[index])
                        }
                    }
                    .padding(14)

                    if !showAllLogs && allLines.count > maxVisibleLines {
                        Button {
                            withAnimation(AppTheme.motion) {
                                showAllLogs = true
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.down.circle")
                                    .font(.caption)
                                Text(String(format: localizer.t.proxmoxShowAllLogs, allLines.count - maxVisibleLines))
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(proxmoxColor)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(minHeight: 250)
            .panelSurface()
        }
    }

    private func colorizedLogLine(_ line: String) -> some View {
        let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = trimmedLine.lowercased()

        var lineColor: Color = AppTheme.text
        var prefixIcon: String? = nil

        if lowercased.contains("error") || lowercased.contains("failed") || lowercased.contains("fatal") || lowercased.contains("critical") {
            lineColor = AppTheme.danger
            prefixIcon = "xmark.circle.fill"
        } else if lowercased.contains("warning") || lowercased.contains("warn") || lowercased.contains("deprecated") {
            lineColor = AppTheme.warning
            prefixIcon = "exclamationmark.triangle.fill"
        } else if lowercased.contains("success") || lowercased.contains("completed") || lowercased.contains("finished") || lowercased.contains("ok") {
            lineColor = AppTheme.running
            prefixIcon = "checkmark.circle.fill"
        } else if lowercased.contains("start") || lowercased.contains("begin") {
            lineColor = AppTheme.info
            prefixIcon = "play.circle.fill"
        }

        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let icon = prefixIcon {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(lineColor)
                    .frame(width: 14)
            }
            Text(trimmedLine)
                .font(.caption.monospaced())
                .foregroundStyle(AppTheme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
    }

    // MARK: - Helper

    private func infoRow(label: String, value: String) -> some View {
        KeyValueRow(label: label, value: value)
            .padding(.horizontal, AppTheme.padding)
    }

    // MARK: - Data

    private func fetchLog() async {
        guard let client = await servicesStore.proxmoxClient(instanceId: instanceId) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let entries = try await client.getTaskLog(node: nodeName, upid: task.upid, limit: 500)
            logText = entries
                .sorted { $0.n < $1.n }
                .compactMap(\.t)
                .joined(separator: "\n")
        } catch {
            logText = "\(localizer.t.proxmoxFailedLoadLog): \(error.localizedDescription)"
        }
    }
}
