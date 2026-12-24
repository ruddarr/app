import SwiftUI

/// Preview of a movie found through Radarr's lookup, with a form to add it to the library.
struct TVAddMovieView: View {
    @State var movie: Movie

    @Environment(RadarrInstance.self) private var instance

    @State private var presentingForm = false
    @State private var isAdding = false
    @State private var formError: String?
    @FocusState private var actionFocused: Bool

    @AppStorage("movieDefaults", store: dependencies.store) private var movieDefaults: MovieDefaults = .init()

    var body: some View {
        // once added, the movie is shown like any other movie of the library
        if let added = instance.movies.byTmdbId(movie.tmdbId) {
            TVMovieView(
                movie: instance.movies.byId(added.id),
                searchStarted: movie.monitored && movie.addOptions?.searchForMovie == true
            )
        } else {
            TVDetailPage(backdrop: movie.remoteFanart ?? movie.remotePoster) {
                TVDetailHeader(
                    title: movie.title,
                    metadata: [movie.yearLabel, movie.runtimeLabel ?? "", movie.genreLabel],
                    certification: movie.certification.flatMap { $0.isEmpty || $0 == "0" ? nil : $0 },
                    overview: movie.overview,
                    information: [
                        TVInformationItem(String(localized: "Studio"), movie.studio),
                        TVInformationItem(String(localized: "In Cinemas"), movie.inCinemas?.formatted(date: .abbreviated, time: .omitted)),
                        TVInformationItem(String(localized: "Digital Release"), movie.digitalRelease?.formatted(date: .abbreviated, time: .omitted)),
                    ]
                ) {
                    TVMovieRatings(movie: movie)
                } actions: {
                    Button {
                        formError = nil
                        presentingForm = true
                    } label: {
                        Label("Add Movie", systemImage: "plus")
                    }
                    .focused($actionFocused)
                }
            }
            .fullScreenCover(isPresented: $presentingForm) {
                form
            }
            .defaultFocus($actionFocused, true)
            .onAppear { actionFocused = true }
            .tvLoadsMetadata { await instance.fetchMetadata() }
        }
    }

    private var form: some View {
        TVMediaForm(
            title: movie.title,
            subtitle: movie.yearLabel,
            poster: movie.remotePoster,
            backdrop: movie.remoteFanart,
            actionTitle: String(localized: "Add Movie"),
            isWorking: isAdding,
            disabled: instance.qualityProfiles.isEmpty || instance.rootFolders.isEmpty,
            message: formError
        ) {
            // waits for the requests in flight rather than dropping the press
            Task {
                formError = nil
                await tvPerform($isAdding, after: instance.movies.isWorking) { await addMovie() }
            }
        } fields: {
            TVMovieFields(movie: $movie)
        }
        .onAppear(perform: selectDefaultValues)
        .onChange(of: instance.qualityProfiles, selectAvailableValues)
        .onChange(of: instance.rootFolders, selectAvailableValues)
    }

    // same defaults as `MovieForm` on iOS and macOS
    private func selectDefaultValues() {
        guard movie.addOptions == nil else { return }

        movie.addOptions = MovieAddOptions(monitor: movieDefaults.monitor)
        movie.monitored = movieDefaults.monitor != .none
        movie.qualityProfileId = movieDefaults.qualityProfile
        movie.minimumAvailability = movieDefaults.minimumAvailability
        movie.rootFolderPath = movieDefaults.rootFolder.untrailingSlashIt

        if ![.announced, .inCinemas, .released].contains(movie.minimumAvailability) {
            movie.minimumAvailability = .announced
        }

        selectAvailableValues()
    }

    // profiles and folders may still be loading when the form appears, the defaults are kept until then
    private func selectAvailableValues() {
        if let first = instance.qualityProfiles.first, !instance.qualityProfiles.contains(where: { $0.id == movie.qualityProfileId }) {
            movie.qualityProfileId = first.id
        }

        if let first = instance.rootFolders.first, !instance.rootFolders.contains(where: { $0.path?.untrailingSlashIt == movie.rootFolderPath }) {
            movie.rootFolderPath = first.path?.untrailingSlashIt
        }
    }

    private func addMovie() async {
        movieDefaults = .init(from: movie)

        // the form stays open on failure, with the error under its button
        guard await instance.movies.add(movie) else {
            formError = instance.movies.error?.errorDescription
            instance.movies.error = nil
            return
        }

        if let added = instance.movies.byTmdbId(movie.tmdbId) {
            instance.lookup.updateItem(added)
        }

        presentingForm = false

        Telemetry.record(.movieAdded, attributes: [
            "tmdb": movie.tmdbId,
            "imdb": movie.imdbId ?? 0,
        ])
    }
}

