import SwiftUI

enum TVLayout {
    // tvOS safe area insets already keep content clear of overscan,
    // these add the breathing room used by Apple's own apps on top of them
    static let horizontalMargin: CGFloat = 20
    static let sectionSpacing: CGFloat = 64
    static let posterSpacing: CGFloat = 48
    static let cornerRadius: CGFloat = 16
}

// Detail pages and lockups need the same navigation values in every tab
enum TVRoute: Hashable {
    case movie(Movie.ID, instance: Instance.ID)
    case series(Series.ID, instance: Instance.ID)
    // results of Radarr's and Sonarr's lookups, not yet in the library
    case addMovie(tmdbId: Int, instance: Instance.ID)
    case addSeries(tvdbId: Int, instance: Instance.ID)
    case movieReleases(Movie.ID, instance: Instance.ID)

    // Pages keep the instance of their media: tabs keep their pages when the instance
    // is switched, and the same id belongs to another title in the new instance.
    var instanceId: Instance.ID {
        switch self {
        case .movie(_, let instanceId), .series(_, let instanceId), .movieReleases(_, let instanceId),
             .addMovie(_, let instanceId), .addSeries(_, let instanceId):
            instanceId
        }
    }
}

private struct TVRouteDestinations: ViewModifier {
    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    func body(content: Content) -> some View {
        content.navigationDestination(for: TVRoute.self) { route in
            if [radarrInstance.id, sonarrInstance.id].contains(route.instanceId) {
                destination(route)
            } else if [settings.radarrInstance?.id, settings.sonarrInstance?.id].contains(route.instanceId) {
                // a deep link just selected this instance, `TVContentView` is about to switch to it
                TVLoadingView()
                    .tvPageFocus()
            } else {
                TVStalePage()
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: TVRoute) -> some View {
        switch route {
        case .movie(let id, _):
            TVLibraryPage(
                isInLibrary: radarrInstance.movies.byId(id) as Movie? != nil,
                error: radarrInstance.movies.error,
                deleted: TVLibraryPage.Deleted("Movie Deleted", systemImage: "film"),
                fetch: { if !radarrInstance.isVoid { _ = await radarrInstance.movies.fetch() } },
                page: { TVMovieView(movie: radarrInstance.movies.byId(id)) }
            )
            // the library reloads when the instance configuration changed
            .id(ObjectIdentifier(radarrInstance.movies))
        case .series(let id, _):
            TVLibraryPage(
                isInLibrary: sonarrInstance.series.byId(id) as Series? != nil,
                error: sonarrInstance.series.error,
                deleted: TVLibraryPage.Deleted("Series Deleted", systemImage: "tv"),
                fetch: { if !sonarrInstance.isVoid { _ = await sonarrInstance.series.fetch() } },
                page: { TVSeriesDetailView(series: sonarrInstance.series.byId(id)) }
            )
            // the library reloads when the instance configuration changed
            .id(ObjectIdentifier(sonarrInstance.series))
        case .addMovie(let tmdbId, _):
            addMovie(tmdbId)
        case .addSeries(let tvdbId, _):
            addSeries(tvdbId)
        case .movieReleases(let id, _):
            if let movie: Movie = radarrInstance.movies.byId(id) {
                TVMovieReleasesView(movie: movie)
            } else {
                TVStalePage()
            }
        }
    }
}

extension TVRouteDestinations {
    // lookups are reset when switching instances, a search in progress refills them
    @ViewBuilder
    private func addMovie(_ tmdbId: Int) -> some View {
        if let movie = radarrInstance.lookup.items?.first(where: { $0.tmdbId == tmdbId }) {
            TVAddMovieView(movie: movie)
        } else if radarrInstance.lookup.isSearching {
            TVLoadingView()
                .tvPageFocus()
        } else {
            TVStalePage()
        }
    }

    @ViewBuilder
    private func addSeries(_ tvdbId: Int) -> some View {
        if let series = sonarrInstance.lookup.items?.first(where: { $0.tvdbId == tvdbId }) {
            TVAddSeriesView(series: series)
        } else if sonarrInstance.lookup.isSearching {
            TVLoadingView()
                .tvPageFocus()
        } else {
            TVStalePage()
        }
    }
}

/// A page left open in another tab whose media is gone, after switching instances or reloading the lookup. It closes itself.
private struct TVStalePage: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Color.clear
            .tvPageFocus()
            .task {
                // a dismiss during the previous page's pop animation may be ignored
                repeat {
                    dismiss()
                    try? await Task.sleep(for: .seconds(1))
                } while !Task.isCancelled
            }
    }
}

