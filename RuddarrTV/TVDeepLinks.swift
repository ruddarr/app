import SwiftUI

// Opens `ruddarr://` URLs (Top Shelf items, `simctl openurl`, other apps) in the TV tabs.
// The root view selects the tab and instance, the tab's navigation stack then consumes the route.
@MainActor
@Observable
final class TVDeepLinks {
    static let shared = TVDeepLinks()

    struct Request: Equatable {
        let tab: TVTab
        let route: TVRoute
    }

    var pending: Request?

    nonisolated init() {}
}

extension TVDeepLinks {
    /// The tab a URL opens and, in the movies and series tabs, the media to show and the instance it belongs to.
    static func destination(for url: URL) -> (tab: TVTab, mediaId: Int?, instance: String?)? {
        // `QuickActions.Deeplink` maps `ruddarr://series` to the movies tab
        if url.host() == "series", url.path().isEmpty || url.path() == "/" {
            return (.series, nil, nil)
        }

        guard let deeplink = try? QuickActions.Deeplink(url: url) else {
            return nil
        }

        return switch deeplink {
        case .openApp: nil
        case .openCalendar: (.calendar, nil, nil)
        case .openActivity: (.activity, nil, nil)
        case .openMovies: (.movies, nil, nil)
        case .addMovie, .addSeries: (.search, nil, nil)
        case .openMovie(let id, let instance): (.movies, id, instance)
        case .openSeries(let id, let instance),
             .openSeason(let id, _, let instance),
             .openEpisode(let id, _, _, let instance):
            (.series, id, instance)
        }
    }
}

private struct TVDeepLinkHandler: ViewModifier {
    @Binding var selection: TVTab

    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    func body(content: Content) -> some View {
        content.onOpenURL { url in
            guard let (tab, mediaId, instance) = TVDeepLinks.destination(for: url) else { return }

            selection = tab
            TVDeepLinks.shared.pending = mediaId
                .flatMap { route(tab, $0, instance) }
                .map { TVDeepLinks.Request(tab: tab, route: $0) }
        }
    }

    // a link naming an instance that's gone only opens the tab, the same id is another title in the current one
    private func route(_ tab: TVTab, _ id: Int, _ instance: String?) -> TVRoute? {
        switch tab {
        case .movies where switchInstance(instance, .radarr):
            .movie(id, instance: radarrInstance.id)
        case .series where switchInstance(instance, .sonarr):
            .series(id, instance: sonarrInstance.id)
        default:
            nil
        }
    }

    /// Switches to the instance a link names, `false` when it can't be found.
    private func switchInstance(_ idOrName: String?, _ type: InstanceType) -> Bool {
        // `QuickActions.Deeplink` writes `instance=` without one
        guard let idOrName, !idOrName.isEmpty else { return true }
        guard let target = settings.instanceBy(idOrName), target.type == type else { return false }

        switch type {
        case .radarr where radarrInstance.id != target.id:
            settings.radarrInstanceId = target.id
            radarrInstance.switchTo(target)
        case .sonarr where sonarrInstance.id != target.id:
            settings.sonarrInstanceId = target.id
            sonarrInstance.switchTo(target)
        default:
            break
        }

        return true
    }
}

private struct TVDeepLinkPath: ViewModifier {
    @Binding var path: [TVRoute]
    let tab: TVTab

    func body(content: Content) -> some View {
        content.onChange(of: TVDeepLinks.shared.pending, initial: true) { _, request in
            guard let request, request.tab == tab else { return }

            path = [request.route]
            TVDeepLinks.shared.pending = nil
        }
    }
}

extension View {
    /// Handles `ruddarr://` URLs, attach once to the root view that owns the tab selection.
    func tvDeepLinks(selection: Binding<TVTab>) -> some View {
        modifier(TVDeepLinkHandler(selection: selection))
    }

    /// Pushes deep-linked movies or series onto a tab's navigation stack.
    func tvDeepLinkPath(_ path: Binding<[TVRoute]>, tab: TVTab) -> some View {
        modifier(TVDeepLinkPath(path: path, tab: tab))
    }
}
