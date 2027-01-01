import SwiftUI
import CoreSpotlight

struct Movie: Media, Identifiable, Equatable, Codable {
    // movies only have an `id` after being added
    var id: Int { guid ?? (tmdbId + 100_000) }

    // the remapped `id` field
    private(set) var guid: Int?

    // used by deeplinks to switch instances
    private(set) var instanceId: Instance.ID?

    let tmdbId: Int
    let imdbId: String?

    let title: String
    let sortTitle: String
    let studio: String?
    let year: Int
    let runtime: Int
    let overview: String?
    let certification: String?
    let youTubeTrailerId: String?
    let originalLanguage: MediaLanguage?
    let alternateTitles: [MediaAlternateTitle]

    let genres: [String]
    let ratings: MovieRatings?
    let popularity: Float?

    let status: MovieStatus
    let isAvailable: Bool
    var minimumAvailability: MovieStatus

    var monitored: Bool
    var qualityProfileId: Int
    let sizeOnDisk: Int?
    let hasFile: Bool?

    let path: String?
    private(set) var relativePath: String?
    let folderName: String?
    var rootFolderPath: String?

    let added: Date
    var inCinemas: Date?
    var physicalRelease: Date?
    var digitalRelease: Date?
    let releaseDate: Date?

    var tags: [Int]
    let images: [MediaImage]
    let movieFile: MediaFile?
    let statistics: MovieStatistics?
    var addOptions: MovieAddOptions?

    enum CodingKeys: String, CodingKey {
        case guid = "id"
        case tmdbId
        case imdbId
        case title
        case sortTitle
        case alternateTitles
        case studio
        case year
        case runtime
        case overview
        case certification
        case youTubeTrailerId
        case originalLanguage
        case genres
        case ratings
        case popularity
        case status
        case isAvailable
        case minimumAvailability
        case monitored
        case qualityProfileId
        case sizeOnDisk
        case hasFile
        case path
        case folderName
        case rootFolderPath
        case added
        case inCinemas
        case physicalRelease
        case digitalRelease
        case releaseDate
        case tags
        case images
        case movieFile
        case statistics
        case addOptions
    }

    var exists: Bool {
        guid != nil
    }

    var sortYear: TimeInterval {
        if let date = inCinemas { return date.timeIntervalSince1970 }
        if let date = digitalRelease { return date.timeIntervalSince1970 }
        if year <= 0 { return Date.distantFuture.timeIntervalSince1970 }

        return DateComponents(calendar: .current, year: year).date?.timeIntervalSince1970
            ?? Date.distantFuture.timeIntervalSince1970
    }

    var ratingScore: Float {
        if let imdb = ratings?.imdb?.value, let rt = ratings?.rottenTomatoes?.value {
            return (imdb + (rt / 10)) / 2
        }

        if let imdb = ratings?.imdb?.value {
            return imdb
        }

        if let rt = ratings?.rottenTomatoes?.value {
            return rt / 10
        }

        return 0
    }

    var deeplink: URL? {
        guard let instanceId else { return nil }
        return QuickActions.Deeplink.openMovie(id, instanceId.uuidString).url
    }

    var queueKey: QueueKey? {
        instanceId.map { .movie(instanceId: $0, id: id) }
    }

    var stateLabel: String {
        if isDownloaded {
            return String(localized: "Downloaded", comment: "State of media item")
        }

        if isWaiting {
            if status == .tba || status == .announced {
                return String(localized: "Unreleased", comment: "State of media item")
            }

            return String(localized: "Waiting", comment: "State of media item")
        }

        if monitored && isAvailable {
            return String(localized: "Missing", comment: "State of media item")
        }

        return String(localized: "Unwanted", comment: "State of media item")
    }

    var yearLabel: String {
        year > 0
            ? String(year)
            : String(localized: "TBA", comment: "(Short, 3-6 characters) Conveying unannounced")
    }

    var runtimeLabel: String? {
        guard runtime > 0 else { return nil }
        return formatRuntime(runtime)
    }

    var sizeLabel: String? {
        guard let bytes = sizeOnDisk, bytes > 0 else { return nil }
        return formatBytes(bytes)
    }

    var certificationLabel: String {
        let fallback = String(localized: "Unrated", comment: "No age/audience rating available")

        guard let rating = certification else { return fallback }
        guard !rating.isEmpty, rating != "0" else { return fallback }

        return rating
    }

    func releaseType(for date: Date) -> LocalizedStringKey? {
        let calendar: Calendar = Calendar.current

        if let inCinemas, calendar.isDate(date, inSameDayAs: inCinemas) {
            return "In Cinemas" // popcorn
        }

        if let digital = digitalRelease, calendar.isDate(date, inSameDayAs: digital) {
            return "Digital Release" // arrow.down.doc
        }

        if let physical = physicalRelease, calendar.isDate(date, inSameDayAs: physical) {
            return "Physical Release" // opticaldisc
        }

        return nil
    }

    var nextReleaseDate: MovieReleaseDate? {
        let releaseDates = [
            inCinemas.map { MovieReleaseDate(type: .cinema, date: $0) },
            digitalRelease.map { MovieReleaseDate(type: .digital, date: $0) },
            physicalRelease.map { MovieReleaseDate(type: .physical, date: $0) },
        ].compactMap { $0 }

        let isReleasedAtHome = status == .released
            || releaseDates.contains { $0.type != .cinema && $0.isReleased }

        guard !isReleasedAtHome else { return nil }

        return releaseDates
            .filter { !$0.isReleased }
            .min { $0.date < $1.date }
    }

