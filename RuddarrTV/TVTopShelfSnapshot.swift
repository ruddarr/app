import SwiftUI
import TVServices

// Keeps the Top Shelf snapshot (read by the RuddarrTVTopShelf extension) in sync
// with the movies and series the app has fetched.
private struct TVTopShelfSnapshotWriter: ViewModifier {
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    func body(content: Content) -> some View {
        content
            .onChange(of: radarrInstance.movies.items, initial: true) { update() }
            .onChange(of: sonarrInstance.series.items) { update() }
            .onChange(of: radarrInstance.isVoid) { update() }
            .onChange(of: sonarrInstance.isVoid) { update() }
            .task(id: [radarrInstance.id, sonarrInstance.id]) {
                // tabs fetch their own items when first shown, fetch the
                // others in the background so the Top Shelf is complete
                try? await Task.sleep(for: .seconds(5))
                if !radarrInstance.isVoid, radarrInstance.movies.items.isEmpty, !radarrInstance.movies.isWorking {
                    _ = await radarrInstance.movies.fetch()
                }
                if !sonarrInstance.isVoid, sonarrInstance.series.items.isEmpty, !sonarrInstance.series.isWorking {
                    _ = await sonarrInstance.series.fetch()
                }
            }
    }

    private func update() {
        let previous = TopShelfSnapshot.load()

        let snapshot = TopShelfSnapshot.build(
            movies: radarrInstance.isVoid ? [] : (radarrInstance.movies.items.isEmpty ? nil : radarrInstance.movies.items),
            moviesInstance: radarrInstance.id,
            series: sonarrInstance.isVoid ? [] : (sonarrInstance.series.items.isEmpty ? nil : sonarrInstance.series.items),
            seriesInstance: sonarrInstance.id,
            previous: previous
        )

        guard snapshot != previous else { return }

        snapshot.save()
        TVTopShelfContentProvider.topShelfContentDidChange()
    }
}

extension View {
    /// Writes the Top Shelf snapshot whenever movies or series change, attach once near the root.
    func tvTopShelfSnapshot() -> some View {
        modifier(TVTopShelfSnapshotWriter())
    }
}

extension TopShelfSnapshot {
    static let limit = 10

    enum SectionID: String {
        case upcoming
        case movies
        case series
    }

    /// Builds the snapshot, `nil` media means "not loaded yet" and keeps the previous section.
    static func build(
        movies: [Movie]?,
        moviesInstance: Instance.ID,
        series: [Series]?,
        seriesInstance: Instance.ID,
        previous: Self?,
        now: Date = .now
    ) -> Self {
        func previousSection(_ id: SectionID) -> Section? {
            previous?.sections.first { $0.id == id.rawValue }
        }

        let today = Calendar.current.startOfDay(for: now)

        let upcoming: Section? = if let movies, let series {
            Section(
                id: SectionID.upcoming.rawValue,
                title: String(localized: "Upcoming"),
                items: upcomingItems(movies, moviesInstance, series, seriesInstance, after: today)
            )
        } else {
            previousSection(.upcoming)
        }

        let recentMovies: Section? = movies.map { movies in
            Section(
                id: SectionID.movies.rawValue,
                title: TabItem.movies.label,
                items: movies.sorted { $0.added > $1.added }.prefix(limit).compactMap { item($0, moviesInstance, .movies) }
            )
        } ?? previousSection(.movies)

        let recentSeries: Section? = series.map { series in
            Section(
                id: SectionID.series.rawValue,
                title: TabItem.series.label,
                items: series.sorted { $0.added > $1.added }.prefix(limit).compactMap { item($0, seriesInstance, .series) }
            )
        } ?? previousSection(.series)

        return Self(sections: [upcoming, recentMovies, recentSeries].compactMap(\.self))
    }

    private static func upcomingItems(
        _ movies: [Movie], _ moviesInstance: Instance.ID,
        _ series: [Series], _ seriesInstance: Instance.ID,
        after today: Date
    ) -> [Item] {
        let upcomingMovies: [(Date, Item)] = movies
            .filter { $0.monitored && !$0.isDownloaded }
            .compactMap { movie in
                let date = [movie.inCinemas, movie.digitalRelease, movie.physicalRelease]
                    .compactMap(\.self)
                    .filter { $0 >= today }
                    .min()

                guard let date, let item = item(movie, moviesInstance, .upcoming, date) else { return nil }
                return (date, item)
            }

        let upcomingSeries: [(Date, Item)] = series
            .filter(\.monitored)
            .compactMap { series in
                guard let date = series.nextAiring, date >= today, let item = item(series, seriesInstance, .upcoming, date) else { return nil }
                return (date, item)
            }

        return (upcomingMovies + upcomingSeries)
            .sorted { $0.0 < $1.0 }
            .prefix(limit)
            .map(\.1)
    }

    private static func item(_ movie: Movie, _ instance: Instance.ID, _ section: SectionID, _ date: Date? = nil) -> Item? {
        guard let url = QuickActions.Deeplink.openMovie(movie.id, instance.uuidString).url else { return nil }

        return Item(
            id: "\(section.rawValue)-movie-\(movie.id)",
            title: movie.title,
            poster: poster(movie.remotePoster),
            url: url,
            date: date
        )
    }

    private static func item(_ series: Series, _ instance: Instance.ID, _ section: SectionID, _ date: Date? = nil) -> Item? {
        guard let url = QuickActions.Deeplink.openSeries(series.id, instance.uuidString).url else { return nil }

        return Item(
            id: "\(section.rawValue)-series-\(series.id)",
            title: series.title,
            poster: poster(series.remotePoster),
            url: url,
            date: date
        )
    }

    // Top Shelf posters are at most ~400pt wide, like `Images` use w780 instead of TMDb originals
    private static func poster(_ remote: String?) -> URL? {
        remote.flatMap { URL(string: $0.replacingOccurrences(of: "/t/p/original/", with: "/t/p/w780/")) }
    }
}
