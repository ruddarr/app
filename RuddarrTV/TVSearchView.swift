import SwiftUI

/// Search tab filtering both libraries, the tvOS counterpart of searching the movie and series lists on iOS.
struct TVSearchView: View {
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    @State private var query: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !movies.isEmpty {
                        shelf(
                            String(localized: "Movies"),
                            items: movies,
                            route: { .movie($0.id) },
                            label: { TVPosterLockup(movie: $0) }
                        )
                    }

                    if !series.isEmpty {
                        shelf(
                            String(localized: "Series"),
                            items: series,
                            route: { .series($0.id) },
                            label: { TVPosterLockup(series: $0) }
                        )
                    }
                }
                .padding(.horizontal, TVLayout.horizontalMargin)
            }
            .overlay {
                if !trimmedQuery.isEmpty, movies.isEmpty, series.isEmpty {
                    ContentUnavailableView.search(text: trimmedQuery)
                }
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

    private func matches(_ text: String) -> Bool {
        text.localizedStandardContains(trimmedQuery)
    }
}