    var genreLabel: String {
        genres.prefix(3)
            .map { $0.replacingOccurrences(of: "Science Fiction", with: "Sci-Fi") }
            .formattedList()
    }

    var remotePoster: String? {
        if let remote = self.images.first(where: { $0.coverType == "poster" }) {
            return remote.remoteURL
        }

        return nil
    }

    var posterFilename: String {
        year > 0 ? "\(title) (\(year))" : title
    }

    var isDownloaded: Bool {
        movieFile != nil
    }

    var isWaiting: Bool {
        switch status {
        case .tba, .announced:
            true // status == .announced && digitalRelease <= today
        case .inCinemas:
            minimumAvailability == .released
        case .released, .deleted:
            false
        }
    }

    func alternateTitlesString() -> String {
        alternateTitles.map { $0.title }.joined(separator: " ")
    }

    struct MovieRatings: Equatable, Codable {
        let imdb: MovieRating?
        let tmdb: MovieRating?
        let metacritic: MovieRating?
        let rottenTomatoes: MovieRating?
        let trakt: MovieRating?
    }

    struct MovieStatistics: Equatable, Codable {
        let releaseGroups: [String]?
        let movieFileQualities: [MovieFileQuality]?
    }

    struct MovieFileQuality: Equatable, Codable {
        let id: Int
    }
}

extension Movie {
    func searchableItem(poster: URL?) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: UTType.movie)
        attributes.title = title
        attributes.genre = genres.first
        attributes.addedDate = added
        attributes.downloadedDate = movieFile?.dateAdded
        attributes.thumbnailURL = poster
        attributes.contentRating = NSNumber(value: certification == "R")
        attributes.userCurated = NSNumber(value: monitored)
        attributes.userOwned = NSNumber(value: isDownloaded)

        attributes.contentDescription = [yearLabel, runtimeLabel, certificationLabel]
            .compactMap { $0 }
            .joined(separator: " · ")

        attributes.keywords = alternateTitles
            .filter { $0.title == title }
            .map { $0.title }

        return CSSearchableItem(
            uniqueIdentifier: "movie:\(id):\(instanceId?.uuidString ?? "")",
            domainIdentifier: instanceId?.uuidString,
            attributeSet: attributes
        )
    }

    var searchableHash: String {
        "\(id):\(sortTitle):\(year):\(runtime)"
    }
}

enum MovieReleaseType: Equatable {
    case cinema
    case digital
    case physical

    var label: String {
        switch self {
        case .cinema: String(localized: "In Cinemas")
        case .digital: String(localized: "Digital Release")
        case .physical: String(localized: "Physical Release")
        }
    }
}

struct MovieReleaseDate: Equatable {
    let type: MovieReleaseType
    let date: Date

    var isReleased: Bool {
        date <= .now
    }

    var relativeLabel: String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: calendar.startOfDay(for: date))

        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named

        return formatter.localizedString(from: days)
    }
}

enum MovieStatus: String, Equatable, Codable {
    case tba
    case announced
    case inCinemas
    case released
    case deleted

    var label: String {
        switch self {
        case .tba: String(localized: "Unannounced", comment: "Media status label")
        case .announced: String(localized: "Announced", comment: "Media status label")
        case .inCinemas: String(localized: "In Cinemas", comment: "Media status label")
        case .released: String(localized: "Released", comment: "Media status label")
        case .deleted: String(localized: "Deleted", comment: "Media status label")
        }
    }
}

struct MovieRating: Equatable, Codable {
    let votes: Int
    let value: Float
}

struct MovieAddOptions: Equatable, Codable {
    var monitor: MovieMonitorType
    var searchForMovie: Bool?
}

enum MovieMonitorType: String, Codable, Identifiable, CaseIterable {
    var id: Self { self }

    case movieOnly
    case movieAndCollection
    case none

    var label: String {
        switch self {
        case .movieOnly: String(localized: "Movie")
        case .movieAndCollection: String(localized: "Movie + Collection")
        case .none: String(localized: "None", comment: "Movie monitoring option")
        }
    }
}

struct MovieEditorResource: Codable {
    let movieIds: [Int]
    let monitored: Bool?
    let qualityProfileId: Int?
    let minimumAvailability: MovieStatus?
    let rootFolderPath: String?
    let tags: [Int]
    let applyTags: String
    let moveFiles: Bool?
}

func formatCustomScore(_ score: Int) -> String {
    score < 0 ? "\(score)" : "+\(score)"
}

extension Movie: InstanceScoped {
    mutating func stamp(_ instance: Instance.ID?) {
        instanceId = instance
    }
}

extension Movie {
    static var void: Self {
        .init(
            tmdbId: 0, imdbId: "", title: "", sortTitle: "", studio: "", year: 0, runtime: 0, overview: "", certification: "", youTubeTrailerId: "",
            originalLanguage: nil, alternateTitles: [], genres: [], ratings: nil, popularity: 0, status: .deleted, isAvailable: false,
            minimumAvailability: .deleted, monitored: false, qualityProfileId: 0, sizeOnDisk: 0, hasFile: false, path: "",
            relativePath: "", folderName: "", rootFolderPath: "", added: .now, inCinemas: nil, physicalRelease: nil,
            digitalRelease: nil, releaseDate: nil, tags: [], images: [], movieFile: nil, statistics: nil
        )
    }
}
