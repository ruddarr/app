import SwiftUI

struct TVSeriesDetailView: View {
    @Binding var series: Series

    @Environment(SonarrInstance.self) private var instance
    @Environment(\.dismiss) private var dismiss
    @Environment(\.tvIsClosingPage) private var isClosing

    @State private var message: TVStatus?
    @State private var presentingEdit = false
    @State private var presentingDelete = false
    @State private var isActing = false
    @State private var actingSeasons: Set<Season.ID> = []
    @State private var isDeleting = false
    @State private var seasonMessage: TVStatus?
    @State private var seasonNumber: Season.ID?
    @State private var releaseSearch: TVReleaseSearch?
    @State private var hasFocusedAction = false
    @State private var lastAction: TVDetailAction = .search
    @FocusState private var focusedAction: TVDetailAction?

    // what an interactive search looks for: a season pack or a single episode
    private struct TVReleaseSearch: Hashable {
        var seasonId: Season.ID?
        var episodeId: Episode.ID?
    }

    var body: some View {
        TVDetailPage(backdrop: series.remoteFanart ?? series.remotePoster, heroHeight: 0.92) {
            header
                // also when moving up from the seasons, rather than onto the overview or another action
                .defaultFocus($focusedAction, lastAction, priority: .userInitiated)
        } content: {
            seasonsSection
        }
        .task {
            // pages pushed from the Top Shelf leave the focus on the hidden tab bar
            if !hasFocusedAction {
                hasFocusedAction = true
                focusedAction = .search
            }

            async let episodes: Void = instance.episodes.maybeFetch(series)
            _ = await instance.series.get(series, silent: true)
            await episodes
        }
        .onBecomeActive {
            await instance.episodes.fetch(series)
        }
        .onChange(of: focusedAction) {
            if let focusedAction { lastAction = focusedAction }
        }
        .navigationDestination(item: $releaseSearch) { search in
            TVSeriesReleasesView(series: series, seasonId: search.seasonId, episodeId: search.episodeId)
        }
        .fullScreenCover(isPresented: $presentingEdit) {
            TVEditSeriesForm(series: $series, message: $message)
        }
        .sheet(isPresented: $presentingDelete) {
            TVDeleteMediaSheet(title: series.title, isWorking: isDeleting) { exclude, deleteFiles in
                Task {
                    await tvPerform($isDeleting, after: instance.series.isWorking) {
                        await deleteSeries(exclude: exclude, deleteFiles: deleteFiles)
                    }
                }
            }
        }
    }

    private var header: some View {
        TVDetailHeader(
            title: series.title,
            metadata: [
                series.yearLabel,
                String(localized: "\(series.seasonCount) Season"),
                series.runtimeLabel ?? "",
                series.genreLabel,
            ],
            certification: series.certification,
            overview: series.overview,
            information: information,
            message: message,
            isWorking: isActing
        ) {
            if let download {
                TVDownloadTag(item: download)
            } else {
                TVStateTag(series: series)
            }

            TVMonitoredTag(isMonitored: series.monitored)

            TVSeriesRating(series: series)
                .padding(.leading, 12)
        } actions: {
            HStack(spacing: 32) {
                Group {
                    Button {
                        Task { await perform(dispatchSearch) }
                    } label: {
                        Label("Automatic Search", systemImage: "magnifyingglass")
                    }
                    .focused($focusedAction, equals: .search)

                    Button {
                        Task { await perform(toggleMonitor) }
                    } label: {
                        TVMonitorLabel(isMonitored: series.monitored)
                            .labelStyle(.iconOnly)
                    }
                    .focused($focusedAction, equals: .monitor)

                    TVMediaMenu(edit: { presentingEdit = true }, delete: { presentingDelete = true })
                        .focused($focusedAction, equals: .more)
                }
                // not disabled while a request runs, the focus would leave the pressed button
                .fixedSize()
            }
            .tvDetailActions($focusedAction, last: lastAction)
        }
    }

