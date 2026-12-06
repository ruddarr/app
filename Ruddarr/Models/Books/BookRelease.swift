import Foundation

// `GET /api/v1/release?bookId=` wraps the releases, unlike Radarr and Sonarr
struct BookReleaseSearch: Codable {
    let releases: [BookRelease]

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)

        releases = try values.decodeLossyArrayIfPresent([BookRelease].self, forKey: .releases) ?? []
    }
}

struct BookRelease: Identifiable, Codable {
    var id: String { guid }

    let guid: String
    let title: String
    let size: Int
    let ageMinutes: Float
    let rejected: Bool
    let downloadAllowed: Bool

    let network: ReleaseProtocol
    let indexerId: Int
    let indexer: String?
    let seeders: Int?
    let leechers: Int?

    let quality: MediaQuality
    let rejections: [String]
    let narrator: String?
    let infoUrl: String?

    enum CodingKeys: String, CodingKey {
        case guid
        case title
        case size
        case ageMinutes
        case rejected
        case downloadAllowed
        case network = "protocol"
        case indexerId
        case indexer
        case seeders
        case leechers
        case quality
        case rejections
        case narrator
        case infoUrl
    }

    var isTorrent: Bool {
        network == .torrent
    }

    var qualityLabel: String {
        quality.quality.name ?? String(localized: "Unknown")
    }

    var sizeLabel: String {
        formatBytes(size)
    }

    var ageLabel: String {
        formatAge(ageMinutes)
    }

    var typeLabel: String {
        isTorrent ? "\(network.label) (\(seeders ?? 0)/\(leechers ?? 0))" : network.label
    }

    var indexerLabel: String {
        indexer.map(formatIndexer) ?? String(indexerId)
    }
}
