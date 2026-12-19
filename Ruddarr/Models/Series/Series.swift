import SwiftUI
import CoreSpotlight

struct Series: Media, Identifiable, Equatable, Codable {
    // series only have an `id` after being added
    var id: Int { guid ?? (tvdbId + 100_000) }

    // the remapped `id` field
    private(set) var guid: Int?

    // used by deeplinks to switch instances
    private(set) var instanceId: Instance.ID?

    let title: String
    let titleSlug: String?
    let sortTitle: String

    let tvdbId: Int
    let tvRageId: Int?
    let tvMazeId: Int?
    let imdbId: String?
    let tmdbId: Int?

    let status: SeriesStatus
    var seriesType: SeriesType

    let path: String?
    let folder: String?
    var qualityProfileId: Int?
    var rootFolderPath: String?
    let certification: String?

    let year: Int
    let runtime: Int
    let airTime: String?
    let ended: Bool
    var seasonFolder: Bool
    let useSceneNumbering: Bool

    let added: Date
    let firstAired: Date?
    let lastAired: Date?
    let nextAiring: Date?
    let previousAiring: Date?

    var monitored: Bool
    var monitorNewItems: SeriesMonitorNewItems?

    let overview: String?
    let network: String?

    let originalLanguage: MediaLanguage?

    let alternateTitles: [MediaAlternateTitle]?

    var seasons: [Season]

    var tags: [Int]
    let genres: [String]
    let images: [MediaImage]
    let ratings: SeriesRatings?
    var statistics: SeriesStatistics?

    var addOptions: SeriesAddOptions?

    // Sonarr v3
    let languageProfileId: Int = 1

    enum CodingKeys: String, CodingKey {
        case guid = "id"
        case title
        case titleSlug
        case sortTitle
        case tvdbId
        case tvRageId
        case tvMazeId
        case imdbId
        case tmdbId
        case status
        case seriesType
        case path
        case folder
        case qualityProfileId
        case rootFolderPath
        case certification
        case year
        case runtime
        case airTime
        case ended
        case seasonFolder
        case useSceneNumbering
        case added
        case firstAired
        case lastAired
        case nextAiring
        case previousAiring
        case monitored
        case monitorNewItems
        case overview
        case network
        case originalLanguage
        case alternateTitles
        case seasons
        case tags
        case genres
        case images
        case ratings
        case statistics
        case addOptions
        case languageProfileId
    }

    var exists: Bool {
        guid != nil
    }

    var ratingScore: Float {
        guard let votes = ratings?.votes, votes > 0 else { return 0 }
        guard let rating = ratings?.value else { return 0 }

        return rating * log(Float(votes) + 1)
    }

    var sortYear: TimeInterval {
        if let date = firstAired { return date.timeIntervalSince1970 }
        if year <= 0 { return Date.distantFuture.timeIntervalSince1970 }

        return DateComponents(calendar: .current, year: year).date?.timeIntervalSince1970
            ?? Date.distantFuture.timeIntervalSince1970
    }

    var isDownloaded: Bool {
        (statistics?.percentOfEpisodes ?? 0) >= 100
    }

    var isWaiting: Bool {
        if let premiere = firstAired { return premiere > Date.now }
        return status == .upcoming || year == 0 || seasons.isEmpty
    }

    var remotePoster: String? {
        if let remote = self.images.first(where: { $0.coverType == "poster" }) {
            return remote.remoteURL
        }

        return nil
    }

    var queueKey: QueueKey? {
        instanceId.map { .series(instanceId: $0, id: id) }
    }

    var posterFilename: String {
        year > 0 ? "\(title) (\(year))" : title
    }

    var genreLabel: String {
        genres.prefix(3)
            .map { $0.replacingOccurrences(of: "Science Fiction", with: "Sci-Fi") }
            .formattedList()
    }

    var stateLabel: String {
        if isDownloaded {
            return String(localized: "Downloaded", comment: "State of media item")
        }

        if isWaiting {
            return String(localized: "Unreleased", comment: "State of media item")
        }

        if monitored && percentOfEpisodes < 100 {
            return episodeFileCount == 0
                ? String(localized: "Missing", comment: "State of media item")
                : String(localized: "Missing Episodes", comment: "State of media item")
        }

        return String(localized: "Unwanted", comment: "State of media item")
    }

