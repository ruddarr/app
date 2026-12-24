import SwiftUI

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

/// Horizontal shelf of episode cards, pressing a card shows the full episode overview.
struct TVEpisodeShelf: View {
    let episodes: [Episode]
    let seriesMonitored: Bool
    let manualSearch: (Episode) -> Void

    static let padding: CGFloat = 24
    static let height = TVEpisodeCard.size.height + padding * 2

    @State private var selection: Episode?
    @State private var lastFocused: Episode.ID?
    /// The episode whose releases were pushed from its sheet, focused again when they're closed.
    @State private var searchedEpisode: Episode.ID?
    @FocusState private var focused: Episode.ID?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 40) {
                ForEach(episodes) { episode in
                    Button {
                        selection = episode
                    } label: {
                        TVEpisodeCard(episode: episode, seriesMonitored: seriesMonitored)
                    }
                    .buttonStyle(.card)
                    .focused($focused, equals: episode.id)
                }
            }
            .padding(.vertical, Self.padding)
        }
        .scrollClipDisabled()
        .focusSection()
        // coming back to the shelf returns to the last episode, not the one under the season buttons
        .defaultFocus($focused, lastFocused ?? episodes.first?.id, priority: .userInitiated)
        .onChange(of: focused) {
            if let focused { lastFocused = focused }
        }
        .onAppear {
            // the releases were pushed once the sheet was gone, when nothing held the focus to restore
            if let searchedEpisode {
                focused = searchedEpisode
                self.searchedEpisode = nil
            }
        }
        .sheet(item: $selection) { episode in
            TVEpisodeSheet(episodeId: episode.id, seriesMonitored: seriesMonitored) {
                selection = nil

                // the release list is pushed on the series page, once the sheet is gone
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    searchedEpisode = episode.id
                    manualSearch(episode)
                }
            }
        }
    }
}

struct TVEpisodeCard: View {
    let episode: Episode
    /// Episodes of an unmonitored series read as unmonitored, like in its sheet.
    var seriesMonitored = true

    static let size = CGSize(width: 540, height: 300)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(episode.episodeLabel)
                    .monospacedDigit()

                if episode.isPremiere {
                    Text(episode.premiereLabel)
                } else if episode.isSpecial {
                    Text(episode.specialLabel)
                }

                Spacer()

                Image(systemName: status.icon)
                    .foregroundStyle(status.tint)
                    .accessibilityLabel(status.label)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)

            Text(episode.titleLabel)
                .font(.headline)
                .lineLimit(2)

            if let overview = episode.overview, !overview.isEmpty {
                Text(overview)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            Spacer(minLength: 0)

            Text([episode.airDateLabel, episode.runtimeLabel].compactMap { $0 }.joined(separator: " · "))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(28)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    }

    private var status: (icon: String, tint: Color, label: String) {
        if episode.isDownloaded { return ("checkmark.circle.fill", .green, episode.stateLabel) }
        if !seriesMonitored || !episode.monitored { return ("bookmark.slash", .secondary, String(localized: "Unmonitored")) }
        if episode.isMissing { return ("exclamationmark.circle.fill", .orange, episode.stateLabel) }
        return ("clock", .secondary, episode.stateLabel)
    }
}

/// An episode's overview with its monitoring and a search, opened from the episode shelf.
struct TVEpisodeSheet: View {
    let episodeId: Episode.ID
    let seriesMonitored: Bool
    let manualSearch: () -> Void

    @Environment(SonarrInstance.self) private var instance

    @State private var message: TVStatus?
    @State private var isActing = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        // read from the store, so monitoring changes show right away
        if let episode = instance.episodes.items.first(where: { $0.id == episodeId }) {
            VStack(alignment: .leading, spacing: 40) {
                TVTextSheet(
                    title: episode.titleLabel,
                    subtitle: [episode.episodeLabel, episode.airDateTimeLabel, episode.stateLabel].joined(separator: " · "),
                    text: episode.overview ?? ""
                )

                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 32) {
                        Button {
                            Task { await perform(after: instance.series.isWorking) { await dispatchSearch(episode) } }
                        } label: {
                            Label("Automatic Search", systemImage: "magnifyingglass")
                        }
                        .focused($searchFocused)

                        Button {
                            manualSearch()
                        } label: {
                            Label("Interactive Search", systemImage: "list.bullet")
                        }

                        Button {
                            Task { await perform(after: isUpdatingEpisodes) { await toggleMonitor(episode) } }
                        } label: {
                            Label(
                                // like seasons, episodes of an unmonitored series read as unmonitored
                                seriesMonitored && episode.monitored ? "Unmonitor" : "Monitor",
                                systemImage: seriesMonitored && episode.monitored ? "bookmark.fill" : "bookmark"
                            )
                        }
                        .disabled(!seriesMonitored)
                    }
                    .fixedSize()
                    .foregroundStyle(TVControlLabelStyle())

                    TVStatusMessage(status: message, isWorking: isActing)
                }
                .padding(.horizontal, 60)
                .padding(.bottom, 60)
            }
            // open on the actions rather than on the overview, which has no visible focus
            .defaultFocus($searchFocused, true)
        }
    }

    // a fetch would overwrite the new state and share its error with the request
    private var isUpdatingEpisodes: Bool {
        instance.episodes.isFetching || instance.episodes.isMonitoring != 0
    }

    // waits for the background refreshes of the page, a press is never dropped
    private func perform(after isBusy: @autoclosure () -> Bool, _ action: () async -> Void) async {
        // cleared, so a repeated action shows and announces its result again
        message = nil
        await tvPerform($isActing, after: isBusy(), action)
    }

    private func toggleMonitor(_ episode: Episode) async {
        guard let index = instance.episodes.items.firstIndex(where: { $0.id == episode.id }) else { return }

        let original = episode.monitored
        instance.episodes.items[index].monitored = !original

        guard await instance.episodes.monitor([episode.id], !original) else {
            instance.episodes.items.revert(\.monitored, to: original, id: episode.id)
            message = .error(instance.episodes.error?.errorDescription)
            instance.episodes.error = nil
            return
        }

        message = TVStatus(!original ? String(localized: "Monitored") : String(localized: "Unmonitored"))
    }

    private func dispatchSearch(_ episode: Episode) async {
        guard await instance.series.command(.episodeSearch([episode.id])) else {
            message = .error(instance.series.error?.errorDescription)
            instance.series.error = nil
            return
        }

        message = TVStatus(String(localized: "Episode Search Queued"))

        Telemetry.record(.episodeSearchDispatched)
    }
}
