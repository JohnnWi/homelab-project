import SwiftUI

// Maps to app/gitea/index.tsx — user profile, heatmap, orgs, repo list

private let giteaColor = ServiceType.gitea.colors.primary

private let langColors: [String: Color] = [
    "Go": Color(hex: "#00ADD8"),
    "JavaScript": Color(hex: "#F7DF1E"),
    "TypeScript": Color(hex: "#3178C6"),
    "Python": Color(hex: "#3776AB"),
    "Rust": Color(hex: "#DEA584"),
    "Java": Color(hex: "#B07219"),
    "C#": Color(hex: "#178600"),
    "C++": Color(hex: "#F34B7D"),
    "Ruby": Color(hex: "#CC342D"),
    "PHP": Color(hex: "#777BB4"),
    "Shell": Color(hex: "#89E051"),
    "Dockerfile": Color(hex: "#384D54"),
    "HTML": Color(hex: "#E34C26"),
    "CSS": Color(hex: "#563D7C"),
    "Dart": Color(hex: "#00B4AB"),
    "Swift": Color(hex: "#F05138"),
    "Kotlin": Color(hex: "#A97BFF"),
]

/// One hue, from no activity to the busiest day.
private let heatmapColors: [Color] = [
    AppTheme.surfaceHighest,
    giteaColor.opacity(0.3),
    giteaColor.opacity(0.5),
    giteaColor.opacity(0.75),
    giteaColor
]

struct GiteaDashboard: View {
    let instanceId: UUID

    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer


    @State private var selectedInstanceId: UUID
    @State private var user: GiteaUser?
    @State private var repos: [GiteaRepo] = []
    @State private var orgs: [GiteaOrg] = []
    @State private var heatmap: [GiteaHeatmapItem] = []
    @State private var state: LoadableState<Void> = .idle
    @State private var sortOrder: SortOrder = .recent
    @State private var totalBranches: Int = 0
    @State private var hasRestoredCache = false

    private struct CacheEntry {
        let user: GiteaUser
        let repos: [GiteaRepo]
        let orgs: [GiteaOrg]
        let heatmap: [GiteaHeatmapItem]
        var totalBranches: Int
        let sortOrder: SortOrder
        let lastFetch: Date
    }

    private static var cache: [UUID: CacheEntry] = [:]
    private static let cacheTtl: TimeInterval = 120

    private enum SortOrder {
        case recent, alpha
    }

    private var sortedRepos: [GiteaRepo] {
        switch sortOrder {
        case .recent:
            return repos.sorted { $0.updated_at > $1.updated_at }
        case .alpha:
            return repos.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    private var repoStats: (total: Int, stars: Int) {
        (repos.count, repos.reduce(0) { $0 + $1.stars_count })
    }

    init(instanceId: UUID) {
        self.instanceId = instanceId
        _selectedInstanceId = State(initialValue: instanceId)
    }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .gitea,
            instanceId: selectedInstanceId,
            state: state,
            onSelectInstance: selectInstance,
            onRefresh: { await fetchAll(force: true) }
        ) {

            if let user {
                userCard(user)
            }

            if !heatmap.isEmpty {
                heatmapSection
            }

            if !orgs.isEmpty {
                orgsSection
            }

            reposSection
        }
        .navigationTitle(localizer.t.serviceGitea)
        .navigationDestination(for: GiteaRepoRoute.self) { route in
            GiteaRepoDetail(instanceId: route.instanceId, owner: route.owner, repoName: route.repoName, initialPath: route.path, isFile: route.isFile, initialBranch: route.branch)
        }
        .task(id: selectedInstanceId) { await loadAndRefreshIfNeeded() }
    }

    private func selectInstance(_ id: UUID) {
        selectedInstanceId = id
        servicesStore.setPreferredInstance(id: id, for: .gitea)
        user = nil
        repos = []
        orgs = []
        heatmap = []
        totalBranches = 0
        hasRestoredCache = false
    }

    // MARK: - User Card

