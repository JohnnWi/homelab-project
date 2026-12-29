import SwiftUI

struct RadarrDashboard: View {
    let instanceId: UUID
    @Environment(ServicesStore.self) private var servicesStore
    @Environment(Localizer.self) private var localizer
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    @State private var client: RadarrAPIClient?
    @State private var systemStatus: RadarrSystemStatus?
    @State private var queue: [RadarrQueueRecord] = []
    @State private var latestMovies: [RadarrMovie] = []
    @State private var history: [RadarrHistoryRecord] = []
    @State private var healthMessages: [String] = []
    @State private var upcomingTitles: [String] = []

    @State private var state: LoadableState<Void> = .idle
    @State private var isFetching = false
    @State private var silentLibrarySkips = 0
    @State private var silentExtrasSkips = 0
    @State private var isViewVisible = false
    @State private var isRunningCommand = false
    @State private var commandMessage: String?
    @State private var moviesExpanded = false
    @State private var historyExpanded = false
    @State private var lookupQuery = ""
    @State private var lookupResults: [RadarrLookupMovie] = []
    @State private var isSearchingCatalog = false
    @State private var searchErrorMessage: String?
    @State private var selectedLookupResult: RadarrLookupMovie?
    @State private var selectedLibraryResult: MediaSearchResultPresentation?
    @State private var pendingRequestConfiguration: RadarrPendingRequestConfiguration?
    @State private var pendingLookupRequestIds: Set<String> = []
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    private let listPreviewCount = 4

    private var arr: ArrStrings { localizer.arr }
    private var serviceInstance: ServiceInstance? { servicesStore.instance(id: instanceId) }