    var yearLabel: String {
        year > 0 ? String(year) : String(localized: "TBA")
    }

    var runtimeLabel: String? {
        guard runtime > 0 else { return nil }
        return formatRuntime(runtime)
    }

    var sizeLabel: String? {
        guard let bytes = statistics?.sizeOnDisk, bytes > 0 else { return nil }
        return formatBytes(bytes)
    }

    var certificationLabel: String {
        let fallback = String(localized: "Unrated", comment: "No age/audience rating available")

        guard let rating = certification else { return fallback }
        guard !rating.isEmpty, rating != "0" else { return fallback }

        return rating
    }

    var seasonCount: Int {
        seasons.count(where: { $0.seasonNumber != 0 })
    }

    var episodeCount: Int {
        statistics?.episodeCount ?? 0
    }

    var episodeFileCount: Int {
        statistics?.episodeFileCount ?? 0
    }

    var percentOfEpisodes: Float {
        statistics?.percentOfEpisodes ?? 0
    }

    func seasonById(_ id: Season.ID) -> Season? {
        seasons.first { $0.id == id }
    }

    func alternateTitlesString() -> String {
        alternateTitles?.map(\.title).joined(separator: " ") ?? ""
    }
}

extension Series {
    #if !os(tvOS)
        func searchableItem(poster: URL?) -> CSSearchableItem {
            let attributes = CSSearchableItemAttributeSet(contentType: UTType.movie)
            attributes.title = title
            attributes.genre = genres.first
            attributes.addedDate = added
            attributes.thumbnailURL = poster
            attributes.contentRating = NSNumber(value: certification == "R")
            attributes.userCurated = NSNumber(value: monitored)
            attributes.userOwned = NSNumber(value: (statistics?.percentOfEpisodes ?? 0) > 0)

            attributes.contentDescription = [yearLabel, runtimeLabel, String(localized: "\(seasonCount) Season")]
                .compactMap { $0 }
                .joined(separator: " · ")

            if let titles = alternateTitles {
                attributes.keywords = titles
                    .filter { $0.title == title }
                    .map { $0.title }
            }

            return CSSearchableItem(
                uniqueIdentifier: "series:\(id):\(instanceId?.uuidString ?? "")",
                domainIdentifier: instanceId?.uuidString,
                attributeSet: attributes
            )
        }
    #endif

    var searchableHash: String {
        "\(id):\(sortTitle):\(year):\(runtime):\(seasonCount)"
    }
}

enum SeriesStatus: String, Equatable, Codable {
    case continuing
    case ended
    case upcoming
    case deleted

    var label: String {
        switch self {
        case .continuing: String(localized: "Continuing", comment: "(Single word) Series status")
        case .ended: String(localized: "Ended", comment: "(Single word) Series status")
        case .upcoming: String(localized: "Upcoming", comment: "(Single word) Series status")
        case .deleted: String(localized: "Deleted", comment: "(Single word) Series status")
        }
    }

    var icon: Image {
        switch self {
        case .continuing: Image(systemName: "play.fill")
        case .ended: Image(systemName: "stop.fill")
        case .upcoming: Image(systemName: "clock")
        case .deleted: Image(systemName: "xmark.circle")
        }
    }
}

enum SeriesType: String, Equatable, Codable, Identifiable, CaseIterable {
    var id: Self { self }

    case standard
    case daily
    case anime

    var label: String {
        switch self {
        case .standard: String(localized: "Standard", comment: "Series type")
        case .daily: String(localized: "Daily", comment: "Series type")
        case .anime: String(localized: "Anime", comment: "Series type")
        }
    }
}

struct SeriesRatings: Equatable, Codable {
    let votes: Int
    let value: Float
}

struct SeriesStatistics: Equatable, Codable {
    let sizeOnDisk: Int
    let seasonCount: Int
    let episodeCount: Int
    let episodeFileCount: Int
    let totalEpisodeCount: Int
    let percentOfEpisodes: Float
    let releaseGroups: [String]?
}

