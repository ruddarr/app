import SwiftUI

/// Search tab filtering both libraries and looking up new movies and series to add through Radarr and Sonarr.
struct TVSearchView: View {
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    @State private var query: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    results
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TVLayout.horizontalMargin)
            }
            .searchable(text: $query)
            .tvRouteDestinations()
        }
        // libraries are normally loaded by their tabs, but search may be opened first
        .task(id: radarrInstance.id) {
            guard !radarrInstance.isVoid, radarrInstance.movies.items.isEmpty else { return }
            _ = await radarrInstance.movies.fetch()
        }
        .task(id: sonarrInstance.id) {
            guard !sonarrInstance.isVoid, sonarrInstance.series.items.isEmpty else { return }
            _ = await sonarrInstance.series.fetch()
        }
        // look up new titles once typing pauses, every letter typed on the remote would start a request otherwise
        .task(id: trimmedQuery) {
            guard !trimmedQuery.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }

            // back to the last query looked up, while a lookup of another one runs or after it failed: it
            // cleared those results and the lookups skip the last query, so it must be looked up again
            if !radarrInstance.isVoid {
                let lookup = radarrInstance.lookup
                await lookup.search(query: trimmedQuery, force: lookup.isSearching || lookup.error != nil)
            }

            if !sonarrInstance.isVoid {
                let lookup = sonarrInstance.lookup
                await lookup.search(query: trimmedQuery, force: lookup.isSearching || lookup.error != nil)
            }
        }
    }

    private func shelf<Item: Identifiable, Label: View>(
        _ title: String,
        items: [Item],
        route: @escaping (Item) -> TVRoute,
        @ViewBuilder label: @escaping (Item) -> Label
    ) -> some View {
        TVShelf(title: title, subtitle: items.count.formatted(), padding: 32) {
            ForEach(items) { item in
                NavigationLink(value: route(item)) {
                    label(item)
                }
                .buttonStyle(.borderless)
                .frame(width: 250)
            }
        }
    }

    // the libraries are filtered once per update, they may hold thousands of titles
    @ViewBuilder
    private var results: some View {
        let movies = self.movies
        let series = self.series

        libraryResults(movies, series)
        lookupResults(lookupMovies(excluding: movies), lookupSeries(excluding: series))

        if movies.isEmpty, series.isEmpty, noLookupResults {
            ContentUnavailableView.search(text: trimmedQuery)
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
        }
    }

    @ViewBuilder
    private func libraryResults(_ movies: [Movie], _ series: [Series]) -> some View {
        if !movies.isEmpty {
            shelf(
                String(localized: "Movies"),
                items: movies,
                route: { .movie($0.id, instance: radarrInstance.id) },
                label: { TVPosterLockup(movie: $0) }
            )
        }

        if !series.isEmpty {
            shelf(
                String(localized: "Series"),
                items: series,
                route: { .series($0.id, instance: sonarrInstance.id) },
                label: { TVPosterLockup(series: $0) }
            )
        }
    }

    @ViewBuilder
    private func lookupResults(_ movies: [Movie], _ series: [Series]) -> some View {
        let movieLookup = radarrInstance.lookup
        let seriesLookup = sonarrInstance.lookup

        if !movies.isEmpty {
            shelf(
                String(localized: "Add Movie"),
                items: movies,
                route: { $0.exists ? .movie($0.id, instance: radarrInstance.id) : .addMovie(tmdbId: $0.tmdbId, instance: radarrInstance.id) },
                label: { TVPosterLockup(url: $0.remotePoster, title: $0.title, subtitle: $0.yearLabel) }
            )
        } else if !radarrInstance.isVoid {
            lookupStatus(String(localized: "Add Movie"), isSearching: movieLookup.isSearching, error: movieLookup.error)
        }

        if !series.isEmpty {
            shelf(
                String(localized: "Add Series"),
                items: series,
                route: { $0.exists ? .series($0.id, instance: sonarrInstance.id) : .addSeries(tvdbId: $0.tvdbId, instance: sonarrInstance.id) },
                label: { TVPosterLockup(url: $0.remotePoster, title: $0.title, subtitle: $0.yearLabel) }
            )
        } else if !sonarrInstance.isVoid {
            lookupStatus(String(localized: "Add Series"), isSearching: seriesLookup.isSearching, error: seriesLookup.error)
        }
    }

    // shown while a lookup is running or after it failed
    @ViewBuilder
    private func lookupStatus(_ title: String, isSearching: Bool, error: API.Error?) -> some View {
        if !trimmedQuery.isEmpty, isSearching || error != nil {
            VStack(alignment: .leading, spacing: 24) {
                TVSectionHeader(title: title)

                if let error {
                    Text(error.errorDescriptionFallback)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView()
                }
            }
            .padding(.bottom, 32)
        }
    }

    private var trimmedQuery: String {
        query.trimmed()
    }

    private var movies: [Movie] {
        let query = trimmedQuery
        guard !query.isEmpty else { return [] }

        return radarrInstance.movies.items
            .filter { matches($0.title, query) || matches($0.alternateTitlesString(), query) }
            .sorted { $0.sortTitle < $1.sortTitle }
    }

    private var series: [Series] {
        let query = trimmedQuery
        guard !query.isEmpty else { return [] }

        return sonarrInstance.series.items
            .filter { matches($0.title, query) || matches($0.alternateTitlesString(), query) }
            .sorted { $0.sortTitle < $1.sortTitle }
    }

    // lookup results of the current query, without those already shown from the library
    private func lookupMovies(excluding movies: [Movie]) -> [Movie] {
        let lookup = radarrInstance.lookup
        guard !trimmedQuery.isEmpty, lookup.searchedQuery == trimmedQuery else { return [] }

        let shown = Set(movies.map(\.tmdbId))
        return (lookup.items ?? []).filter { !shown.contains($0.tmdbId) }
    }

    private func lookupSeries(excluding series: [Series]) -> [Series] {
        let lookup = sonarrInstance.lookup
        guard !trimmedQuery.isEmpty, lookup.searchedQuery == trimmedQuery else { return [] }

        let shown = Set(series.map(\.tvdbId))
        return (lookup.items ?? []).filter { !shown.contains($0.tvdbId) }
    }

    private var noLookupResults: Bool {
        guard !trimmedQuery.isEmpty else { return false }

        let radarrDone = radarrInstance.isVoid || radarrInstance.lookup.noResults(trimmedQuery)
        let sonarrDone = sonarrInstance.isVoid || sonarrInstance.lookup.noResults(trimmedQuery)

        return radarrDone && sonarrDone
    }

    private func matches(_ text: String, _ query: String) -> Bool {
        text.localizedStandardContains(query)
    }
}
