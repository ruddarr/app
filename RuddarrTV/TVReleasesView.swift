import SwiftUI

/// A release as the release list shows it, from Radarr or Sonarr.
struct TVReleaseItem: Identifiable {
    let id: String
    let title: String
    let details: [String]
    let quality: String
    let score: String?
    let rejections: [String]
    /// Unset when the release can't be matched to the media, it can still be grabbed by forcing the match.
    let downloadAllowed: Bool
    /// Confirmation shown before grabbing a release that can't be matched.
    let unmatchedMessage: String
}

/// Interactive search: the releases indexers return, to grab one by hand.
struct TVReleasesList: View {
    let title: String
    let isSearching: Bool
    let error: API.Error?
    let items: [TVReleaseItem]
    /// Read live while a grab waits for the requests in flight.
    let isWorking: () -> Bool
    /// Grabs a release, forcing its match when asked, and returns an error message on failure.
    let grab: (TVReleaseItem, _ force: Bool) async -> String?

    @Environment(\.dismiss) private var dismiss

    @State private var selection: TVReleaseItem?
    @State private var message: String?
    @State private var isGrabbing = false

    var body: some View {
        content
            .confirmationDialog(
                selection?.title ?? "",
                isPresented: Binding(get: { selection != nil }, set: { if !$0 { selection = nil } }),
                titleVisibility: .visible,
                presenting: selection
            ) { release in
                Button("Grab Release") {
                    Task { await tvPerform($isGrabbing, after: isWorking()) { await grab(release) } }
                }

                Button("Cancel", role: .cancel) { }
            } message: { release in
                if !release.downloadAllowed {
                    Text(release.unmatchedMessage)
                } else if !release.rejections.isEmpty {
                    Text(release.rejections.joined(separator: "\n"))
                }
            }
            .overlay {
                // backed like a system HUD, to stand out over the rows
                if isGrabbing {
                    ProgressView()
                        .padding(40)
                        .background(.regularMaterial, in: .rect(cornerRadius: 24))
                }
            }
            // an alert, as the list header holding a message may have scrolled away
            .alert(
                Text(verbatim: message ?? ""),
                isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })
            ) { }
    }

    @ViewBuilder
    private var content: some View {
        if isSearching || error != nil || items.isEmpty {
            placeholder
                // also hands the focus to the first release once they arrive
                .tvPageFocus()
        } else {
            List {
                Section {
                    ForEach(items) { release in
                        // not disabled while grabbing, the focus would leave the row
                        Button {
                            if !isGrabbing { selection = release }
                        } label: {
                            TVReleaseRow(release: release)
                        }
                    }
                } header: {
                    HStack {
                        Text("Releases")
                        Text(items.count.formatted())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if isSearching {
            VStack(spacing: 32) {
                ProgressView()
                Text("Searching...")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error {
            TVErrorView(error: error)
        } else {
            ContentUnavailableView(
                "No Releases Found",
                systemImage: "slash.circle",
                description: Text("No releases found for \"\(title)\".")
            )
        }
    }

    private func grab(_ release: TVReleaseItem) async {
        if let error = await grab(release, !release.downloadAllowed) {
            message = error
            return
        }

        // the detail page shows the download once the queue picks it up
        await Queue.shared.fetchTasks()
        dismiss()
    }
}

private struct TVReleaseRow: View {
    let release: TVReleaseItem

    var body: some View {
        HStack(alignment: .center, spacing: 32) {
            VStack(alignment: .leading, spacing: 8) {
                Text(release.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(2)

                Text(release.details.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let reason = release.rejections.first {
                    TVWarningLabel(text: reason)
                        .font(.caption)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 8) {
                Text(release.quality)
                    .font(.callout.weight(.semibold))

                if let score = release.score {
                    Text(score)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 8)
    }
}

struct TVMovieReleasesView: View {
    let movie: Movie

    @Environment(RadarrInstance.self) private var instance

    // the releases of the previous search stay in the store until this one starts
    @State private var hasStarted = false

    var body: some View {
        TVReleasesList(
            title: movie.title,
            isSearching: !hasStarted || instance.releases.isSearching,
            error: instance.releases.error,
            // same order as the default sort on iOS and macOS: Radarr's own ranking
            items: MovieReleaseSort().filterAndSortItems(instance.releases.items, movie).map(\.tvItem),
            isWorking: { instance.movies.isWorking },
            grab: { release, force in
                guard let item = instance.releases.items.first(where: { $0.guid == release.id }) else { return nil }

                guard await instance.movies.download(
                    guid: item.guid,
                    indexerId: item.indexerId,
                    movieId: force ? movie.id : nil
                ) else {
                    defer { instance.movies.error = nil }
                    return instance.movies.error?.errorDescription
                }

                Telemetry.record(.movieDownloaded)
                return nil
            }
        )
        .navigationTitle(movie.title)
        .task {
            hasStarted = true
            await instance.releases.search(movie)
        }
    }
}

struct TVSeriesReleasesView: View {
    let series: Series
    var seasonId: Season.ID?
    var episodeId: Episode.ID?

    @Environment(SonarrInstance.self) private var instance

    // the releases of the previous search stay in the store until this one starts
    @State private var hasStarted = false

    var body: some View {
        TVReleasesList(
            title: series.title,
            isSearching: !hasStarted || instance.releases.isSearching,
            error: instance.releases.error,
            // same order as the default sort on iOS and macOS: Sonarr's own ranking
            items: SeriesReleaseSort().filterAndSortItems(instance.releases.items, series).map(\.tvItem),
            isWorking: { instance.series.isWorking },
            grab: { release, force in
                guard let item = instance.releases.items.first(where: { $0.guid == release.id }) else { return nil }

                guard await instance.series.download(
                    guid: item.guid,
                    indexerId: item.indexerId,
                    seriesId: force ? series.id : nil,
                    seasonId: force ? seasonId : nil,
                    episodeId: force ? episodeId : nil
                ) else {
                    defer { instance.series.error = nil }
                    return instance.series.error?.errorDescription
                }

                Telemetry.record(item.fullSeason ? .seasonDownloaded : .episodeDownloaded)
                return nil
            }
        )
        .navigationTitle(series.title)
        .task {
            hasStarted = true
            await instance.releases.search(series, seasonId, episodeId)
        }
    }
}

private extension MovieRelease {
    var tvItem: TVReleaseItem {
        TVReleaseItem(
            id: guid,
            title: title,
            details: [sizeLabel, ageLabel, typeLabel, indexerLabel, languageLabel],
            quality: qualityLabel,
            score: customFormatScore != 0 ? scoreLabel : nil,
            rejections: rejections,
            downloadAllowed: downloadAllowed,
            unmatchedMessage: String(
                localized: "The release for this movie could not be determined and it may not import automatically. Do you want to grab \"\(title)\"?"
            )
        )
    }
}

private extension SeriesRelease {
    var tvItem: TVReleaseItem {
        TVReleaseItem(
            id: guid,
            title: title,
            details: [sizeLabel, ageLabel, typeLabel, indexerLabel, languageLabel],
            quality: qualityLabel,
            score: customFormatScore != 0 ? scoreLabel : nil,
            rejections: rejections,
            downloadAllowed: downloadAllowed,
            unmatchedMessage: String(
                localized: "The release for this series/episode could not be determined and it may not import automatically. Do you want to grab \"\(title)\"?"
            )
        )
    }
}
