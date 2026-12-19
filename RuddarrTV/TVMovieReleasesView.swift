import SwiftUI

/// Interactive search: the releases indexers return for a movie, to grab one by hand.
struct TVMovieReleasesView: View {
    let movie: Movie

    @Environment(RadarrInstance.self) private var instance
    @Environment(\.dismiss) private var dismiss

    @State private var selection: MovieRelease?
    @State private var message: String?

    var body: some View {
        content
            .navigationTitle(movie.title)
            .task {
                await instance.releases.search(movie)
            }
            .confirmationDialog(
                selection?.title ?? "",
                isPresented: Binding(get: { selection != nil }, set: { if !$0 { selection = nil } }),
                titleVisibility: .visible,
                presenting: selection
            ) { release in
                Button("Grab Release") {
                    Task { await grab(release) }
                }

                Button("Cancel", role: .cancel) { }
            } message: { release in
                if release.rejected {
                    Text(release.rejections.joined(separator: "\n"))
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let releases = instance.releases

        if releases.isSearching {
            VStack(spacing: 32) {
                ProgressView()
                Text("Searching indexers…")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = releases.error {
            TVErrorView(error: error)
        } else if releases.items.isEmpty {
            ContentUnavailableView(
                "No Releases",
                systemImage: "slash.circle",
                description: Text("Indexers returned no releases for this movie.")
            )
        } else {
            List {
                Section {
                    ForEach(sortedReleases) { release in
                        Button {
                            selection = release
                        } label: {
                            TVReleaseRow(release: release)
                        }
                        .disabled(!release.downloadAllowed || instance.movies.isWorking)
                    }
                } header: {
                    HStack {
                        Text("\(sortedReleases.count) Releases")
                        Spacer()
                        TVStatusMessage(message: message)
                    }
                }
            }
        }
    }

    // same order as the default sort on iOS and macOS: Radarr's own ranking
    private var sortedReleases: [MovieRelease] {
        MovieReleaseSort().filterAndSortItems(instance.releases.items, movie)
    }

    private func grab(_ release: MovieRelease) async {
        // releases Radarr can't match to the movie need its id to be grabbed anyway
        guard await instance.movies.download(
            guid: release.guid,
            indexerId: release.indexerId,
            movieId: release.rejected ? movie.id : nil
        ) else {
            message = instance.movies.error?.errorDescription
            instance.movies.error = nil
            return
        }

        Telemetry.record(.movieDownloaded)

        // the movie page shows the download once the queue picks it up
        await Queue.shared.fetchTasks()
        dismiss()
    }
}

private struct TVReleaseRow: View {
    let release: MovieRelease

    var body: some View {
        HStack(alignment: .center, spacing: 32) {
            VStack(alignment: .leading, spacing: 8) {
                Text(release.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(2)

                Text(details.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if release.rejected, let reason = release.rejections.first {
                    Label(reason, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 8) {
                Text(release.qualityLabel)
                    .font(.callout.weight(.semibold))

                if release.customFormatScore != 0 {
                    Text(release.scoreLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private var details: [String] {
        [
            release.sizeLabel,
            release.ageLabel,
            release.typeLabel,
            release.indexerLabel,
            release.languageLabel,
        ]
    }
}
