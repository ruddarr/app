import Foundation

// An edition from `GET /api/v1/edition?bookId=`. The raw `resource` is kept because
// `PUT /api/v1/book/{id}` overwrites every field of a submitted edition, not only `monitored`.
struct BookEditionDetails: Identifiable, Decodable {
    let id: Int
    let title: String?
    let format: String?
    let narrator: String?
    let publisher: String?
    let language: String?
    let releaseDate: Date?
    let pageCount: Int?
    let durationSeconds: Int?
    let monitored: Bool

    let resource: JSONValue

    enum CodingKeys: String, CodingKey {
        case id, title, format, narrator, publisher, language, releaseDate, pageCount, durationSeconds, monitored
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)

        id = try values.decode(Int.self, forKey: .id)
        title = try values.decodeIfPresent(String.self, forKey: .title)
        format = try values.decodeIfPresent(String.self, forKey: .format)
        narrator = try values.decodeIfPresent(String.self, forKey: .narrator)
        publisher = try values.decodeIfPresent(String.self, forKey: .publisher)
        language = try values.decodeIfPresent(String.self, forKey: .language)
        releaseDate = try? values.decodeIfPresent(Date.self, forKey: .releaseDate)
        pageCount = try values.decodeIfPresent(Int.self, forKey: .pageCount)
        durationSeconds = try values.decodeIfPresent(Int.self, forKey: .durationSeconds)
        monitored = try values.decodeIfPresent(Bool.self, forKey: .monitored) ?? false

        resource = try JSONValue(from: decoder)
    }

    var detailsLabel: String {
        var details: [String?] = [publisher, releaseDate?.formatted(.dateTime.year()), language?.uppercased()]

        if let seconds = durationSeconds, seconds > 0 {
            details.append(formatRuntime(seconds / 60))
        } else if let pages = pageCount, pages > 0 {
            details.append(String(localized: "\(pages) Page", comment: "Number of pages in a book"))
        }

        return details.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// `PUT /api/v1/book/{id}` body that selects one edition, or any edition when `edition` is `nil`
struct BookEditionUpdate: Encodable {
    let id: Int
    let monitored: Bool
    let anyEditionOk: Bool
    let editions: [JSONValue]

    init(bookId: Int, monitored: Bool, edition: BookEditionDetails?) {
        self.id = bookId
        self.monitored = monitored // omitting it would unmonitor the book
        anyEditionOk = edition == nil
        editions = edition.map { [$0.resource.setting("monitored", to: .bool(true))] } ?? []
    }
}

enum JSONValue: Codable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()

        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    func setting(_ key: String, to value: JSONValue) -> JSONValue {
        guard case .object(var object) = self else { return self }
        object[key] = value
        return .object(object)
    }
}
