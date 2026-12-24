import SwiftUI

struct TVMoviesView: View {
    @Environment(RadarrInstance.self) private var instance

    var body: some View {
        TVLibraryView(
            tab: .movies,
            type: .radarr,
            systemImage: "film",
            emptyLabel: "No Movies",
            isVoid: instance.isVoid,
            library: ObjectIdentifier(instance.movies),
            isEmpty: instance.movies.items.isEmpty,
            items: instance.movies.cachedItems,
            isWorking: instance.movies.isWorking,
            error: instance.movies.error,
            fetch: { _ = await instance.movies.fetch() },
            route: { .movie($0.id, instance: instance.id) },
            lockup: { TVPosterLockup(movie: $0) }
        )
        .onChange(of: instance.movies.items, initial: true) {
            instance.movies.updateCachedItems(.init(), "")
        }
    }
}

struct TVSeriesView: View {
    @Environment(SonarrInstance.self) private var instance

    var body: some View {
        TVLibraryView(
            tab: .series,
            type: .sonarr,
            systemImage: "tv",
            emptyLabel: "No Series",
            isVoid: instance.isVoid,
            library: ObjectIdentifier(instance.series),
            isEmpty: instance.series.items.isEmpty,
            items: instance.series.cachedItems,
            isWorking: instance.series.isWorking,
            error: instance.series.error,
            fetch: { _ = await instance.series.fetch() },
            route: { .series($0.id, instance: instance.id) },
            lockup: { TVPosterLockup(series: $0) }
        )
        .onChange(of: instance.series.items, initial: true) {
            instance.series.updateCachedItems(.init(), "")
        }
    }
}

/// The poster grid of the selected instance's movies or series, with its loading, empty and error states.
private struct TVLibraryView<Item: Identifiable, Lockup: View>: View {
    let tab: TVTab
    let type: InstanceType
    let systemImage: String
    let emptyLabel: LocalizedStringKey
    let isVoid: Bool
    /// A new model each time the instance is switched or its configuration changed.
    let library: ObjectIdentifier
    let isEmpty: Bool
    /// The sorted items, which follow those of the library shortly after they change.
    let items: [Item]
    let isWorking: Bool
    let error: API.Error?
    let fetch: @MainActor () async -> Void
    let route: (Item) -> TVRoute
    @ViewBuilder let lockup: (Item) -> Lockup

    @State private var path: [TVRoute] = []
    // the library whose fetch finished, an empty one before that is still loading
    @State private var fetchedLibrary: ObjectIdentifier?

    var body: some View {
        NavigationStack(path: $path) {
            content
                .tvRouteDestinations()
        }
        .tvDeepLinkPath($path, tab: tab)
        .task(id: library) {
            guard !isVoid else { return }
            await fetch()
            // cancelled when the tab is left, an empty library isn't known to be empty then
            guard !Task.isCancelled else { return }
            fetchedLibrary = library
        }
    }

    @ViewBuilder
    private var content: some View {
        if isVoid {
            ContentUnavailableView("No \(type.rawValue) Instance", systemImage: systemImage)
        } else if isEmpty, let error {
            TVErrorView(error: error) {
                Task { await fetch() }
            }
        } else if isEmpty, !isWorking, fetchedLibrary == library {
            ContentUnavailableView(emptyLabel, systemImage: systemImage)
        } else if isEmpty || items.isEmpty {
            TVLoadingView()
        } else {
            TVPosterGrid(items: items, route: route, label: lockup)
        }
    }
}
