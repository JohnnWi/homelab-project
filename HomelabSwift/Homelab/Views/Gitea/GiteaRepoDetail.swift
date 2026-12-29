import SwiftUI

// Maps to app/gitea/[repoId].tsx — 4-tab repo detail (files, commits, issues, branches)

private let giteaColor = ServiceType.gitea.colors.primary

struct GiteaRepoDetail: View {
    let instanceId: UUID
    let owner: String
    let repoName: String
    var initialPath: String = ""
    var isFile: Bool = false
    var initialBranch: String? = nil

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer

    @State private var repo: GiteaRepo?
    @State private var activeTab: TabType = .files
    @State private var selectedBranch: String?
    @State private var showBranchSheet = false

    // Files state
    @State private var files: [GiteaFileContent] = []
    @State private var viewingFile: GiteaFileContent?
    @State private var readme: GiteaFileContent?
    @State private var viewMode: ViewMode = .preview

    // Other tabs state
    @State private var commits: [GiteaCommit] = []
    @State private var issues: [GiteaIssue] = []
    @State private var branches: [GiteaBranch] = []

    // Loading & Errors
    @State private var isLoadingRepo = true
    @State private var isLoadingContent = false
    @State private var filesError: String?
    @State private var fetchError: String?
    @State private var showFetchError = false

    private var effectiveBranch: String {
        selectedBranch ?? repo?.default_branch ?? "main"
    }

    private enum TabType: String, CaseIterable {
        case files, commits, issues, branches
    }

    private enum ViewMode {
        case preview, code
    }

    var body: some View {
        Group {
            if isFile {
                VStack(spacing: AppTheme.gridSpacing) {
                    if let file = viewingFile {
                        fileViewer(file)
                    } else if isLoadingContent {
                        SkeletonPanel(rows: 6)
                        Spacer(minLength: 0)
                    } else {
                        StateMessage(icon: "doc.text", title: localizer.t.noData)
                        Spacer(minLength: 0)
                    }
                }
                .padding(AppTheme.padding)
            } else if !initialPath.isEmpty {
                ScrollView {
                    LazyVStack(spacing: AppTheme.gridSpacing) {
                        fileBrowser
                    }
                    .padding(AppTheme.padding)
                }
                .refreshable { await fetchFiles() }
            } else {
                ScrollView {
                    LazyVStack(spacing: AppTheme.gridSpacing) {
                        if let repo {
                            repoHeader(repo)
                        }

                        tabBar

                        tabContent
                    }
                    .padding(AppTheme.padding)
                }
                .refreshable { await refreshCurrentTab() }
            }
        }

        .servicePageBackground(giteaColor)
        .navigationTitle(isFile ? (initialPath.components(separatedBy: "/").last ?? initialPath) : (!initialPath.isEmpty ? initialPath : repoName))
        .navigationBarTitleDisplayMode(isFile || !initialPath.isEmpty ? .inline : .large)
        .task { await initializeView() }
        .onChange(of: activeTab) { _, newTab in
            Task { await fetchTabContent(newTab) }
        }
        .sheet(isPresented: $showBranchSheet) {
            branchSelectorSheet
        }
        .alert(localizer.t.error, isPresented: $showFetchError) {
            Button(localizer.t.confirm, role: .cancel) { }
        } message: {
            Text(fetchError ?? localizer.t.errorUnknown)
        }
    }

    // MARK: - Repo Header

    private func repoHeader(_ repo: GiteaRepo) -> some View {
        HomelabPanel(spacing: AppTheme.innerPadding) {
            HStack(spacing: AppTheme.innerPadding) {
                IconTile(icon: repo.isPrivate ? "lock" : "folder", tint: giteaColor, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(repo.full_name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(2)
                    Text(Formatters.formatBytes(Double(repo.size * 1024)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let description = repo.description, !description.isEmpty {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(3)
            }

            HStack(spacing: AppTheme.padding) {
                figure("star", "\(repo.stars_count)", localizer.t.giteaStars)
                figure("arrow.triangle.branch", "\(branches.count)", localizer.t.giteaBranches)
                figure("circle.dotted", "\(repo.open_issues_count)", localizer.t.giteaIssues)
                if let language = repo.language, !language.isEmpty {
                    Tag(language)
                }
            }

            Button {
                HapticManager.light()
                showBranchSheet = true
            } label: {
                HStack(spacing: AppTheme.tileSpacing) {
                    Image(systemName: "arrow.triangle.branch")
                        .foregroundStyle(giteaColor)
                        .accessibilityHidden(true)
                    Text(localizer.t.giteaBranchLabel).foregroundStyle(AppTheme.textMuted)
                    Text(effectiveBranch)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .accessibilityHidden(true)
                }
                .font(.subheadline)
                .padding(.horizontal, AppTheme.innerPadding)
            }
            .buttonStyle(.tile)
        }
    }

    private func figure(_ icon: String, _ value: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
                .accessibilityLabel(label)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppTheme.text)
        }
    }

    // MARK: - Tab Bar

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.tileSpacing) {
                ForEach(TabType.allCases, id: \.self) { tab in
                    FilterChip(title: tabLabel(tab), icon: tabIcon(tab), selected: activeTab == tab, tint: giteaColor) {
                        HapticManager.light()
                        if tab == .files {
                            viewingFile = nil
                        }
                        activeTab = tab
                    }
                }
            }
        }
    }

