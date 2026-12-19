import SwiftUI

// Opens `ruddarr://` URLs (Top Shelf items, `simctl openurl`, other apps) in the TV tabs.
// The root view selects the tab and instance, the tab's navigation stack then consumes the route.
@MainActor
@Observable
final class TVDeepLinks {
    static let shared = TVDeepLinks()

    struct Request: Equatable {
        let tab: TVTab
        let route: TVRoute?
    }

    var pending: Request?

    nonisolated init() {}
}

extension TVDeepLinks {
    static func request(for url: URL) -> (Request, instance: String?)? {
        // `QuickActions.Deeplink` maps `ruddarr://series` to the movies tab
        if url.host() == "series", url.path().isEmpty || url.path() == "/" {
            return (Request(tab: .series, route: nil), nil)
        }

        guard let deeplink = try? QuickActions.Deeplink(url: url) else {
            return nil
        }

        return switch deeplink {
        case .openApp: nil
        case .openCalendar: (Request(tab: .calendar, route: nil), nil)
        case .openActivity: (Request(tab: .activity, route: nil), nil)
        case .openMovies: (Request(tab: .movies, route: nil), nil)
        case .addMovie, .addSeries: (Request(tab: .search, route: nil), nil)
        case .openMovie(let id, let instance): (Request(tab: .movies, route: .movie(id)), instance)
        case .openSeries(let id, let instance),
             .openSeason(let id, _, let instance),
             .openEpisode(let id, _, _, let instance):
            (Request(tab: .series, route: .series(id)), instance)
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
            guard let (request, instance) = TVDeepLinks.request(for: url) else { return }

            switchInstance(instance)
            selection = request.tab
            TVDeepLinks.shared.pending = request.route == nil ? nil : request
        }
    }

    private func switchInstance(_ idOrName: String?) {
        guard let target = settings.instanceBy(idOrName) else { return }

        switch target.type {
        case .radarr where radarrInstance.id != target.id:
            settings.radarrInstanceId = target.id
            radarrInstance.switchTo(target)
        case .sonarr where sonarrInstance.id != target.id:
            settings.sonarrInstanceId = target.id
            sonarrInstance.switchTo(target)
        default:
            break
        }
    }
}

private struct TVDeepLinkPath: ViewModifier {
    @Binding var path: [TVRoute]
    let tab: TVTab

    func body(content: Content) -> some View {
        content.onChange(of: TVDeepLinks.shared.pending, initial: true) { _, request in
            guard let request, request.tab == tab, let route = request.route else { return }

            path = [route]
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
