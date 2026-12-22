import SwiftUI

struct TVSeriesView: View {
    @AppStorage("seriesSort", store: dependencies.store) private var sort: SeriesSort = .init()

    @Environment(SonarrInstance.self) private var instance

    @State private var path: [TVRoute] = []
    // the library whose fetch finished, an empty grid before that is still loading
    @State private var fetchedLibrary: ObjectIdentifier?

    var body: some View {
        NavigationStack(path: $path) {
            content
                .tvRouteDestinations()
        }
        .tvDeepLinkPath($path, tab: .series)
        // a new model each time the instance is switched or its configuration changed
        .task(id: ObjectIdentifier(instance.series)) {
            guard !instance.isVoid else { return }
            _ = await instance.series.fetch()
            // cancelled when the tab is left, an empty library isn't known to be empty then
            guard !Task.isCancelled else { return }
            fetchedLibrary = ObjectIdentifier(instance.series)

            #if DEBUG
                if let id = TVLaunchArgument.id("tvSeries"), path.isEmpty {
                    path = [.series(id, instance: instance.id)]
                }
            #endif
        }
        .onChange(of: instance.series.items, initial: true) {
            instance.series.updateCachedItems(sort, "")
        }
    }

    @ViewBuilder
    private var content: some View {
        if instance.isVoid {
            ContentUnavailableView("No \(InstanceType.sonarr.rawValue) Instance", systemImage: "tv")
        } else if instance.series.items.isEmpty, let error = instance.series.error {
            TVErrorView(error: error) {
                Task { _ = await instance.series.fetch() }
            }
        } else if instance.series.items.isEmpty, instance.series.isWorking {
            TVLoadingView()
        } else if instance.series.items.isEmpty, fetchedLibrary == ObjectIdentifier(instance.series) {
            ContentUnavailableView("No Series", systemImage: "tv")
        } else {
            TVPosterGrid(
                items: instance.series.cachedItems,
                route: { .series($0.id, instance: instance.id) },
                label: { TVPosterLockup(series: $0) }
            )
        }
    }
}