    @ViewBuilder
    private var seasonsSection: some View {
        let seasons = self.seasons

        if !seasons.isEmpty {
            VStack(alignment: .leading, spacing: 24) {
                TVSeasonPicker(seasons: seasons, selection: $seasonNumber)

                if let season = selectedSeason {
                    seasonBar(season)
                    episodes(season)
                }
            }
            .padding(.bottom, 40)
            .onChange(of: seasonNumber) { seasonMessage = nil }
            // the latest season, also when a refresh removed the selected one
            .onChange(of: seasons.map(\.id), initial: true) { _, ids in
                if seasonNumber.map(ids.contains) != true {
                    seasonNumber = seasons.last { $0.seasonNumber != 0 }?.id ?? seasons.first?.id
                }
            }
        }
    }

    // a season only counts as monitored while its series is, as in Sonarr
    private func isMonitored(_ season: Season) -> Bool {
        series.monitored && season.monitored
    }

    private func seasonBar(_ season: Season) -> some View {
        // the buttons on the left, in line with the season pills and the episodes, as focus moves straight down
        HStack(spacing: 16) {
            Group {
                Button {
                    Task { await perform(in: season) { await dispatchSeasonSearch(season) } }
                } label: {
                    Label("Search Season", systemImage: "magnifyingglass")
                }

                Button {
                    releaseSearch = TVReleaseSearch(seasonId: season.id)
                } label: {
                    Label("Interactive Search", systemImage: "list.bullet")
                }

                Button {
                    Task { await perform(in: season) { await toggleMonitor(season) } }
                } label: {
                    Label(
                        isMonitored(season) ? "Unmonitor Season" : "Monitor Season",
                        systemImage: isMonitored(season) ? "bookmark.fill" : "bookmark"
                    )
                }
                // like on iOS, seasons of an unmonitored series can't be monitored
                .disabled(!series.monitored)
            }
            .fixedSize()
            .foregroundStyle(TVControlLabelStyle())

            if let progress = season.progressLabel {
                TVTag(label: progress, systemImage: "square.stack")
                    .padding(.leading, 16)
            }

            TVMonitoredTag(isMonitored: isMonitored(season))
                .padding(.leading, season.progressLabel == nil ? 16 : 0)

            TVStatusMessage(status: seasonMessage, isWorking: actingSeasons.contains(season.id))
                .padding(.leading, 8)

            Spacer(minLength: 0)
        }
        .focusSection()
    }

