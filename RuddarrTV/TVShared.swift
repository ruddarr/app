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
    case movie(Movie.ID)
    case series(Series.ID)
    // results of Radarr's and Sonarr's lookups, not yet in the library
    case addMovie(tmdbId: Int)
    case addSeries(tvdbId: Int)
    case movieReleases(Movie.ID)
}

private struct TVRouteDestinations: ViewModifier {
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    func body(content: Content) -> some View {
        content.navigationDestination(for: TVRoute.self) { route in
            switch route {
            case .movie(let id):
                TVMovieView(movie: radarrInstance.movies.byId(id))
                    .task { await loadMovies() }
            case .series(let id):
                TVSeriesDetailView(series: sonarrInstance.series.byId(id))
                    .task { await loadSeries() }
            case .addMovie(let tmdbId):
                if let movie = radarrInstance.lookup.items?.first(where: { $0.tmdbId == tmdbId }) {
                    TVAddMovieView(movie: movie)
                }
            case .addSeries(let tvdbId):
                if let series = sonarrInstance.lookup.items?.first(where: { $0.tvdbId == tvdbId }) {
                    TVAddSeriesView(series: series)
                }
            case .movieReleases(let id):
                if let movie: Movie = radarrInstance.movies.byId(id) {
                    TVMovieReleasesView(movie: movie)
                }
            }
        }
    }
}

extension TVRouteDestinations {
    // pages can be opened from tabs that don't load the libraries, like the calendar or the queue
    private func loadMovies() async {
        guard !radarrInstance.isVoid, radarrInstance.movies.items.isEmpty else { return }
        _ = await radarrInstance.movies.fetch()
    }

    private func loadSeries() async {
        guard !sonarrInstance.isVoid, sonarrInstance.series.items.isEmpty else { return }
        _ = await sonarrInstance.series.fetch()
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

    var body: some View {
        Text(message ?? " ")
            .font(.callout)
            .foregroundStyle(.secondary)
            .opacity(message == nil ? 0 : 1)
            .animation(.default, value: message)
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
