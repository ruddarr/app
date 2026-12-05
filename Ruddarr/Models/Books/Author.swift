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

