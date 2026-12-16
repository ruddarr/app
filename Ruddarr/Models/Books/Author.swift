import Foundation

// A tracked author from `GET /api/v1/author`. Separate from `BookAuthor`, which is sent back when adding books.
struct Author: Identifiable, Equatable, Decodable {
    let id: Int
    let authorName: String
    let sortName: String?
    let overview: String?
    let images: [MediaImage]
    let audiobookStatistics: Statistics?
    let ebookStatistics: Statistics?

    let audiobook: AuthorSettings
    let ebook: AuthorSettings

    // Its book counts only include monitored books, so they're counted from the library instead
    struct Statistics: Equatable, Decodable {
        let sizeOnDisk: Int?
    }

    enum CodingKeys: String, CodingKey {
        case id, authorName, sortName, overview, images, audiobookStatistics, ebookStatistics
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

        audiobook = try AuthorSettings(from: decoder, mediaType: .audiobook)
        ebook = try AuthorSettings(from: decoder, mediaType: .ebook)
    }

    func settings(_ mediaType: BookSort.BookMediaType) -> AuthorSettings {
        mediaType == .ebook ? ebook : audiobook
    }

    var remotePoster: String? {
        images.first { $0.coverType == "poster" }?.remoteURL ?? images.first?.remoteURL
    }

    func statistics(_ mediaType: BookSort.BookMediaType) -> Statistics? {
        mediaType == .ebook ? ebookStatistics : audiobookStatistics
    }

    func booksLabel(_ books: [Book], _ mediaType: BookSort.BookMediaType, size showSize: Bool = true) -> String {
        let label = String(localized: "\(books.filter(\.hasFiles).count) of \(books.count) Books")

        guard showSize, let size = statistics(mediaType)?.sizeOnDisk, size > 0 else { return label }

        return "\(label) · \(formatBytes(size))"
    }
}

// The settings of one format. Chaptarr keeps a set per author for each format, as
// `audiobookMonitored`, `ebookMonitored` and so on, so the keys are prefixed with the media type.
struct AuthorSettings: Equatable {
    var monitored: Bool
    var monitorNewItems: String // "all", "none" or "new"
    var qualityProfileId: Int
    var metadataProfileId: Int
    var rootFolderPath: String
    var tags: [Int]

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }

        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
        init(_ mediaType: BookSort.BookMediaType, _ name: String) { stringValue = mediaType.rawValue + name }
    }

    init(from decoder: any Decoder, mediaType: BookSort.BookMediaType) throws {
        let values = try decoder.container(keyedBy: Key.self)

        func value<T: Decodable>(_ name: String) throws -> T? {
            try values.decodeIfPresent(T.self, forKey: Key(mediaType, name))
        }

        monitored = try value("Monitored") ?? false
        monitorNewItems = try value("MonitorNewItems") ?? "none"
        qualityProfileId = try value("QualityProfileId") ?? 0
        metadataProfileId = try value("MetadataProfileId") ?? 0
        rootFolderPath = try value("RootFolderPath") ?? ""
        tags = try value("Tags") ?? []
    }

    // Tags aren't prefixed in the editor, they're sent as `tags` with `applyTags`
    func encode(to encoder: any Encoder, mediaType: BookSort.BookMediaType) throws {
        var values = encoder.container(keyedBy: Key.self)

        try values.encode(monitored, forKey: Key(mediaType, "Monitored"))
        try values.encode(monitorNewItems, forKey: Key(mediaType, "MonitorNewItems"))
        try values.encode(qualityProfileId, forKey: Key(mediaType, "QualityProfileId"))
        try values.encode(metadataProfileId, forKey: Key(mediaType, "MetadataProfileId"))
        try values.encode(rootFolderPath, forKey: Key(mediaType, "RootFolderPath"))
    }
}

// `PUT /api/v1/author/editor` body, which only changes the fields it's sent
struct AuthorEditorResource: Encodable {
    let authorIds: [Int]
    let mediaType: BookSort.BookMediaType
    let settings: AuthorSettings
    let moveFiles: Bool

    enum CodingKeys: String, CodingKey {
        case authorIds, mediaType, tags, applyTags, moveFiles
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)

        try values.encode(authorIds, forKey: .authorIds)
        try values.encode(mediaType, forKey: .mediaType)
        try values.encode(settings.tags, forKey: .tags)
        try values.encode("replace", forKey: .applyTags)
        try values.encode(moveFiles, forKey: .moveFiles)
        try settings.encode(to: encoder, mediaType: mediaType)
    }
}

// `DELETE /api/v1/author/editor` body that removes the author in both formats
struct AuthorDeleteResource: Encodable {
    let authorIds: [Int]
    let deleteFiles: Bool
    let addImportListExclusion: Bool
    let applyToBothFormats: Bool = true
}