    private func userCard(_ user: GiteaUser) -> some View {
        VStack(spacing: AppTheme.gridSpacing) {
            PanelRow(
                title: user.full_name.isEmpty ? user.login : user.full_name,
                detail: "@\(user.login)"
            ) {
                IconTile(icon: "person.fill", tint: giteaColor)
            } trailing: {
                EmptyView()
            }
            .padding(.horizontal, AppTheme.padding)
            .padding(.vertical, 4)
            .panelSurface()

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: AppTheme.tileSpacing), count: 3), spacing: AppTheme.tileSpacing) {
                MetricTile(label: localizer.t.giteaRepos, value: "\(repoStats.total)", icon: "folder", tint: giteaColor)
                MetricTile(label: localizer.t.giteaStars, value: "\(repoStats.stars)", icon: "star", tint: giteaColor)
                MetricTile(label: localizer.t.giteaBranches, value: "\(totalBranches)", icon: "arrow.triangle.branch", tint: giteaColor)
            }
        }
    }

    // MARK: - Heatmap

    private var heatmapSection: some View {
        let grid = buildHeatmapGrid()
        return HomelabPanel(title: localizer.t.giteaContributions.sentenceCased(), icon: "square.grid.3x3.fill", accent: giteaColor, spacing: AppTheme.innerPadding) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 3) {
                    ForEach(Array(grid.enumerated()), id: \.offset) { _, week in
                        VStack(spacing: 3) {
                            ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                                heatmapCell(day.level)
                            }
                        }
                    }
                }
            }
            .defaultScrollAnchor(.trailing)
            .accessibilityHidden(true)
            HStack(spacing: 4) {
                Text(localizer.t.giteaLessActive)
                ForEach(heatmapColors.indices, id: \.self) { heatmapCell($0) }
                Text(localizer.t.giteaMoreActive)
            }
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
            .accessibilityHidden(true)
        }
    }

    private func heatmapCell(_ level: Int) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(heatmapColors[level])
            .frame(width: 13, height: 13)
    }

    // MARK: - Orgs

    private var orgsSection: some View {
        HomelabPanel(title: localizer.t.giteaOrgs.sentenceCased(), icon: "building.2", accent: giteaColor) {
            HeaderCount(value: orgs.count)
        } content: {
            FlexibleTagRow(tags: orgs.map(\.username))
        }
    }

    // MARK: - Repos Section

    private var reposSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack {
                Text(localizer.t.giteaRepos.sentenceCased()).sectionLabel()
                HeaderCount(value: repos.count)
                Spacer()
                Button {
                    HapticManager.light()
                    sortOrder = sortOrder == .recent ? .alpha : .recent
                } label: {
                    Label(
                        sortOrder == .recent ? localizer.t.giteaSortRecent : localizer.t.giteaSortAlpha,
                        systemImage: sortOrder == .recent ? "clock" : "textformat.abc"
                    ).font(.subheadline.weight(.medium)).foregroundStyle(giteaColor).frame(minHeight: AppTheme.minTarget).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if sortedRepos.isEmpty && !state.isLoading {
                StateMessage(icon: "folder", title: localizer.t.giteaNoRepos)
            } else {
                LazyVStack(spacing: AppTheme.gridSpacing) {
                    ForEach(sortedRepos) { repo in
                        NavigationLink(value: GiteaRepoRoute(instanceId: selectedInstanceId, owner: repo.owner.login, repoName: repo.name)) {
                            RepoCard(repo: repo, t: localizer.translations)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Heatmap Builder

    private func buildHeatmapGrid() -> [[(level: Int, count: Int)]] {
        let contributionMap = Dictionary(grouping: heatmap) { item -> String in
            let date = item.date
            let cal = Calendar.current
            return "\(cal.component(.year, from: date))-\(cal.component(.month, from: date))-\(cal.component(.day, from: date))"
        }.mapValues { $0.reduce(0) { $0 + $1.contributions } }

        let maxContrib = max(1, contributionMap.values.max() ?? 1)
        let today = Date()
        let cal = Calendar.current
        let dayOfWeek = cal.component(.weekday, from: today) - 1 // 0=Sunday
        let weeksToShow = 20
        let totalDays = weeksToShow * 7 + dayOfWeek + 1
        let startDate = cal.date(byAdding: .day, value: -(totalDays - 1), to: today)!

        var weeks: [[(level: Int, count: Int)]] = []
        var currentWeek: [(level: Int, count: Int)] = []

        for i in 0..<totalDays {
            let d = cal.date(byAdding: .day, value: i, to: startDate)!
            let key = "\(cal.component(.year, from: d))-\(cal.component(.month, from: d))-\(cal.component(.day, from: d))"
            let count = contributionMap[key] ?? 0

            var level = 0
            if count > 0 {
                let ratio = Double(count) / Double(maxContrib)
                if ratio <= 0.25 { level = 1 }
                else if ratio <= 0.5 { level = 2 }
                else if ratio <= 0.75 { level = 3 }
                else { level = 4 }
            }

            currentWeek.append((level: level, count: count))
            if currentWeek.count == 7 {
                weeks.append(currentWeek)
                currentWeek = []
            }
        }
        if !currentWeek.isEmpty {
            weeks.append(currentWeek)
        }

        return weeks
    }

    // MARK: - Fetch

    private func loadAndRefreshIfNeeded() async {
        guard !Task.isCancelled else { return }
        restoreCacheIfNeeded()

        let shouldRefresh: Bool = {
            guard let cached = Self.cache[selectedInstanceId] else { return true }
            return Date().timeIntervalSince(cached.lastFetch) > Self.cacheTtl
        }()

        if shouldRefresh {
            await fetchAll(force: false)
        }
    }

    private func restoreCacheIfNeeded() {
        guard !hasRestoredCache, let cached = Self.cache[selectedInstanceId] else { return }
        user = cached.user
        repos = cached.repos
        orgs = cached.orgs
        heatmap = cached.heatmap
        totalBranches = cached.totalBranches
        sortOrder = cached.sortOrder
        state = .loaded(())
        hasRestoredCache = true
    }

    private func updateCache(instanceId: UUID, user: GiteaUser, fetchedAt: Date) {
        guard !Task.isCancelled, instanceId == selectedInstanceId else { return }
        Self.cache[instanceId] = CacheEntry(
            user: user,
            repos: repos,
            orgs: orgs,
            heatmap: heatmap,
            totalBranches: totalBranches,
            sortOrder: sortOrder,
            lastFetch: fetchedAt
        )
    }

    private func fetchAll(force: Bool) async {
        let instanceId = selectedInstanceId
        guard !Task.isCancelled else { return }
        if !force, let cached = Self.cache[selectedInstanceId], Date().timeIntervalSince(cached.lastFetch) <= Self.cacheTtl {
            return
        }
        let hasContent = user != nil || !repos.isEmpty || !orgs.isEmpty || !heatmap.isEmpty
        if !hasContent {
            state = .loading
        }

        let client = await servicesStore.giteaClient(instanceId: instanceId)
        guard !Task.isCancelled, instanceId == selectedInstanceId else { return }
        guard let client else {
            state = .error(.notConfigured)
            return
        }
        async let u = { try? await client.getCurrentUser() }()
        async let r = { try? await client.getUserRepos() }()
        async let o = { try? await client.getOrgs() }()

        let fetchedUser = await u
        let fetchedRepos = await r
        let fetchedOrgs = await o
        guard !Task.isCancelled, instanceId == selectedInstanceId else { return }

        if let fetchedUser { user = fetchedUser }
        if let fetchedOrgs { orgs = fetchedOrgs }
        if let fetchedRepos {
            repos = fetchedRepos
        }

        // Fetch heatmap after we have user
        if let login = (fetchedUser ?? user)?.login {
            if let h = try? await client.getUserHeatmap(username: login) {
                guard !Task.isCancelled, instanceId == selectedInstanceId else { return }
                heatmap = h
            }
        }

        guard !Task.isCancelled, instanceId == selectedInstanceId else { return }
        if fetchedUser == nil && user == nil {
            state = .error(.custom(localizer.t.error))
        } else {
            state = .loaded(())
        }
        let fetchedAt = Date()
        if let fetchedUser, fetchedRepos != nil, fetchedOrgs != nil {
            updateCache(instanceId: instanceId, user: fetchedUser, fetchedAt: fetchedAt)
        }
        if let fetchedRepos {
            Task {
                var counts = 0
                await withTaskGroup(of: Int.self) { group in
                    for repo in fetchedRepos {
                        group.addTask {
                            do {
                                let branches = try await client.getRepoBranches(owner: repo.owner.login, repo: repo.name)
                                return branches.count
                            } catch {
                                return 0
                            }
                        }
                    }
                    for await c in group { counts += c }
                }
                guard !Task.isCancelled, instanceId == selectedInstanceId else { return }
                totalBranches = counts
                if Self.cache[instanceId]?.lastFetch == fetchedAt {
                    Self.cache[instanceId]?.totalBranches = counts
                }
            }
        }
    }
}

// MARK: - Route

struct GiteaRepoRoute: Hashable {
    let instanceId: UUID
    let owner: String
    let repoName: String
    var path: String = ""
    var isFile: Bool = false
    var branch: String? = nil
}

// MARK: - Mini Stat Inline

// MARK: - Repo Card

private struct RepoCard: View {
    let repo: GiteaRepo
    let t: Translations

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(spacing: AppTheme.tileSpacing) {
                Image(systemName: repo.isPrivate ? "lock" : "folder")
                    .font(.subheadline)
                    .foregroundStyle(giteaColor)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(repo.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if repo.fork {
                    FeatureTag(icon: "tuningfork", label: t.giteaFork)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
            }

            if let description = repo.description, !description.isEmpty {
                Text(description)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            HStack(spacing: AppTheme.innerPadding) {
                if let language = repo.language, !language.isEmpty {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(langColors[language] ?? AppTheme.outline)
                            .frame(width: 8, height: 8)
                        Text(language)
                    }
                }
                HStack(spacing: 4) {
                    Image(systemName: "star").accessibilityLabel(t.giteaStars)
                    Text("\(repo.stars_count)")
                }
                HStack(spacing: 4) {
                    Image(systemName: "tuningfork").accessibilityLabel(t.giteaFork)
                    Text("\(repo.forks_count)")
                }
                Spacer(minLength: 0)
                Text(formatRelativeDate(repo.updated_at, t: t))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(AppTheme.textMuted)
            .lineLimit(1)
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }
}

// MARK: - Date Helper

private func formatRelativeDate(_ dateString: String, t: Translations) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    var date = formatter.date(from: dateString)
    if date == nil {
        formatter.formatOptions = [.withInternetDateTime]
        date = formatter.date(from: dateString)
    }
    guard let d = date else { return dateString }

    let diff = Date().timeIntervalSince(d)
    let days = Int(diff / 86400)
    if days == 0 { return t.timeToday }
    if days == 1 { return t.timeDayAgo }
    if days < 30 { return String(format: t.timeDaysAgo, days) }
    let months = days / 30
    return String(format: t.timeMonthsAgo, months)
}
