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
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    func body(content: Content) -> some View {
        content.navigationDestination(for: TVRoute.self) { route in
            if ![radarrInstance.id, sonarrInstance.id].contains(route.instanceId) {
                TVStalePage()
            } else {
                destination(route)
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

    // keeps the page while it closes itself after deleting its media
    @State private var wasInLibrary = false
    @State private var isFetching = true

    var body: some View {
        if isInLibrary || wasInLibrary {
            page()
                .onAppear { wasInLibrary = true }
        } else if isFetching {
            TVLoadingView()
                .task {
                    await fetch()
                    isFetching = false
                }
        } else if let error {
            TVErrorView(error: error)
        } else {
            ContentUnavailableView(deleted.title, systemImage: deleted.systemImage)
        }
    }
}

extension View {
    func tvRouteDestinations() -> some View {
        modifier(TVRouteDestinations())
    }
}

struct TVErrorView: View {
    let error: API.Error

    var body: some View {
        ContentUnavailableView(
            error.errorDescription ?? String(localized: "Something Went Wrong"),
            systemImage: "exclamationmark.triangle",
            description: Text(error.recoverySuggestionFallback)
        )
    }
}

struct TVLoadingView: View {
    var body: some View {
        ProgressView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct TVStatusMessage: View {
    let message: String?
    /// Shows a spinner while an action waits or runs, so the press visibly registered.
    var isWorking = false
    /// Marks the message as a failure, like the rejections of releases, where it can only be one.
    var isError = false

    var body: some View {
        label
            .font(.callout)
            .lineLimit(2)
            .opacity(message == nil || isWorking ? 0 : 1)
            .accessibilityHidden(message == nil || isWorking)
            .overlay(alignment: .leading) {
                if isWorking {
                    ProgressView()
                        .tint(.primary)
                        .accessibilityLabel(Text("Loading..."))
                }
            }
            .animation(.default, value: message)
            .animation(.default, value: isWorking)
            .onChange(of: message) {
                if let message { AccessibilityNotification.Announcement(message).post() }
            }
    }

    @ViewBuilder
    private var label: some View {
        if isError, let message {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        } else {
            // the result of a press, it must read at a distance over artwork too
            Text(message ?? " ")
                .foregroundStyle(.primary)
        }
    }
}

/// Runs an action of a page once the requests in flight are done, like a background refresh,
/// so a press is never dropped; presses while the action runs are ignored.
@MainActor
func tvPerform(_ isActing: Binding<Bool>, after isBusy: @autoclosure () -> Bool, _ action: () async -> Void) async {
    guard !isActing.wrappedValue else { return }

    isActing.wrappedValue = true
    defer { isActing.wrappedValue = false }

    while isBusy(), !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(50))
    }

    await action()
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

#if DEBUG
    /// Launch arguments to open screens directly when taking screenshots, e.g. `-tvTab series -tvSeries 15`.
    enum TVLaunchArgument {
        static func value(_ name: String) -> String? {
            let arguments = ProcessInfo.processInfo.arguments

            guard let index = arguments.firstIndex(of: "-\(name)"), arguments.indices.contains(index + 1) else {
                return nil
            }

            return arguments[index + 1]
        }

        static func id(_ name: String) -> Int? {
            value(name).flatMap(Int.init)
        }
    }

    /// Moves the focus to a view when launched with `-tvFocus <name>`, the simulator has no remote to drive.
    private struct TVDebugFocus: ViewModifier {
        let name: String

        @FocusState private var isFocused: Bool

        func body(content: Content) -> some View {
            content
                .focused($isFocused)
                .task {
                    guard TVLaunchArgument.value("tvFocus") == name else { return }
                    // wait for mock requests that disable controls while loading
                    try? await Task.sleep(for: .seconds(3))
                    isFocused = true
                }
        }
    }
#endif

extension View {
    @ViewBuilder
    func tvDebugFocus(_ name: String, if condition: Bool = true) -> some View {
        #if DEBUG
            if condition {
                modifier(TVDebugFocus(name: name))
            } else {
                self
            }
        #else
            self
        #endif
    }
}