enum SeriesMonitorNewItems: String, Equatable, Codable {
    case all
    case none
}

struct SeriesAddOptions: Equatable, Codable {
    var monitor: SeriesMonitorType
    var searchForMissingEpisodes: Bool?
    var searchForCutoffUnmetEpisodes: Bool?

    var search: SeriesSearchType {
        get {
            switch (searchForMissingEpisodes ?? false, searchForCutoffUnmetEpisodes ?? false) {
            case (true, true): .missingAndCutoffUnmet
            case (true, false): .missing
            case (false, true): .cutoffUnmet
            case (false, false): .none
            }
        }
        set {
            searchForMissingEpisodes = [.missing, .missingAndCutoffUnmet].contains(newValue)
            searchForCutoffUnmetEpisodes = [.cutoffUnmet, .missingAndCutoffUnmet].contains(newValue)
        }
    }
}

enum SeriesSearchType: Identifiable, CaseIterable {
    var id: Self { self }

    case none
    case missing
    case cutoffUnmet
    case missingAndCutoffUnmet

    var label: String {
        switch self {
        case .none: String(localized: "None", comment: "Series search option")
        case .missing: String(localized: "Missing", comment: "Series search option")
        case .cutoffUnmet: String(localized: "Cutoff Unmet", comment: "Series search option")
        case .missingAndCutoffUnmet: String(localized: "Missing & Cutoff Unmet", comment: "Series search option")
        }
    }
}

enum SeriesMonitorType: String, Codable, Identifiable, CaseIterable {
    var id: Self { self }

    case unknown
    case all
    case future
    case missing
    case existing
    case firstSeason
    case lastSeason
    case latestSeason // obsolete
    case pilot
    case recent
    case monitorSpecials
    case unmonitorSpecials
    case none
    case skip

    var label: String {
        switch self {
        case .unknown: String(localized: "Unknown")
        case .all: String(localized: "All Episodes", comment: "Series monitoring option")
        case .future: String(localized: "Future Episodes", comment: "Series monitoring option")
        case .missing: String(localized: "Missing Episodes", comment: "Series monitoring option")
        case .existing: String(localized: "Existing Episodes", comment: "Series monitoring option")
        case .recent: String(localized: "Recent Episodes", comment: "Series monitoring option")
        case .pilot: String(localized: "Pilot Episode", comment: "Series monitoring option")
        case .firstSeason: String(localized: "First Season", comment: "Series monitoring option")
        case .lastSeason: String(localized: "Last Season", comment: "Series monitoring option")
        case .latestSeason: ""
        case .monitorSpecials: String(localized: "Monitor Specials", comment: "Series monitoring option")
        case .unmonitorSpecials: String(localized: "Unmonitor Specials", comment: "Series monitoring option")
        case .none: String(localized: "None", comment: "Series monitoring option")
        case .skip: ""
        }
    }
}

struct SeriesEditorResource: Codable {
    let seriesIds: [Int]
    let monitored: Bool?
    let monitorNewItems: SeriesMonitorNewItems
    let seriesType: SeriesType
    let seasonFolder: Bool?
    let qualityProfileId: Int?
    let rootFolderPath: String?
    let tags: [Int]
    let applyTags: String
    let moveFiles: Bool?
}

extension Series: InstanceScoped {
    mutating func stamp(_ instance: Instance.ID?) {
        instanceId = instance
    }
}

extension Series {
    static var void: Self {
        .init(
            title: "", titleSlug: nil, sortTitle: "", tvdbId: 0, tvRageId: nil, tvMazeId: nil, imdbId: nil, tmdbId: nil, status: .deleted, seriesType: .standard,
            path: nil, folder: nil, certification: nil, year: 0, runtime: 0, airTime: nil, ended: false, seasonFolder: false, useSceneNumbering: false, added: Date.now,
            firstAired: nil, lastAired: nil, nextAiring: nil, previousAiring: nil, monitored: false, overview: nil, network: nil,
            originalLanguage: MediaLanguage(id: 0, name: nil), alternateTitles: nil, seasons: [], tags: [], genres: [], images: [], ratings: nil, statistics: nil
        )
    }
}
