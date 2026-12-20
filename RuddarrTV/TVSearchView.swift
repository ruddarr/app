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
                    libraryResults
                    lookupResults

                    if noResults {
                        ContentUnavailableView.search(text: trimmedQuery)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TVLayout.horizontalMargin)
            }
            .searchable(text: $query)
            .tvRouteDestinations()
        }
        #if DEBUG
            .onAppear {
                query = TVLaunchArgument.value("tvQuery") ?? query
            }
        #endif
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
            let radarrLookup = radarrInstance.lookup
            if radarrLookup.isSearching || radarrLookup.error != nil, radarrLookup.searchedQuery == trimmedQuery {
                radarrLookup.searchedQuery = ""
            }

            let sonarrLookup = sonarrInstance.lookup
            if sonarrLookup.isSearching || sonarrLookup.error != nil, sonarrLookup.searchedQuery == trimmedQuery {
                sonarrLookup.searchedQuery = ""
            }

            if !radarrInstance.isVoid {
                await radarrInstance.lookup.search(query: trimmedQuery)
            }

            if !sonarrInstance.isVoid {
                await sonarrInstance.lookup.search(query: trimmedQuery)
            }
        }
    }

    private func shelf<Item: Identifiable, Label: View>(
        _ title: String,
        items: [Item],
        route: @escaping (Item) -> TVRoute,
        @ViewBuilder label: @escaping (Item) -> Label
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TVSectionHeader(title: title, subtitle: items.count.formatted())

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: TVLayout.posterSpacing) {
                    ForEach(items) { item in
                        NavigationLink(value: route(item)) {
                            label(item)
                        }
                        .buttonStyle(.borderless)
                        .frame(width: 250)
                    }
                }
                .padding(.vertical, 32)
            }
            .scrollClipDisabled()
            // shelves have different lengths, moving down must reach the next one from any item
            .focusSection()
        }
    }

    @ViewBuilder
    private var libraryResults: some View {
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
    private var lookupResults: some View {
        let movieLookup = radarrInstance.lookup
        let seriesLookup = sonarrInstance.lookup

        if !lookupMovies.isEmpty {
            shelf(
                String(localized: "Add Movie"),
                items: lookupMovies,
                route: { $0.exists ? .movie($0.id, instance: radarrInstance.id) : .addMovie(tmdbId: $0.tmdbId, instance: radarrInstance.id) },
                label: { TVPosterLockup(url: $0.remotePoster, title: $0.title, subtitle: $0.yearLabel) }
            )
        } else if !radarrInstance.isVoid {
            lookupStatus(String(localized: "Add Movie"), isSearching: movieLookup.isSearching, error: movieLookup.error)
        }

        if !lookupSeries.isEmpty {
            shelf(
                String(localized: "Add Series"),
                items: lookupSeries,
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
                    Text(error.errorDescription ?? String(localized: "Something Went Wrong"))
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
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var movies: [Movie] {
        guard !trimmedQuery.isEmpty else { return [] }

        return radarrInstance.movies.items
            .filter { matches($0.title) || matches($0.alternateTitlesString()) }
            .sorted { $0.sortTitle < $1.sortTitle }
    }

    private var series: [Series] {
        guard !trimmedQuery.isEmpty else { return [] }

        return sonarrInstance.series.items
            .filter { matches($0.title) || matches($0.alternateTitlesString()) }
            .sorted { $0.sortTitle < $1.sortTitle }
    }

    // lookup results of the current query, without those already shown from the library
    private var lookupMovies: [Movie] {
        let lookup = radarrInstance.lookup
        guard !trimmedQuery.isEmpty, lookup.searchedQuery == trimmedQuery else { return [] }

        let shown = Set(movies.map(\.tmdbId))
        return (lookup.items ?? []).filter { !shown.contains($0.tmdbId) }
    }

    private var lookupSeries: [Series] {
        let lookup = sonarrInstance.lookup
        guard !trimmedQuery.isEmpty, lookup.searchedQuery == trimmedQuery else { return [] }

        let shown = Set(series.map(\.tvdbId))
        return (lookup.items ?? []).filter { !shown.contains($0.tvdbId) }
    }

    private var noResults: Bool {
        guard !trimmedQuery.isEmpty, movies.isEmpty, series.isEmpty else { return false }

        let radarrDone = radarrInstance.isVoid || radarrInstance.lookup.noResults(trimmedQuery)
        let sonarrDone = sonarrInstance.isVoid || sonarrInstance.lookup.noResults(trimmedQuery)

        return radarrDone && sonarrDone
    }

    private func matches(_ text: String) -> Bool {
        text.localizedStandardContains(trimmedQuery)
    }
}
