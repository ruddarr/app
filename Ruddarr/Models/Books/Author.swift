import Foundation

// A tracked author from `GET /api/v1/author`. Separate from `BookAuthor`, which is sent back when adding books.
struct Author: Identifiable, Equatable, Codable {
    let id: Int
    let authorName: String
    let sortName: String?
    let overview: String?
    let images: [MediaImage]
    let audiobookStatistics: Statistics?
    let ebookStatistics: Statistics?

    let audiobookMonitored: Bool?
    let ebookMonitored: Bool?
    let audiobookMonitorNewItems: String?
    let ebookMonitorNewItems: String?
    let audiobookQualityProfileId: Int?
    let ebookQualityProfileId: Int?
    let audiobookMetadataProfileId: Int?
    let ebookMetadataProfileId: Int?
    let audiobookRootFolderPath: String?
    let ebookRootFolderPath: String?
    let audiobookTags: [Int]?
    let ebookTags: [Int]?

    struct Statistics: Equatable, Codable {
        let bookCount: Int?
        let availableBookCount: Int?
        let sizeOnDisk: Int?
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)

        id = try values.decode(Int.self, forKey: .id)
        authorName = try values.decodeIfPresent(String.self, forKey: .authorName) ?? ""
        sortName = try values.decodeIfPresent(String.self, forKey: .sortName)
        overview = try values.decodeIfPresent(String.self, forKey: .overview)
        images = try values.decodeLossyArrayIfPresent([MediaImage].self, forKey: .images) ?? []
        audiobookStatistics = try? values.decodeIfPresent(Statistics.self, forKey: .audiobookStatistics)
        ebookStatistics = try? values.decodeIfPresent(Statistics.self, forKey: .ebookStatistics)

        audiobookMonitored = try values.decodeIfPresent(Bool.self, forKey: .audiobookMonitored)
        ebookMonitored = try values.decodeIfPresent(Bool.self, forKey: .ebookMonitored)
        audiobookMonitorNewItems = try values.decodeIfPresent(String.self, forKey: .audiobookMonitorNewItems)
        ebookMonitorNewItems = try values.decodeIfPresent(String.self, forKey: .ebookMonitorNewItems)
        audiobookQualityProfileId = try values.decodeIfPresent(Int.self, forKey: .audiobookQualityProfileId)
        ebookQualityProfileId = try values.decodeIfPresent(Int.self, forKey: .ebookQualityProfileId)
        audiobookMetadataProfileId = try values.decodeIfPresent(Int.self, forKey: .audiobookMetadataProfileId)
        ebookMetadataProfileId = try values.decodeIfPresent(Int.self, forKey: .ebookMetadataProfileId)
        audiobookRootFolderPath = try values.decodeIfPresent(String.self, forKey: .audiobookRootFolderPath)
        ebookRootFolderPath = try values.decodeIfPresent(String.self, forKey: .ebookRootFolderPath)
        audiobookTags = try values.decodeIfPresent([Int].self, forKey: .audiobookTags)
        ebookTags = try values.decodeIfPresent([Int].self, forKey: .ebookTags)
    }

    func settings(_ mediaType: BookSort.BookMediaType) -> AuthorSettings {
        let ebook = mediaType == .ebook

        return AuthorSettings(
            monitored: (ebook ? ebookMonitored : audiobookMonitored) ?? false,
            monitorNewItems: (ebook ? ebookMonitorNewItems : audiobookMonitorNewItems) ?? "none",
            qualityProfileId: (ebook ? ebookQualityProfileId : audiobookQualityProfileId) ?? 0,
            metadataProfileId: (ebook ? ebookMetadataProfileId : audiobookMetadataProfileId) ?? 0,
            rootFolderPath: (ebook ? ebookRootFolderPath : audiobookRootFolderPath) ?? "",
            tags: (ebook ? ebookTags : audiobookTags) ?? []
        )
    }

    var remotePoster: String? {
        images.first { $0.coverType == "poster" }?.remoteURL ?? images.first?.remoteURL
    }

    func statistics(_ mediaType: BookSort.BookMediaType) -> Statistics? {
        mediaType == .ebook ? ebookStatistics : audiobookStatistics
    }

    func booksLabel(_ mediaType: BookSort.BookMediaType, size showSize: Bool = true) -> String {
        let stats = statistics(mediaType)
        let label = String(localized: "\(stats?.availableBookCount ?? 0) of \(stats?.bookCount ?? 0) Books")

        guard showSize, let size = stats?.sizeOnDisk, size > 0 else { return label }

        return "\(label) · \(formatBytes(size))"
    }
}

// The settings of one format, since Chaptarr keeps separate audiobook and eBook settings per author
struct AuthorSettings: Equatable {
    var monitored: Bool
    var monitorNewItems: String // "all", "none" or "new"
    var qualityProfileId: Int
    var metadataProfileId: Int
    var rootFolderPath: String
    var tags: [Int]
}

// `PUT /api/v1/author/editor` body, which only changes the fields it's sent
struct AuthorEditorResource: Encodable {
    let authorIds: [Int]
    let mediaType: String
    let tags: [Int]
    let applyTags: String = "replace"
    let moveFiles: Bool

    private var audiobookMonitored: Bool?
    private var audiobookMonitorNewItems: String?
    private var audiobookQualityProfileId: Int?
    private var audiobookMetadataProfileId: Int?
    private var audiobookRootFolderPath: String?
    private var ebookMonitored: Bool?
    private var ebookMonitorNewItems: String?
    private var ebookQualityProfileId: Int?
    private var ebookMetadataProfileId: Int?
    private var ebookRootFolderPath: String?

    init(authorId: Int, settings: AuthorSettings, mediaType: BookSort.BookMediaType, moveFiles: Bool = false) {
        self.authorIds = [authorId]
        self.moveFiles = moveFiles
        self.mediaType = mediaType.rawValue
        self.tags = settings.tags

        if mediaType == .ebook {
            ebookMonitored = settings.monitored
            ebookMonitorNewItems = settings.monitorNewItems
            ebookQualityProfileId = settings.qualityProfileId
            ebookMetadataProfileId = settings.metadataProfileId
            ebookRootFolderPath = settings.rootFolderPath
        } else {
            audiobookMonitored = settings.monitored
            audiobookMonitorNewItems = settings.monitorNewItems
            audiobookQualityProfileId = settings.qualityProfileId
            audiobookMetadataProfileId = settings.metadataProfileId
            audiobookRootFolderPath = settings.rootFolderPath
        }
    }
}

// `DELETE /api/v1/author/editor` body that removes the author in both formats
struct AuthorDeleteResource: Encodable {
    let authorIds: [Int]
    let deleteFiles: Bool
    let addImportListExclusion: Bool
    let applyToBothFormats: Bool = true
}
