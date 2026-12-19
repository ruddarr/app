import SwiftUI

struct TVSeriesView: View {
    @AppStorage("seriesSort", store: dependencies.store) private var sort: SeriesSort = .init()

    @Environment(SonarrInstance.self) private var instance

    @State private var path: [TVRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            content
                .tvRouteDestinations()
        }
        .tvDeepLinkPath($path, tab: .series)
        .task(id: instance.id) {
            guard !instance.isVoid else { return }
            _ = await instance.series.fetch()

            #if DEBUG
                if let id = TVLaunchArgument.id("tvSeries"), path.isEmpty {
                    path = [.series(id)]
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
            ContentUnavailableView("No \("Sonarr") Instance", systemImage: "tv")
        } else if instance.series.items.isEmpty, let error = instance.series.error {
            TVErrorView(error: error)
        } else if instance.series.items.isEmpty, instance.series.isWorking {
            TVLoadingView()
        } else {
            TVPosterGrid(
                items: instance.series.cachedItems,
                route: { .series($0.id) },
                label: { TVPosterLockup(series: $0) }
            )
        }
    }
}
