import SwiftUI

struct MoviesDestination: View {
    var path: MoviesPath

    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var instance
    @Environment(SonarrInstance.self) private var sonarrInstance

    var body: some View {
        switch path {
        case .search(let query):
            MovieSearchView(searchQuery: query)
                .environment(instance)
                .environment(sonarrInstance)
                .environment(settings)
        case .preview(let data):
            if let data, let movie = try? JSONDecoder().decode(Movie.self, from: data) {
                MoviePreviewView(movie: movie)
                    .environment(instance)
                    .environment(settings)
            }
        case .movie(let id):
            MovieView(movie: instance.movies.byId(id))
                .environment(instance)
                .environment(settings)
        case .edit(let id):
            MovieEditView(movie: instance.movies.byId(id))
                .environment(instance)
                .environment(settings)
        case .releases(let id):
            MovieReleasesView(movie: instance.movies.byId(id))
                .environment(instance)
                .environment(settings)
        case .metadata(let id):
            MovieMetadataView(movie: instance.movies.byId(id))
                .environment(instance)
                .environment(settings)
        }
    }
}

struct SeriesDestination: View {
    var path: SeriesPath
    var navigate: (SeriesPath) -> Void = { dependencies.router.seriesPath.append($0) }

    @Environment(AppSettings.self) private var settings
    @Environment(SonarrInstance.self) private var instance
    @Environment(RadarrInstance.self) private var radarrInstance

    var body: some View {
        switch path {
        case .search(let query):
            SeriesSearchView(searchQuery: query)
                .environment(instance)
                .environment(radarrInstance)
                .environment(settings)
        case .preview(let data):
            if let data, let series = try? JSONDecoder().decode(Series.self, from: data) {
                SeriesPreviewView(series: series)
                    .environment(instance)
                    .environment(settings)
            }
        case .series(let id):
            SeriesDetailView(series: instance.series.byId(id))
                .environment(instance)
                .environment(settings)
        case .edit(let id):
            SeriesEditView(series: instance.series.byId(id))
                .environment(instance)
                .environment(settings)
        case .releases(let id, let season, let episode):
            SeriesReleasesView(
                series: instance.series.byId(id),
                seasonId: season,
                episodeId: episode
            )
            .environment(instance)
            .environment(settings)
        case .season(let id, let season, let episode):
            SeasonView(
                series: instance.series.byId(id),
                seasonId: season,
                navigate: navigate,
                jumpToEpisode: episode
            )
                .environment(instance)
                .environment(settings)
        case .episode(let id, let episode):
            EpisodeView(series: instance.series.byId(id), episodeId: episode)
                .environment(instance)
                .environment(settings)
        }
    }
}

struct BooksDestination: View {
    var path: BooksPath

    @AppStorage("bookSort", store: dependencies.store) private var sort: BookSort = .init()

    @Environment(AppSettings.self) private var settings
    @Environment(ChaptarrInstance.self) private var instance

    var body: some View {
        switch path {
        case .search(let query):
            BookSearchView(searchQuery: query)
                .environment(instance)
        case .preview(let data):
            if let data, let book = try? JSONDecoder().decode(Book.self, from: data) {
                BookPreviewView(book: book)
                    .environment(instance)
                    .environment(settings)
            }
        case .book(let id):
            if let book = instance.books.binding(for: id) {
                BookView(book: book)
                    .environment(instance)
                    .environment(settings)
            }
        case .releases(let id):
            if let book = instance.books.byId(id) {
                BookReleasesView(book: book)
                    .environment(instance)
                    .environment(settings)
            }
        case .author(let id):
            if let author = instance.books.authors.first(where: { $0.id == id }) {
                AuthorView(author: author)
                    .environment(instance)
                    .environment(settings)
            }
        case .editAuthor(let id):
            if let author = instance.books.authors.first(where: { $0.id == id }) {
                AuthorEditView(author: author, mediaType: sort.mediaType)
                    .environment(instance)
                    .environment(settings)
            }
        case .editions(let id):
            if let book = instance.books.byId(id) {
                BookEditionsView(book: book)
                    .environment(instance)
                    .environment(settings)
            }
        case .metadata(let id):
            if let book = instance.books.byId(id) {
                BookMetadataView(book: book)
                    .environment(instance)
            }
        }
    }
}

struct SettingsDestination: View {
    var path: SettingsView.Path

    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance
    @Environment(ChaptarrInstance.self) private var chaptarrInstance

    var body: some View {
        switch path {
        case .icons:
            IconsView()
                .environment(settings)
        case .changelog:
            ChangelogView()
        case .diagnostics:
            DiagnosticsView()
                .environment(settings)
        case .createInstance:
            InstanceEditView(mode: .create, instance: Instance())
                .environment(radarrInstance)
                .environment(sonarrInstance)
                .environment(chaptarrInstance)
                .environment(settings)
        case .viewInstance(let instanceId):
            if let instance = settings.instanceById(instanceId) {
                InstanceView(instance: instance)
                    .environment(radarrInstance)
                    .environment(sonarrInstance)
                    .environment(chaptarrInstance)
                    .environment(settings)
            }
        case .editInstance(let instanceId, let advanced):
            if let instance = settings.instanceById(instanceId) {
                InstanceEditView(mode: .update, openAdvanced: advanced, instance: instance)
                    .environment(radarrInstance)
                    .environment(sonarrInstance)
                    .environment(chaptarrInstance)
                    .environment(settings)
            }
        }
    }
}
