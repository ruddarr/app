import SwiftUI

struct TVSeriesDetailView: View {
    @Binding var series: Series

    @Environment(SonarrInstance.self) private var instance
    @Environment(\.dismiss) private var dismiss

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
    @FocusState private var actionFocused: Bool

    // what an interactive search looks for: a season pack or a single episode
    private struct TVReleaseSearch: Hashable {
        var seasonId: Season.ID?
        var episodeId: Episode.ID?
    }

    var body: some View {
        TVDetailPage(backdrop: series.remoteFanart ?? series.remotePoster, heroHeight: 0.92) {
            header
                // also when moving up from the seasons, rather than onto the overview or another action
                .defaultFocus($actionFocused, true, priority: .userInitiated)
        } content: {
            seasonsSection
        }
        .task {
            // pages pushed from the Top Shelf leave the focus on the hidden tab bar
            if !hasFocusedAction {
                hasFocusedAction = true
                actionFocused = true
            }

            await instance.episodes.maybeFetch(series)
            _ = await instance.series.get(series, silent: true)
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
            certification: series.certification.flatMap { $0.isEmpty || $0 == "0" ? nil : $0 },
            overview: series.overview,
            information: information,
            message: message,
            isWorking: isActing
        ) {
            if let download {
                TVDownloadTag(item: download)
            } else {
                TVTag(label: series.stateLabel, systemImage: stateIcon, tint: stateTint)
            }

            TVTag(
                label: series.monitored ? String(localized: "Monitored") : String(localized: "Unmonitored"),
                systemImage: series.monitored ? "bookmark.fill" : "bookmark.slash"
            )

            if let rating = series.ratings, rating.votes > 0, rating.value > 0 {
                Label(rating.value.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 12)
            }
        } actions: {
            Group {
                Button {
                    Task { await perform(dispatchSearch) }
                } label: {
                    Label("Automatic Search", systemImage: "magnifyingglass")
                }
                .focused($actionFocused)

                Button {
                    Task { await perform(toggleMonitor) }
                } label: {
                    Label(
                        series.monitored ? "Unmonitor" : "Monitor",
                        systemImage: series.monitored ? "bookmark.fill" : "bookmark"
                    )
                    .labelStyle(.iconOnly)
                }

                TVMediaMenu(edit: { presentingEdit = true }, delete: { presentingDelete = true })
            }
            // not disabled while a request runs, the focus would leave the pressed button
            .fixedSize()
        }
    }

    @ViewBuilder
    private var seasonsSection: some View {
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

            TVTag(
                label: isMonitored(season) ? String(localized: "Monitored") : String(localized: "Unmonitored"),
                systemImage: isMonitored(season) ? "bookmark.fill" : "bookmark.slash"
            )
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

        if episodes.isEmpty, instance.episodes.isFetching {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: TVEpisodeCard.size.height)
        } else if episodes.isEmpty, let error = instance.episodes.error {
            Text(error.errorDescription ?? String(localized: "Something Went Wrong"))
                .foregroundStyle(.secondary)
                .frame(minHeight: TVEpisodeCard.size.height)
        } else if episodes.isEmpty {
            Text("No Episodes")
                .foregroundStyle(.secondary)
                .frame(minHeight: TVEpisodeCard.size.height)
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
        seasons.first { $0.id == seasonNumber }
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
        Queue.shared.active
            .filter { $0.seriesId == series.id && $0.instanceId == instance.id }
            .max { $0.queueStatus < $1.queueStatus }
    }

    private var stateIcon: String {
        if series.isDownloaded { return "checkmark.circle.fill" }
        if series.isWaiting { return "clock.fill" }
        if series.monitored { return "exclamationmark.circle.fill" }
        return "minus.circle.fill"
    }

    private var stateTint: Color {
        if series.isDownloaded { return .green }
        if series.isWaiting { return .blue }
        if series.monitored { return .orange }
        return .secondary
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
            message = .error(instance.series.error?.errorDescription)
            instance.series.error = nil
            return
        }

        message = TVStatus(series.monitored ? String(localized: "Monitored") : String(localized: "Unmonitored"))
    }

    // Sonarr only stores a season's monitoring on the series, which is pushed back whole
    private func toggleMonitor(_ season: Season) async {
        guard let index = series.seasons.firstIndex(where: { $0.id == season.id }) else { return }

        let original = series.seasons[index].monitored
        series.seasons[index].monitored = !original

        guard await instance.series.push(series) else {
            series.seasons.revert(\.monitored, to: original, id: season.id)
            showSeasonMessage(.error(instance.series.error?.errorDescription), for: season)
            instance.series.error = nil
            return
        }

        showSeasonMessage(TVStatus(!original ? String(localized: "Monitored") : String(localized: "Unmonitored")), for: season)

        // monitoring a season changes the monitoring of its episodes too
        await instance.episodes.fetch(series)
    }

    private func dispatchSeasonSearch(_ season: Season) async {
        guard await instance.series.command(.seasonSearch(series.id, season: season.id)) else {
            showSeasonMessage(.error(instance.series.error?.errorDescription), for: season)
            instance.series.error = nil
            return
        }

        showSeasonMessage(TVStatus(String(localized: "Season Search Queued")), for: season)
    }

    // a late result of another season mustn't show under the selected one
    private func showSeasonMessage(_ status: TVStatus?, for season: Season) {
        if seasonNumber == season.id { seasonMessage = status }
    }

    private func deleteSeries(exclude: Bool, deleteFiles: Bool) async {
        let lookup = instance.lookup
        let tvdbId = series.tvdbId

        guard await instance.series.delete(series, addExclusion: exclude, deleteFiles: deleteFiles) else {
            presentingDelete = false
            message = .error(instance.series.error?.errorDescription)
            instance.series.error = nil
            return
        }

        // leave the page once the sheet has closed, popping both at once may be ignored
        presentingDelete = false
        try? await Task.sleep(for: .milliseconds(400))
        dismiss()

        // search results still list the series as added, refresh them once the page is gone
        if !lookup.isSearching, lookup.items?.contains(where: { $0.tvdbId == tvdbId }) == true {
            let query = lookup.searchedQuery
            lookup.searchedQuery = ""
            await lookup.search(query: query)
        }
    }

    private func dispatchSearch() async {
        guard await instance.series.command(.seriesSearch(series.id)) else {
            message = .error(instance.series.error?.errorDescription)
            instance.series.error = nil
            return
        }

        message = TVStatus(String(localized: "Monitored Search Queued"))
    }
}

/// Row of season pills; like the Apple TV app, the selection follows the focus.
struct TVSeasonPicker: View {
    let seasons: [Season]
    @Binding var selection: Season.ID?

    @FocusState private var focused: Season.ID?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 16) {
                ForEach(seasons) { season in
                    Button {
                        selection = season.id
                    } label: {
                        Text(season.label)
                    }
                    .buttonStyle(TVPillButtonStyle(isSelected: selection == season.id))
                    .focused($focused, equals: season.id)
                    .accessibilityAddTraits(selection == season.id ? .isSelected : [])
                }
            }
            .padding(.vertical, 16)
        }
        .scrollClipDisabled()
        .focusSection()
        // entering the row from above or below lands on the selected season, any other would select it
        .defaultFocus($focused, selection, priority: .userInitiated)
        .onChange(of: focused) {
            if let focused { selection = focused }
        }
    }
}
