import SwiftUI
import AppIntents

@MainActor
@Observable
final class Router {
    nonisolated init() {}

    var selectedTab: TabItem = .movies

    var switchToRadarrInstance: String?
    var switchToSonarrInstance: String?

    var moviesPath: [MoviesPath] = .init()
    var seriesPath: [SeriesPath] = .init()
    var calendarPath: NavigationPath = .init()
    var settingsPath: NavigationPath = .init()

    func reset() {
        moviesPath = .init()
        seriesPath = .init()
        calendarPath = .init()
    }
}

enum MoviesPath: Hashable {
    case search(String = "")
    case preview(Data?)
    case movie(Movie.ID)
    case edit(Movie.ID)
    case releases(Movie.ID)
    case metadata(Movie.ID)
}

enum SeriesPath: Hashable {
    case search(String = "")
    case preview(Data?)
    case series(Series.ID)
    case edit(Series.ID)
    case releases(Series.ID, Season.ID?, Episode.ID?)
    case season(Series.ID, Season.ID, Episode.ID? = nil)
    case episode(Series.ID, Episode.ID)
}

enum TabItem: String, Identifiable, Hashable, Sendable {
    var id: Self { self }

    case movies
    case series
    case calendar
    case activity
    case history
    case settings

    enum Openable: String, CaseIterable {
        case movies
        case series
        case calendar
        case activity
    }

    var label: String {
        switch self {
        case .movies: String(localized: "Movies", comment: "Plural. Tab/sidebar menu item")
        case .series: String(localized: "Series", comment: "Plural. Tab/sidebar menu item")
        case .calendar: String(localized: "Calendar", comment: "Tab/sidebar menu item")
        case .activity: String(localized: "Activity", comment: "Tab/sidebar menu item")
        case .history: String(localized: "History", comment: "Tab/sidebar menu item")
        case .settings: String(localized: "Settings", comment: "Tab/sidebar menu item")
        }
    }

    var icon: String {
        switch self {
        case .movies: "movies"
        case .series: "series"
        case .calendar: "calendar"
        case .activity: "waveform.path.ecg"
        case .history: "clock.arrow.trianglehead.counterclockwise.rotate.90"
        case .settings: "gear"
        }
    }

    var image: Image {
        switch self {
        case .movies, .series: Image(icon)
        default: Image(systemName: icon)
        }
    }
}

extension TabItem.Openable: AppEnum {
    var tab: TabItem {
        switch self {
        case .movies: .movies
        case .series: .series
        case .calendar: .calendar
        case .activity: .activity
        }
    }

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Tab")

    static var caseDisplayRepresentations: [TabItem.Openable: DisplayRepresentation] {[
        .movies: DisplayRepresentation(
            title: "Movies",
            subtitle: nil,
            image: DisplayRepresentation.Image(systemName: "film")
        ),
        .series: DisplayRepresentation(
            title: "Series",
            subtitle: nil,
            image: DisplayRepresentation.Image(systemName: "tv")
        ),
        .calendar: DisplayRepresentation(
            title: "Calendar",
            subtitle: nil,
            image: DisplayRepresentation.Image(systemName: "calendar")
        ),
        .activity: DisplayRepresentation(
            title: "Activity",
            subtitle: nil,
            image: DisplayRepresentation.Image(systemName: "waveform.path.ecg")
        ),
    ]}
}