/// A detail page of a movie or series in the library. Pages can be opened from tabs that don't load the
/// libraries, like the calendar or the queue, or for media added on another device since the library loaded,
/// so the library is fetched when the media is missing.
private struct TVLibraryPage<Page: View>: View {
    struct Deleted {
        let title: LocalizedStringKey
        let systemImage: String

        init(_ title: LocalizedStringKey, systemImage: String) {
            self.title = title
            self.systemImage = systemImage
        }
    }

    let isInLibrary: Bool
    let error: API.Error?
    let deleted: Deleted
    let fetch: () async -> Void
    @ViewBuilder let page: () -> Page

    @State private var isClosing = false
    @State private var isFetching = true

    var body: some View {
        if isInLibrary || isClosing {
            page()
                .environment(\.tvIsClosingPage, $isClosing)
        } else if isFetching {
            TVLoadingView()
                .tvPageFocus()
                .task {
                    await fetch()
                    // cancelled when the tab is left, the fetch starts over when the page is shown again
                    if !Task.isCancelled { isFetching = false }
                }
        } else if let error {
            TVErrorView(error: error) { isFetching = true }
        } else {
            ContentUnavailableView(deleted.title, systemImage: deleted.systemImage)
                .tvPageFocus()
        }
    }
}

extension EnvironmentValues {
    /// Set by a detail page while it deletes its media, to stay on screen until it has closed itself.
    /// A page whose media is deleted elsewhere is replaced instead, its actions would apply to a placeholder.
    @Entry var tvIsClosingPage: Binding<Bool> = .constant(false)
}

extension View {
    func tvRouteDestinations() -> some View {
        modifier(TVRouteDestinations())
    }

    /// Lets a pushed page without controls, like a loading, empty or error state, hold the focus.
    /// With nothing focused, Menu leaves the app instead of going back.
    func tvPageFocus() -> some View {
        focusable()
    }
}

/// Waits for a dismissed sheet to be gone, pushing or popping a page before that may be ignored.
@MainActor
func tvSheetClosing() async {
    try? await Task.sleep(for: .milliseconds(400))
}

/// Leaves a page once the sheet over it has closed.
@MainActor
func tvDismiss(_ isPresented: Binding<Bool>, then dismiss: DismissAction) async {
    isPresented.wrappedValue = false
    await tvSheetClosing()
    dismiss()
}

struct TVErrorView: View {
    let error: API.Error
    var retry: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(
                error.errorDescriptionFallback,
                systemImage: "exclamationmark.triangle"
            )
        } description: {
            Text(error.recoverySuggestionFallback)
        } actions: {
            if let retry {
                Button("Retry", action: retry)
                    .foregroundStyle(TVControlLabelStyle())
            }
        }
    }
}

struct TVLoadingView: View {
    var body: some View {
        ProgressView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct TVSectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            Text(title)
                .font(.title3.bold())

            if let subtitle {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
    }
}

/// Neutral labels for controls, like tvOS settings rows, where the tinted label is hard to read until focused.
/// Resolved where the label is drawn, so focused and disabled controls keep their look.
struct TVControlLabelStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        let color: Color = environment.isFocused || environment.colorScheme == .dark ? .white : .black
        return environment.isEnabled ? color : color.opacity(0.35)
    }
}

/// A pill shaped label used for states like "Downloaded" or "Monitored".
struct TVTag: View {
    let label: String
    let systemImage: String
    var tint: Color = .secondary

    var body: some View {
        Label(label, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(tint.opacity(0.18), in: .capsule)
            .lineLimit(1)
    }
}

/// Pill shaped button, like the season picker of the Apple TV app: white when focused, brighter when selected.
struct TVPillButtonStyle: ButtonStyle {
    var isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, isSelected: isSelected)
    }

    private struct PillBody: View {
        let configuration: Configuration
        let isSelected: Bool

        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(.callout.weight(.semibold))
                .padding(.horizontal, 32)
                .padding(.vertical, 14)
                .foregroundStyle(isFocused ? Color.black : (isSelected ? Color.white : Color.secondary))
                .background(background, in: .capsule)
                .scaleEffect(isFocused ? 1.08 : 1)
                .shadow(color: .black.opacity(isFocused ? 0.3 : 0), radius: 12, y: 6)
                .animation(.smooth(duration: 0.2), value: isFocused)
        }

        private var background: Color {
            if isFocused { return .white }
            return isSelected ? .white.opacity(0.22) : .white.opacity(0.06)
        }
    }
}

/// Bordered label for age ratings, as seen on Apple TV metadata lines.
struct TVCertification: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(.secondary, lineWidth: 2))
    }
}