    @ViewBuilder
    private func episodes(_ season: Season) -> some View {
        // the episodes store is shared, it still holds the previous series until the fetch returns
        let episodes = instance.episodes.bySeasonId(season.id)
            .filter { $0.seriesId == series.id }
            .sorted { $0.episodeNumber < $1.episodeNumber }

        // as tall as the shelf, the page is scrolled to its bottom and the seasons above mustn't move
        if episodes.isEmpty, instance.episodes.isFetching {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: TVEpisodeShelf.height)
        } else if episodes.isEmpty, let error = instance.episodes.error {
            Text(error.errorDescriptionFallback)
                .foregroundStyle(.secondary)
                .frame(minHeight: TVEpisodeShelf.height)
        } else if episodes.isEmpty {
            Text("No Episodes")
                .foregroundStyle(.secondary)
                .frame(minHeight: TVEpisodeShelf.height)
        } else {
            TVEpisodeShelf(episodes: episodes, seriesMonitored: series.monitored) { episode in
                releaseSearch = TVReleaseSearch(seasonId: episode.seasonNumber, episodeId: episode.id)
            }
            // each season starts at its first episode
            .id(season.id)
        }
    }

    // regular seasons in order, specials last
    private var seasons: [Season] {
        series.seasons.sorted {
            if $0.seasonNumber == 0 { return false }
            if $1.seasonNumber == 0 { return true }
            return $0.seasonNumber < $1.seasonNumber
        }
    }

    private var selectedSeason: Season? {
        seasonNumber.flatMap { series.seasonById($0) }
    }

    private var information: [TVInformationItem] {
        [
            TVInformationItem(String(localized: "Network"), series.network),
            TVInformationItem(String(localized: "Status"), series.status.label),
            TVInformationItem(String(localized: "Episodes"), "\(series.episodeFileCount) / \(series.episodeCount)"),
            TVInformationItem(String(localized: "Next Airing"), series.nextAiring?.formatted(date: .abbreviated, time: .shortened)),
            TVInformationItem(String(localized: "File Size"), series.sizeLabel),
        ]
    }

    // the most advanced download of this series' episodes in the queue, if any
    private var download: QueueItem? {
        Queue.shared.download(of: instance.id) { $0.seriesId == series.id }
    }

    // waits for the background refreshes of the page, a press is never dropped
    private func perform(_ action: () async -> Void) async {
        // cleared, so a repeated action shows and announces its result again
        message = nil
        await tvPerform($isActing, after: instance.series.isWorking, action)
    }

    // tracked per season, so switching season neither shows nor blocks another season's action
    private func perform(in season: Season, _ action: () async -> Void) async {
        seasonMessage = nil

        let isActing = Binding(
            get: { actingSeasons.contains(season.id) },
            set: { if $0 { actingSeasons.insert(season.id) } else { actingSeasons.remove(season.id) } }
        )

        await tvPerform(isActing, after: instance.series.isWorking, action)
    }

    private func toggleMonitor() async {
        series.monitored.toggle()

        guard await instance.series.update(series) else {
            series.monitored.toggle()
            message = .error(instance.series.error.take()?.errorDescription)
            return
        }

        message = .monitored(series.monitored)
    }

    // Sonarr only stores a season's monitoring on the series, which is pushed back whole
    private func toggleMonitor(_ season: Season) async {
        guard let index = series.seasons.firstIndex(where: { $0.id == season.id }) else { return }

        let original = series.seasons[index].monitored
        series.seasons[index].monitored = !original

        guard await instance.series.push(series) else {
            series.seasons.revert(\.monitored, to: original, id: season.id)
            showSeasonMessage(.error(instance.series.error.take()?.errorDescription), for: season)
            return
        }

        showSeasonMessage(.monitored(!original), for: season)

        // monitoring a season changes the monitoring of its episodes too
        await instance.episodes.fetch(series)
    }

    private func dispatchSeasonSearch(_ season: Season) async {
        guard await instance.series.command(.seasonSearch(series.id, season: season.id)) else {
            showSeasonMessage(.error(instance.series.error.take()?.errorDescription), for: season)
            return
        }

        showSeasonMessage(TVStatus(String(localized: "Season Search Queued")), for: season)

        Telemetry.record(.seasonSearchDispatched)
    }

    // a late result of another season mustn't show under the selected one
    private func showSeasonMessage(_ status: TVStatus?, for season: Season) {
        if seasonNumber == season.id { seasonMessage = status }
    }

    private func deleteSeries(exclude: Bool, deleteFiles: Bool) async {
        let lookup = instance.lookup
        let tvdbId = series.tvdbId

        isClosing.wrappedValue = true

        guard await instance.series.delete(series, addExclusion: exclude, deleteFiles: deleteFiles) else {
            isClosing.wrappedValue = false
            presentingDelete = false
            message = .error(instance.series.error.take()?.errorDescription)
            return
        }

        await tvDismiss($presentingDelete, then: dismiss)

        // search results still list the series as added, refresh them once the page is gone
        if !lookup.isSearching, lookup.items?.contains(where: { $0.tvdbId == tvdbId }) == true {
            await lookup.search(query: lookup.searchedQuery, force: true)
        }
    }

    private func dispatchSearch() async {
        guard await instance.series.command(.seriesSearch(series.id)) else {
            message = .error(instance.series.error.take()?.errorDescription)
            return
        }

        message = TVStatus(String(localized: "Monitored Search Queued"))

        Telemetry.record(.seriesSearchDispatched)
    }
}
