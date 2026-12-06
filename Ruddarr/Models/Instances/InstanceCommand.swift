enum InstanceCommand {
    case refreshMovie(_ ids: [Movie.ID])
    case search(_ ids: [Movie.ID])

    case refreshSeries(_ series: Series.ID)
    case seriesSearch(_ series: Series.ID)
    case seasonSearch(_ series: Series.ID, season: Season.ID)
    case episodeSearch(_ ids: [Episode.ID])

    case refreshBook(_ book: Book.ID)
    case refreshAuthor(_ author: Author.ID)
    case authorSearch(_ author: Author.ID)
    case bookSearch(_ ids: [Book.ID])

    case refreshDownloads

    case manualImport(_ files: [ImportableFile])

    var payload: any Payload {
        switch self {
        case .refreshMovie(let ids):
            RadarrPayload(name: "RefreshMovie", movieIds: ids)
        case .search(let ids):
            RadarrPayload(name: "MoviesSearch", movieIds: ids)
        case .refreshSeries(let series):
            SonarrPayload(name: "RefreshSeries", seriesId: series)
        case .seriesSearch(let series):
            SonarrPayload(name: "SeriesSearch", seriesId: series)
        case .seasonSearch(let series, let season):
            SonarrPayload(name: "SeasonSearch", seriesId: series, seasonNumber: season)
        case .episodeSearch(let ids):
            SonarrPayload(name: "EpisodeSearch", episodeIds: ids)
        case .refreshBook(let book):
            ChaptarrPayload(name: "RefreshBook", bookId: book)
        case .refreshAuthor(let author):
            ChaptarrPayload(name: "RefreshAuthor", authorId: author)
        case .authorSearch(let author):
            ChaptarrPayload(name: "AuthorSearch", authorId: author)
        case .bookSearch(let ids):
            ChaptarrPayload(name: "BookSearch", bookIds: ids)
        case .refreshDownloads:
            GenericPayload(name: "RefreshMonitoredDownloads")
        case .manualImport(let files):
            ImportPayload(files: files.map { ImportableResource.from($0) })
        }
    }

    protocol Payload: Encodable {
        var name: String { get }
    }

    struct GenericPayload: Payload {
        let name: String
    }

    struct RadarrPayload: Payload {
        let name: String
        let movieIds: [Int]?

        init(name: String, movieIds: [Int]? = nil) {
            self.name = name
            self.movieIds = movieIds
        }
    }

    struct SonarrPayload: Payload {
        let name: String
        let seriesId: Int?
        let seasonNumber: Int?
        let episodeIds: [Int]?

        init(name: String, seriesId: Int? = nil, seasonNumber: Int? = nil, episodeIds: [Int]? = nil) {
            self.name = name
            self.seriesId = seriesId
            self.seasonNumber = seasonNumber
            self.episodeIds = episodeIds
        }
    }

    struct ChaptarrPayload: Payload {
        let name: String
        let authorId: Int?
        let bookId: Int?
        let bookIds: [Int]?

        init(name: String, authorId: Int? = nil, bookId: Int? = nil, bookIds: [Int]? = nil) {
            self.name = name
            self.authorId = authorId
            self.bookId = bookId
            self.bookIds = bookIds
        }
    }

    struct ImportPayload: Payload {
        let name: String = "ManualImport"
        let files: [ImportableResource]
        let importMode: String = "auto"
    }
}

struct DownloadReleaseCommand: Codable {
    let guid: String
    let indexerId: Int

    // Radarr
    private(set) var movieId: Int?

    // Sonarr (season)
    private(set) var seriesId: Int?
    private(set) var seasonNumber: Int?

    // Sonarr (episode)
    private(set) var episodeId: Int?

    // Sonarr v5
    private(set) var searchInfo: SearchInfo?

    // Chaptarr
    private(set) var bookId: Int?

    struct SearchInfo: Codable {
        var seriesId: Int?
        var seasonNumber: Int?
        var episodeId: Int?
    }

    init(guid: String, indexerId: Int, movieId: Int?) {
        self.guid = guid
        self.indexerId = indexerId
        self.movieId = movieId
    }

    init(guid: String, indexerId: Int, seriesId: Int?, seasonId: Int?) {
        self.guid = guid
        self.indexerId = indexerId
        self.seriesId = seriesId
        self.seasonNumber = seasonId

        if seriesId != nil || seasonId != nil {
            self.searchInfo = SearchInfo(seriesId: seriesId, seasonNumber: seasonId)
        }
    }

    init(guid: String, indexerId: Int, bookId: Int?) {
        self.guid = guid
        self.indexerId = indexerId
        self.bookId = bookId
    }

    init(guid: String, indexerId: Int, episodeId: Int?) {
        self.guid = guid
        self.indexerId = indexerId
        self.episodeId = episodeId

        if episodeId != nil {
            self.searchInfo = SearchInfo(episodeId: episodeId)
        }
    }
}