    var body: some View {
        ServiceDashboardLayout(
            serviceType: .radarr,
            instanceId: instanceId,
            state: state,
            onRefresh: { await fetchData(silent: false) }
        ) {
            if let systemStatus {
                systemSection(systemStatus)
                quickActionsSection
                contentSearchSection
            }

            if !queue.isEmpty {
                queueSection
            }

            if !latestMovies.isEmpty {
                moviesSection
            }

            if !history.isEmpty {
                historySection
            }

            if !healthMessages.isEmpty {
                healthSection
            }

            if !upcomingTitles.isEmpty {
                upcomingSection
            }

            if queue.isEmpty && latestMovies.isEmpty && history.isEmpty && healthMessages.isEmpty && upcomingTitles.isEmpty {
                if case .loaded = state {
                    StateMessage(icon: "film", title: localizer.t.noData)
                }
            }
        }
        .task {
            self.client = await servicesStore.radarrClient(instanceId: instanceId)
            await fetchData(silent: false)
        }
        .onAppear { isViewVisible = true }
        .onDisappear { isViewVisible = false }
        .onReceive(timer) { _ in
            guard scenePhase == .active, isViewVisible else { return }
            Task { await fetchData(silent: true) }
        }
        .sheet(item: $selectedLookupResult) { result in
            MediaSearchResultDetailSheet(
                result: MediaSearchResultPresentation(
                    id: result.id,
                    title: result.title,
                    subtitle: result.subtitle,
                    supporting: result.supporting,
                    status: result.status.map(localizedSearchStatus),
                    posterURL: resolvedServiceArtworkURL(result.posterURL, instance: serviceInstance),
                    artworkHeaders: serviceArtworkHeaders(for: resolvedServiceArtworkURL(result.posterURL, instance: serviceInstance), instance: serviceInstance),
                    detailsURL: result.detailsURL,
                    details: result.details,
                    canRequest: result.requestTmdbId != nil
                ),
                openDetailsTitle: arr.openDetails,
                requestTitle: arr.requestContent,
                isRequesting: pendingLookupRequestIds.contains(result.id),
                onOpenDetails: result.detailsURL.map { url in
                    { if let parsed = URL(string: url) { openURL(parsed) } }
                },
                onRequest: result.requestTmdbId != nil ? {
                    Task { await runContentRequest(result) }
                } : nil
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $selectedLibraryResult) { result in
            MediaSearchResultDetailSheet(
                result: result,
                openDetailsTitle: arr.openDetails,
                requestTitle: arr.requestContent,
                isRequesting: false,
                onOpenDetails: result.detailsURL.map { url in
                    { if let parsed = URL(string: url) { openURL(parsed) } }
                },
                onRequest: nil
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $pendingRequestConfiguration) { pending in
            ArrRequestConfigurationSheet(
                configuration: pending.configuration,
                titleText: arr.requestConfigurationTitle(pending.configuration.title),
                messageText: arr.requestConfigurationMessage,
                qualityProfileText: arr.requestQualityProfile,
                rootFolderText: arr.requestRootFolder,
                languageProfileText: arr.requestLanguageProfile,
                metadataProfileText: arr.requestMetadataProfile,
                confirmTitle: arr.requestContent
            ) { selection in
                Task { await runContentRequest(pending.result, selection: selection) }
            }
            .presentationDetents([.medium, .large])
        }
    }

    @MainActor
    private func fetchData(silent: Bool) async {
        guard servicesStore.instance(id: instanceId) != nil else {
            if !silent { state = .error(.notConfigured) }
            return
        }
        guard let client else { return }
        if isFetching { return }
        if silent {
            guard isViewVisible, servicesStore.reachability(for: instanceId) != false else { return }
        }

        isFetching = true
        defer { isFetching = false }

        if !silent { state = .loading }
        do {
            async let fetchStatus = client.getSystemStatus()
            async let fetchQueue = client.getQueue()
            async let fetchHistory = client.getHistory()

            let (sys, q, h) = try await (fetchStatus, fetchQueue, fetchHistory)
            self.systemStatus = sys
            self.queue = q.records
            self.history = Array(h.records.prefix(12))

            let shouldRefreshLibrary = !silent || silentLibrarySkips >= 3
            if shouldRefreshLibrary {
                let mList = try await client.getMovies()
                let sorted = mList.sorted { $0.id > $1.id }
                self.latestMovies = Array(sorted.prefix(15))
                silentLibrarySkips = 0
            } else if silent {
                silentLibrarySkips += 1
            }

            let shouldRefreshExtras = !silent || silentExtrasSkips >= 3
            if shouldRefreshExtras {
                async let healthTask = client.getHealthMessages()
                async let upcomingTask = client.getUpcomingTitles(limit: 8)
                self.healthMessages = try await healthTask
                self.upcomingTitles = try await upcomingTask
                silentExtrasSkips = 0
            } else if silent {
                silentExtrasSkips += 1
            }

            state = .loaded(())
        } catch let apiError as APIError {
            if silent {
                await servicesStore.checkReachability(for: instanceId)
            } else {
                state = .error(apiError)
            }
        } catch {
            if silent {
                await servicesStore.checkReachability(for: instanceId)
            } else {
                state = .error(.custom(error.localizedDescription))
            }
        }
    }

    private var accent: Color { ServiceType.radarr.colors.primary }

    private func systemSection(_ status: RadarrSystemStatus) -> some View {
        ServiceVersionCard(type: .radarr, versionLabel: arr.radarrVersion, version: status.version, branch: status.displayBranch)
    }

    private var quickActionsSection: some View {
        MediaCommandsPanel(
            commands: [
                MediaCommand(icon: "magnifyingglass", label: arr.searchMissing) {
                    Task { await runCommand(.searchMissing) }
                },
                MediaCommand(icon: "arrow.triangle.2.circlepath", label: arr.refreshIndex) {
                    Task { await runCommand(.refreshIndex) }
                },
                MediaCommand(icon: "dot.radiowaves.left.and.right", label: arr.rssSync) {
                    Task { await runCommand(.rssSync) }
                },
                MediaCommand(icon: "folder.badge.gearshape", label: arr.rescan) {
                    Task { await runCommand(.rescanFolders) }
                },
                MediaCommand(icon: "tray.and.arrow.down", label: arr.downloadedScan) {
                    Task { await runCommand(.downloadedScan) }
                },
                MediaCommand(icon: "checkmark.shield", label: arr.healthCheck) {
                    Task { await runCommand(.healthCheck) }
                }
            ],
            accent: accent,
            isRunning: isRunningCommand,
            message: commandMessage
        )
    }

    private var contentSearchSection: some View {
        ContentSearchPanel(
            prompt: arr.contentSearchPlaceholder(ServiceType.radarr.displayName),
            accent: accent,
            query: $lookupQuery,
            results: lookupResults.prefix(8).map { result in
                let posterURL = resolvedServiceArtworkURL(result.posterURL, instance: serviceInstance)
                return MediaSearchResultPresentation(
                    id: result.id,
                    title: result.title,
                    subtitle: result.subtitle,
                    supporting: result.supporting,
                    status: result.status.map(localizedSearchStatus),
                    posterURL: posterURL,
                    artworkHeaders: serviceArtworkHeaders(for: posterURL, instance: serviceInstance),
                    detailsURL: result.detailsURL,
                    details: result.details,
                    canRequest: result.requestTmdbId != nil
                )
            },
            isSearching: isSearchingCatalog,
            errorMessage: searchErrorMessage,
            onSearch: { Task { await runContentSearch() } },
            onClear: {
                lookupQuery = ""
                lookupResults = []
                searchErrorMessage = nil
            },
            onSelect: { id in
                selectedLookupResult = lookupResults.first { $0.id == id }
            }
        )
    }

    private var queueSection: some View {
        HomelabPanel(title: arr.downloadingWithCount(queue.count), icon: "arrow.down.circle", accent: accent) {
            PanelRows(queue) { record in
                MediaDownloadRow(
                    title: record.title,
                    progress: record.progress,
                    size: "\(Formatters.formatBytes(record.size - record.sizeleft)) / \(Formatters.formatBytes(record.size))",
                    timeLeft: record.timeleft,
                    isWarning: record.isWarning,
                    accent: accent
                )
            }
        }
    }

    private var moviesSection: some View {
        HomelabPanel(title: arr.latestAdditions, icon: "film", accent: accent) {
            ExpandableRows(items: latestMovies, previewCount: listPreviewCount, isExpanded: $moviesExpanded) { item in
                Button {
                    selectedLibraryResult = latestMoviePresentation(item)
                } label: {
                    MediaSearchResultRow(result: latestMoviePresentation(item))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func latestMoviePresentation(_ movie: RadarrMovie) -> MediaSearchResultPresentation {
        let subtitle = movie.year.map(String.init)
        let supporting = movie.studio ?? movie.status.capitalized
        let detailsURL: String?
        if let tmdbId = movie.tmdbId {
            detailsURL = "https://www.themoviedb.org/movie/\(tmdbId)"
        } else if let imdbId = movie.imdbId, !imdbId.isEmpty {
            detailsURL = "https://www.imdb.com/title/\(imdbId)/"
        } else {
            detailsURL = nil
        }
        let details = mediaDetailDictionary([
            ("Year", movie.year.map(String.init)),
            ("Status", movie.status.capitalized),
            ("Studio", movie.studio),
            ("Runtime", movie.runtime.map { "\($0) min" }),
            ("Size", movie.sizeOnDisk > 0 ? Formatters.formatBytes(Double(movie.sizeOnDisk)) : nil),
            ("Added", movie.added),
            ("Overview", movie.overview)
        ])
        return MediaSearchResultPresentation(
            id: "movie-\(movie.id)",
            title: movie.title,
            subtitle: subtitle,
            supporting: supporting,
            status: movie.isDownloaded ? arr.searchStatusInLibrary : nil,
            posterURL: resolvedServiceArtworkURL(movie.posterUrl, instance: serviceInstance),
            artworkHeaders: serviceArtworkHeaders(for: resolvedServiceArtworkURL(movie.posterUrl, instance: serviceInstance), instance: serviceInstance),
            detailsURL: detailsURL,
            details: details,
            canRequest: false
        )
    }

    private var historySection: some View {
        HomelabPanel(title: arr.recentHistory, icon: "clock.arrow.circlepath", accent: accent) {
            ExpandableRows(items: history, previewCount: listPreviewCount, isExpanded: $historyExpanded) { item in
                let eventType = item.eventType ?? arr.eventFallback
                PanelRow(title: item.sourceTitle ?? "—", detail: eventType, detailLines: 1) {
                    Image(systemName: eventType.lowercased().contains("download") ? "arrow.down.circle" : "clock")
                        .font(.body)
                        .foregroundStyle(AppTheme.textMuted)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                } trailing: {
                    EmptyView()
                }
            }
        }
    }

    private var healthSection: some View {
        MediaIssuesPanel(title: arr.health, messages: Array(healthMessages.prefix(5)))
    }

    private var upcomingSection: some View {
        MediaTextPanel(title: arr.upcoming, icon: "calendar", accent: accent, lines: upcomingTitles)
    }

    @MainActor
    private func runCommand(_ action: RadarrAction) async {
        guard let client else { return }
        if isRunningCommand { return }

        isRunningCommand = true
        defer { isRunningCommand = false }

        do {
            switch action {
            case .searchMissing:
                try await client.triggerMoviesSearch()
                commandMessage = arr.movieSearchQueued
            case .refreshIndex:
                try await client.refreshMovieIndex()
                commandMessage = arr.movieRefreshQueued
            case .rssSync:
                try await client.triggerRSSSync()
                commandMessage = arr.rssSyncQueued
            case .rescanFolders:
                try await client.rescanMovieFolders()
                commandMessage = arr.rescanQueued
            case .downloadedScan:
                try await client.triggerDownloadedMoviesScan()
                commandMessage = arr.downloadedScanQueued
            case .healthCheck:
                try await client.triggerHealthCheck()
                commandMessage = arr.healthCheckQueued
            }
            HapticManager.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                commandMessage = nil
            }
            await fetchData(silent: true)
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }

    @MainActor
    private func runContentSearch() async {
        guard let client else { return }
        let term = lookupQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= 2 else {
            lookupResults = []
            searchErrorMessage = nil
            return
        }
        if isSearchingCatalog { return }

        isSearchingCatalog = true
        defer { isSearchingCatalog = false }
        searchErrorMessage = nil

        do {
            lookupResults = try await client.searchMovies(term: term, limit: 20)
        } catch {
            lookupResults = []
            searchErrorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func runContentRequest(_ result: RadarrLookupMovie, selection: ArrRequestSelection? = nil) async {
        guard let client else { return }
        if pendingLookupRequestIds.contains(result.id) { return }
        pendingLookupRequestIds.insert(result.id)
        defer { pendingLookupRequestIds.remove(result.id) }

        do {
            try await client.requestMovieFromLookup(result, selection: selection)
            commandMessage = arr.requestQueued
            HapticManager.success()
            selectedLookupResult = nil
            pendingRequestConfiguration = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                commandMessage = nil
            }
            await fetchData(silent: false)
        } catch APIError.requestConfigurationRequired(let configuration) {
            let pending = RadarrPendingRequestConfiguration(result: result, configuration: configuration)
            selectedLookupResult = nil
            DispatchQueue.main.async {
                pendingRequestConfiguration = pending
            }
        } catch {
            state = .error(.custom(error.localizedDescription))
            HapticManager.error()
        }
    }

    private func localizedSearchStatus(_ status: String) -> String {
        switch status.lowercased() {
        case "in library":
            return arr.searchStatusInLibrary
        case "monitored":
            return arr.searchStatusMonitored
        case "unmonitored":
            return arr.searchStatusUnmonitored
        case "ended":
            return arr.searchStatusEnded
        case "pending":
            return arr.searchStatusPending
        case "approved":
            return arr.searchStatusApproved
        case "available":
            return arr.searchStatusAvailable
        case "processing":
            return arr.searchStatusProcessing
        default:
            return status
        }
    }
}

private enum RadarrAction {
    case searchMissing
    case refreshIndex
    case rssSync
    case rescanFolders
    case downloadedScan
    case healthCheck
}

private struct RadarrPendingRequestConfiguration: Identifiable {
    let id = UUID()
    let result: RadarrLookupMovie
    let configuration: ArrRequestConfiguration
}
