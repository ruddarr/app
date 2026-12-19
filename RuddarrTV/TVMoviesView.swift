import SwiftUI

struct TVMoviesView: View {
    @AppStorage("movieSort", store: dependencies.store) private var sort: MovieSort = .init()

    @Environment(RadarrInstance.self) private var instance

    @State private var path: [TVRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            content
                .tvRouteDestinations()
        }
        .tvDeepLinkPath($path, tab: .movies)
        // a new model each time the instance is switched or its configuration changed
        .task(id: ObjectIdentifier(instance.movies)) {
            guard !instance.isVoid else { return }
            _ = await instance.movies.fetch()

            #if DEBUG
                if let id = TVLaunchArgument.id("tvMovie"), path.isEmpty {
                    path = [.movie(id, instance: instance.id)]
                }
            #endif
        }
        .onChange(of: instance.movies.items, initial: true) {
            instance.movies.updateCachedItems(sort, "")
        }
    }

    @ViewBuilder
    private var content: some View {
        if instance.isVoid {
            ContentUnavailableView("No \(InstanceType.radarr.rawValue) Instance", systemImage: "film")
        } else if instance.movies.items.isEmpty, let error = instance.movies.error {
            TVErrorView(error: error)
        } else if instance.movies.items.isEmpty, instance.movies.isWorking {
            TVLoadingView()
        } else {
            TVPosterGrid(
                items: instance.movies.cachedItems,
                route: { .movie($0.id, instance: instance.id) },
                label: { TVPosterLockup(movie: $0) }
            )
        }
    }
}
