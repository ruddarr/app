import SwiftUI

/// Preview of a movie found through Radarr's lookup, with a form to add it to the library.
struct TVAddMovieView: View {
    @State var movie: Movie

    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var instance

    @State private var presentingForm = false
    @State private var message: String?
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
                        presentingForm = true
                    } label: {
                        Label("Add Movie", systemImage: "plus")
                    }
                    .focused($actionFocused)

                    TVStatusMessage(message: message)
                        .padding(.leading, 8)
                }
            }
            .fullScreenCover(isPresented: $presentingForm) {
                form
            }
            .defaultFocus($actionFocused, true)
            .onAppear { actionFocused = true }
            .task {
                if let model = await instance.fetchMetadata() {
                    settings.saveInstanceMetadata(model)
                }
            }
        }
    }

    private var form: some View {
        TVAddForm(
            title: movie.title,
            subtitle: movie.yearLabel,
            poster: movie.remotePoster,
            backdrop: movie.remoteFanart,
            actionTitle: String(localized: "Add Movie"),
            isWorking: instance.movies.isWorking,
            disabled: instance.qualityProfiles.isEmpty || instance.rootFolders.isEmpty
        ) {
            Task { await addMovie() }
        } fields: {
            fields
        }
        .onAppear(perform: selectDefaultValues)
        .onChange(of: instance.qualityProfiles.count + instance.rootFolders.count, selectAvailableValues)
    }

    @ViewBuilder
    private var fields: some View {
        TVFormPicker(
            title: String(localized: "Monitor"),
            selection: monitor,
            options: MovieMonitorType.allCases.map { ($0, $0.label) }
        )

        TVFormPicker(
            title: String(localized: "Minimum Availability"),
            selection: $movie.minimumAvailability,
            options: [MovieStatus.announced, .inCinemas, .released].map { ($0, $0.label) }
        )

        TVFormPicker(
            title: String(localized: "Quality Profile"),
            selection: $movie.qualityProfileId,
            options: instance.qualityProfiles.map { ($0.id, $0.name) }
        )

        if instance.rootFolders.count > 1 {
            TVFormPicker(
                title: String(localized: "Root Folder"),
                selection: $movie.rootFolderPath,
                options: instance.rootFolders.map { ($0.path?.untrailingSlashIt, $0.label) }
            )
        }

        if !instance.tags.isEmpty {
            TVTagsMenu(selection: $movie.tags, tags: instance.tags)
        }

        Toggle("Start Search", isOn: searchForMovie)
            .disabled(!movie.monitored)
    }

    private var monitor: Binding<MovieMonitorType> {
        Binding(
            get: { movie.addOptions?.monitor ?? .movieOnly },
            set: { type in
                movie.addOptions?.monitor = type
                movie.monitored = type != .none

                if type == .none {
                    movie.addOptions?.searchForMovie = false
                }
            }
        )
    }

    private var searchForMovie: Binding<Bool> {
        Binding(
            get: { movie.addOptions?.searchForMovie ?? false },
            set: { movie.addOptions?.searchForMovie = $0 }
        )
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

    // profiles and folders may still be loading when the form appears
    private func selectAvailableValues() {
        if !instance.qualityProfiles.contains(where: { $0.id == movie.qualityProfileId }) {
            movie.qualityProfileId = instance.qualityProfiles.first?.id ?? 0
        }

        if !instance.rootFolders.contains(where: { $0.path?.untrailingSlashIt == movie.rootFolderPath }) {
            movie.rootFolderPath = instance.rootFolders.first?.path?.untrailingSlashIt
        }
    }

    private func addMovie() async {
        movieDefaults = .init(from: movie)

        guard await instance.movies.add(movie) else {
            presentingForm = false
            message = instance.movies.error?.errorDescription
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

    @Environment(AppSettings.self) private var settings
    @Environment(SonarrInstance.self) private var instance

    @State private var presentingForm = false
    @State private var message: String?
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
                    EmptyView()
                } actions: {
                    Button {
                        presentingForm = true
                    } label: {
                        Label("Add Series", systemImage: "plus")
                    }
                    .focused($actionFocused)

                    TVStatusMessage(message: message)
                        .padding(.leading, 8)
                }
            }
            .fullScreenCover(isPresented: $presentingForm) {
                form
            }
            .defaultFocus($actionFocused, true)
            .onAppear { actionFocused = true }
            .task {
                if let model = await instance.fetchMetadata() {
                    settings.saveInstanceMetadata(model)
                }
            }
        }
    }

    private var form: some View {
        TVAddForm(
            title: series.title,
            subtitle: series.yearLabel,
            poster: series.remotePoster,
            backdrop: series.remoteFanart,
            actionTitle: String(localized: "Add Series"),
            isWorking: instance.series.isWorking,
            disabled: instance.qualityProfiles.isEmpty || instance.rootFolders.isEmpty
        ) {
            Task { await addSeries() }
        } fields: {
            fields
        }
        .onAppear(perform: selectDefaultValues)
        .onChange(of: instance.qualityProfiles.count + instance.rootFolders.count, selectAvailableValues)
    }

    @ViewBuilder
    private var fields: some View {
        TVFormPicker(
            title: String(localized: "Monitor"),
            selection: monitor,
            options: SeriesMonitorType.allCases
                .filter { ![.unknown, .latestSeason, .skip].contains($0) }
                .map { ($0, $0.label) }
        )

        TVFormPicker(
            title: String(localized: "Quality Profile"),
            selection: $series.qualityProfileId,
            options: instance.qualityProfiles.map { (Optional($0.id), $0.name) }
        )

        TVFormPicker(
            title: String(localized: "Series Type"),
            selection: $series.seriesType,
            options: SeriesType.allCases.map { ($0, $0.label) }
        )

        Toggle("Season Folders", isOn: $series.seasonFolder)

        if !instance.tags.isEmpty {
            TVTagsMenu(selection: $series.tags, tags: instance.tags)
        }

        if instance.rootFolders.count > 1 {
            TVFormPicker(
                title: String(localized: "Root Folder"),
                selection: $series.rootFolderPath,
                options: instance.rootFolders.map { ($0.path?.untrailingSlashIt, $0.label) }
            )
        }

        TVFormPicker(
            title: String(localized: "Start Search"),
            selection: search,
            options: SeriesSearchType.allCases.map { ($0, $0.label) }
        )
        .disabled(series.addOptions?.monitor == SeriesMonitorType.none)
    }

    private var monitor: Binding<SeriesMonitorType> {
        Binding(
            get: { series.addOptions?.monitor ?? .none },
            set: { type in
                series.addOptions?.monitor = type

                if type == .none {
                    series.addOptions?.search = .none
                }
            }
        )
    }

    private var search: Binding<SeriesSearchType> {
        Binding(
            get: { series.addOptions?.search ?? .none },
            set: { series.addOptions?.search = $0 }
        )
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

    // profiles and folders may still be loading when the form appears
    private func selectAvailableValues() {
        if !instance.qualityProfiles.contains(where: { $0.id == series.qualityProfileId }) {
            series.qualityProfileId = instance.qualityProfiles.first?.id ?? 0
        }

        if !instance.rootFolders.contains(where: { $0.path?.untrailingSlashIt == series.rootFolderPath }) {
            series.rootFolderPath = instance.rootFolders.first?.path?.untrailingSlashIt
        }
    }

    private func addSeries() async {
        seriesDefaults = .init(from: series)

        guard await instance.series.add(series) else {
            presentingForm = false
            message = instance.series.error?.errorDescription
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