/// Preview of a series found through Sonarr's lookup, with a form to add it to the library.
struct TVAddSeriesView: View {
    @State var series: Series

    @Environment(SonarrInstance.self) private var instance

    @State private var presentingForm = false
    @State private var isAdding = false
    @State private var formError: String?
    @FocusState private var actionFocused: Bool

    @AppStorage("seriesDefaults", store: dependencies.store) private var seriesDefaults: SeriesDefaults = .init()

    var body: some View {
        // once added, the series is shown like any other series of the library
        if let added = instance.series.byTvdbId(series.tvdbId) {
            TVSeriesDetailView(series: instance.series.byId(added.id))
        } else {
            TVDetailPage(backdrop: series.remoteFanart ?? series.remotePoster) {
                TVDetailHeader(
                    title: series.title,
                    metadata: [series.yearLabel, series.runtimeLabel ?? "", series.genreLabel],
                    certification: series.certification.flatMap { $0.isEmpty ? nil : $0 },
                    overview: series.overview,
                    information: [
                        TVInformationItem(String(localized: "Network"), series.network),
                        TVInformationItem(String(localized: "Seasons"), series.seasonCount.formatted()),
                    ]
                ) {
                    // like the series page, and the movie page with its ratings
                    if let rating = series.ratings, rating.votes > 0, rating.value > 0 {
                        Label(rating.value.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                } actions: {
                    Button {
                        formError = nil
                        presentingForm = true
                    } label: {
                        Label("Add Series", systemImage: "plus")
                    }
                    .focused($actionFocused)
                }
            }
            .fullScreenCover(isPresented: $presentingForm) {
                form
            }
            .defaultFocus($actionFocused, true)
            .onAppear { actionFocused = true }
            .tvLoadsMetadata { await instance.fetchMetadata() }
        }
    }

    private var form: some View {
        TVMediaForm(
            title: series.title,
            subtitle: series.yearLabel,
            poster: series.remotePoster,
            backdrop: series.remoteFanart,
            actionTitle: String(localized: "Add Series"),
            isWorking: isAdding,
            disabled: instance.qualityProfiles.isEmpty || instance.rootFolders.isEmpty,
            message: formError
        ) {
            // waits for the requests in flight rather than dropping the press
            Task {
                formError = nil
                await tvPerform($isAdding, after: instance.series.isWorking) { await addSeries() }
            }
        } fields: {
            TVSeriesFields(series: $series)
        }
        .onAppear(perform: selectDefaultValues)
        .onChange(of: instance.qualityProfiles, selectAvailableValues)
        .onChange(of: instance.rootFolders, selectAvailableValues)
    }

    // same defaults as `SeriesForm` on iOS and macOS
    private func selectDefaultValues() {
        guard series.addOptions == nil else { return }

        series.addOptions = SeriesAddOptions(monitor: seriesDefaults.monitor)
        series.monitorNewItems = nil
        series.seasonFolder = seriesDefaults.seasonFolder
        series.qualityProfileId = seriesDefaults.qualityProfile
        series.rootFolderPath = seriesDefaults.rootFolder.untrailingSlashIt

        selectAvailableValues()
    }

    // profiles and folders may still be loading when the form appears, the defaults are kept until then
    private func selectAvailableValues() {
        if let first = instance.qualityProfiles.first, !instance.qualityProfiles.contains(where: { $0.id == series.qualityProfileId }) {
            series.qualityProfileId = first.id
        }

        if let first = instance.rootFolders.first, !instance.rootFolders.contains(where: { $0.path?.untrailingSlashIt == series.rootFolderPath }) {
            series.rootFolderPath = first.path?.untrailingSlashIt
        }
    }

    private func addSeries() async {
        seriesDefaults = .init(from: series)

        // the form stays open on failure, with the error under its button
        guard await instance.series.add(series) else {
            formError = instance.series.error?.errorDescription
            instance.series.error = nil
            return
        }

        if let added = instance.series.byTvdbId(series.tvdbId) {
            instance.lookup.updateItem(added)
        }

        presentingForm = false

        Telemetry.record(.seriesAdded, attributes: [
            "tmdb": series.tmdbId ?? 0,
            "imdb": series.imdbId ?? 0,
        ])
    }
}