    // MARK: - Tab Content

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .files:
            filesTab
        case .commits:
            commitsTab
        case .issues:
            issuesTab
        case .branches:
            branchesTab
        }
    }

    // MARK: - Files Tab

    @ViewBuilder
    private var filesTab: some View {
        if viewingFile != nil {
            EmptyView()
        } else {
            fileBrowser
        }
    }

    @ViewBuilder
    private var fileBrowser: some View {
        if isLoadingContent && sortedFiles.isEmpty {
            SkeletonPanel(rows: 6)
        } else if let filesError {
            RetryMessage(message: filesError) { await fetchFiles() }
        } else if sortedFiles.isEmpty {
            emptyState(icon: "doc.text", text: localizer.t.giteaNoFiles)
        } else {
            HomelabPanel {
                PanelRows(sortedFiles) { file in
                    NavigationLink(value: GiteaRepoRoute(instanceId: instanceId, owner: owner, repoName: repoName, path: file.path, isFile: !file.isDirectory, branch: effectiveBranch)) {
                        HStack(spacing: AppTheme.innerPadding) {
                            Image(systemName: file.isDirectory ? "folder.fill" : "doc")
                                .font(.body)
                                .foregroundStyle(file.isDirectory ? giteaColor : AppTheme.textMuted)
                                .frame(width: 24)
                                .accessibilityHidden(true)
                            Text(file.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(AppTheme.text)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if !file.isDirectory && file.size > 0 {
                                Text(Formatters.formatBytes(Double(file.size)))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.textMuted)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: AppTheme.minTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            if initialPath.isEmpty, let readme, let content = readme.decodedContent {
                readmeCard(content)
            }
        }
    }

    private var sortedFiles: [GiteaFileContent] {
        files.sorted { a, b in
            if a.isDirectory && !b.isDirectory { return true }
            if !a.isDirectory && b.isDirectory { return false }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    // MARK: - File Viewer

    @ViewBuilder
    private func fileViewer(_ file: GiteaFileContent) -> some View {
        if file.isMarkdown || file.isImage {
            Picker(localizer.t.giteaPreview, selection: $viewMode) {
                Text(localizer.t.giteaPreview).tag(ViewMode.preview)
                Text(localizer.t.giteaCode).tag(ViewMode.code)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }

        if isLoadingContent {
            SkeletonPanel(rows: 6)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: AppTheme.tileSpacing) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.subheadline)
                        .foregroundStyle(giteaColor)
                        .accessibilityHidden(true)
                    Text(file.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    if file.size > 0 {
                        Text(Formatters.formatBytes(Double(file.size)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .padding(.horizontal, AppTheme.padding)
                .padding(.vertical, AppTheme.innerPadding)

                Hairline()

                if file.size > 5_000_000 {
                    StateMessage(icon: "doc.text", title: String(format: localizer.t.giteaFileTooLarge, Formatters.formatBytes(Double(file.size))))
                } else if file.isImage, let raw = file.content,
                          let data = Data(base64Encoded: raw.replacingOccurrences(of: "\n", with: "")),
                          let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .padding(AppTheme.padding)
                } else if let content = file.decodedContent {
                    if file.isMarkdown && viewMode == .preview {
                        ScrollView {
                            markdownView(content).frame(maxWidth: .infinity, alignment: .leading).padding(AppTheme.padding)
                        }
                    } else {
                        ScrollView([.horizontal, .vertical], showsIndicators: true) {
                            syntaxHighlightedCode(content, ext: file.fileExtension).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).padding(AppTheme.padding)
                        }
                    }
                } else {
                    StateMessage(icon: "doc.text", title: localizer.t.noData)
                }
            }
            .panelSurface()
        }
    }

    // MARK: - README Card

    private func readmeCard(_ content: String) -> some View {
        HomelabPanel(title: localizer.t.giteaReadme, icon: "book", accent: giteaColor) {
            markdownView(content)
        }
    }

    // MARK: - Commits Tab

    @ViewBuilder
    private var commitsTab: some View {
        if isLoadingContent && commits.isEmpty {
            SkeletonPanel(rows: 6)
        } else if commits.isEmpty {
            emptyState(icon: "arrow.triangle.pull", text: localizer.t.giteaNoCommits)
        } else {
            HomelabPanel {
                PanelRows(commits) { commit in
                    HStack(alignment: .top, spacing: AppTheme.tileSpacing) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(commit.commit.message.components(separatedBy: "\n").first ?? "")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.text)
                                .lineLimit(2)
                            Text("\(commit.commit.author.name) · \(formatActivityDate(commit.commit.author.date))")
                                .font(.caption)
                                .foregroundStyle(AppTheme.textMuted)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(Formatters.shortSHA(commit.sha))
                            .font(.caption.monospaced())
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .padding(.vertical, 10)
                }
            }
        }
    }

    // MARK: - Issues Tab

    @ViewBuilder
    private var issuesTab: some View {
        if isLoadingContent && issues.isEmpty {
            SkeletonPanel(rows: 6)
        } else if issues.isEmpty {
            emptyState(icon: "circle.dotted", text: localizer.t.giteaNoIssues)
        } else {
            HomelabPanel {
                PanelRows(issues) { issue in
                    HStack(alignment: .top, spacing: AppTheme.innerPadding) {
                        Image(systemName: issue.isOpen ? "circle.dotted" : "checkmark.circle")
                            .font(.body)
                            .foregroundStyle(issue.isOpen ? giteaColor : AppTheme.textMuted)
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("#\(issue.number) \(issue.title)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.text)
                                .lineLimit(2)
                            HStack(spacing: AppTheme.tileSpacing) {
                                Text("\(issue.user.login) · \(formatActivityDate(issue.created_at, isIssue: true))")
                                    .lineLimit(1)
                                if issue.comments > 0 {
                                    Label("\(issue.comments)", systemImage: "bubble.right")
                                }
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                            if !issue.labels.isEmpty {
                                HStack(spacing: 4) {
                                    ForEach(issue.labels.prefix(3)) { label in
                                        HStack(spacing: 4) {
                                            Circle()
                                                .fill(Color(hex: "#\(label.color)"))
                                                .frame(width: 8, height: 8)
                                            Text(label.name)
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(AppTheme.text)
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(AppTheme.surfaceHigh, in: RoundedRectangle(cornerRadius: AppTheme.chipRadius, style: .continuous))
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 10)
                    .contextMenu { Text(Formatters.formatDate(issue.created_at)) }
                }
            }
        }
    }

    // MARK: - Branches Tab

    @ViewBuilder
    private var branchesTab: some View {
        if isLoadingContent && branches.isEmpty {
            SkeletonPanel(rows: 6)
        } else if branches.isEmpty {
            emptyState(icon: "arrow.triangle.branch", text: localizer.t.giteaNoBranches)
        } else {
            HomelabPanel {
                PanelRows(branches) { branch in
                    PanelRow(title: branch.name, detail: branch.commit.message.components(separatedBy: "\n").first, detailLines: 1) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.body)
                            .foregroundStyle(giteaColor)
                            .frame(width: 24)
                            .accessibilityHidden(true)
                    } trailing: {
                        if branch.protected {
                            Image(systemName: "shield")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.textMuted)
                                .accessibilityHidden(true)
                        }
                        if branch.name == repo?.default_branch {
                            Tag(localizer.t.giteaDefault, color: giteaColor)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Branch Selector Sheet

    private var branchSelectorSheet: some View {
        NavigationStack {
            HomelabList {
                ForEach(branches) { branch in
                    let isSelected = effectiveBranch == branch.name
                    Button {
                        HapticManager.light()
                        selectedBranch = branch.name
                        showBranchSheet = false
                        viewingFile = nil
                        Task { await initializeView() }
                    } label: {
                        HStack(spacing: AppTheme.innerPadding) {
                            Text(branch.name)
                                .font(.body.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(AppTheme.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if branch.name == repo?.default_branch {
                                Tag(localizer.t.giteaDefault, color: giteaColor)
                            }
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(giteaColor)
                                    .accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .navigationTitle(localizer.t.giteaBranches)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localizer.t.close) { showBranchSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Empty State

    private func emptyState(icon: String, text: String) -> some View {
        StateMessage(icon: icon, title: text)
    }

    // MARK: - Helpers

    private func tabIcon(_ tab: TabType) -> String {
        switch tab {
        case .files: return "doc.text"
        case .commits: return "arrow.triangle.pull"
        case .issues: return "circle.dotted"
        case .branches: return "arrow.triangle.branch"
        }
    }

    private func tabLabel(_ tab: TabType) -> String {
        switch tab {
        case .files: return localizer.t.giteaFiles
        case .commits: return localizer.t.giteaCommits
        case .issues: return localizer.t.giteaIssues
        case .branches: return localizer.t.giteaBranches
        }
    }

    // MARK: - Data Fetching

    private func initializeView() async {
        if let ib = initialBranch { selectedBranch = ib }

        if initialPath.isEmpty && !isFile {
            await fetchRepo()
        } else if isFile {
            await fetchFileByPath()
        } else {
            await fetchFiles()
        }
    }

    private func fetchFileByPath() async {
        isLoadingContent = true
        defer { isLoadingContent = false }
        do {
            guard let client = await servicesStore.giteaClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            viewingFile = try await client.getFileContent(owner: owner, repo: repoName, path: initialPath, ref: effectiveBranch)
        } catch {
            fetchError = error.localizedDescription
            showFetchError = true
        }
    }

    private func fetchRepo() async {
        do {
            guard let client = await servicesStore.giteaClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            async let r = client.getRepo(owner: owner, repo: repoName)
            async let b = { try? await client.getRepoBranches(owner: owner, repo: repoName) }()

            repo = try await r
            if let fetchedBranches = await b { branches = fetchedBranches }
        } catch {
            fetchError = error.localizedDescription
            showFetchError = true
        }

        isLoadingRepo = false

        await fetchFiles()
    }

    private func fetchFiles() async {
        filesError = nil
        isLoadingContent = true
        defer { isLoadingContent = false }

        do {
            guard let client = await servicesStore.giteaClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            files = try await client.getRepoContents(owner: owner, repo: repoName, path: initialPath, ref: effectiveBranch)
        } catch {
            files = []
            filesError = error.localizedDescription
            if repo == nil {
                fetchError = error.localizedDescription
                showFetchError = true
            }
        }

        // Fetch README only at root (non-critical)
        if initialPath.isEmpty {
            if let client = await servicesStore.giteaClient(instanceId: instanceId) {
                readme = try? await client.getRepoReadme(owner: owner, repo: repoName, ref: effectiveBranch)
            }
        } else {
            readme = nil
        }
    }

    private func fetchFileContent(_ file: GiteaFileContent) async {
        isLoadingContent = true
        defer { isLoadingContent = false }

        do {
            guard let client = await servicesStore.giteaClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            viewingFile = try await client.getFileContent(owner: owner, repo: repoName, path: file.path, ref: effectiveBranch)
        } catch {
            fetchError = error.localizedDescription
            showFetchError = true
        }
    }

    private func fetchTabContent(_ tab: TabType) async {
        isLoadingContent = true
        defer { isLoadingContent = false }

        do {
            guard let client = await servicesStore.giteaClient(instanceId: instanceId) else {
                throw APIError.notConfigured
            }
            switch tab {
            case .files:
                await fetchFiles()
            case .commits:
                commits = try await client.getRepoCommits(owner: owner, repo: repoName, ref: effectiveBranch)
            case .issues:
                issues = try await client.getRepoIssues(owner: owner, repo: repoName, state: "open")
            case .branches:
                branches = try await client.getRepoBranches(owner: owner, repo: repoName)
            }
        } catch {
            fetchError = error.localizedDescription
            showFetchError = true
        }
    }

    private func refreshCurrentTab() async {
        await fetchTabContent(activeTab)
    }

    // MARK: - Markdown View

    @ViewBuilder
    private func markdownView(_ text: String) -> some View {
        let attributed = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
        Text(attributed)
            .font(.subheadline)
            .lineSpacing(6)
            .textSelection(.enabled)
    }

    // MARK: - Syntax Highlighting

    @ViewBuilder
    private func syntaxHighlightedCode(_ code: String, ext: String) -> some View {
        let highlighted = SyntaxHighlighter.highlight(code, fileExtension: ext)
        Text(highlighted)
            .font(.system(.caption, design: .monospaced))
            .lineSpacing(4)
    }
}

// MARK: - Date formatter

private func formatActivityDate(_ dateString: String, isIssue: Bool = false) -> String {
    let t = Translations.current()
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    var date = formatter.date(from: dateString)
    if date == nil {
        formatter.formatOptions = [.withInternetDateTime]
        date = formatter.date(from: dateString)
    }
    guard let d = date else { return dateString }

    let diff = Date().timeIntervalSince(d)
    let hours = Int(diff / 3600)
    if hours < 1 { return isIssue ? t.timeToday : t.timeNow }
    if hours < 24 { return String(format: t.timeHoursAgo, hours) }
    let days = hours / 24
    if days < 30 { return String(format: t.timeDaysAgo, days) }
    if isIssue { return String(format: t.timeMonthsAgo, days / 30) }
    let fmt = DateFormatter()
    fmt.dateFormat = "dd/MM/yy"
    return fmt.string(from: d)
}
