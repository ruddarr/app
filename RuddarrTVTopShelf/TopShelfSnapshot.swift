import Foundation

// Compiled into both RuddarrTV (writes it) and the Top Shelf extension (reads it),
// so it must only depend on Foundation.
struct TopShelfSnapshot: Codable, Equatable, Sendable {
    var sections: [Section]

    struct Section: Codable, Equatable, Sendable {
        let id: String
        let title: String
        let items: [Item]
    }

    struct Item: Codable, Equatable, Sendable {
        let id: String
        let title: String
        let poster: URL?
        let url: URL
    }

    var isEmpty: Bool {
        sections.allSatisfy(\.items.isEmpty)
    }
}

extension TopShelfSnapshot {
    nonisolated static let group = "group.com.ruddarr"
    nonisolated static let key = "topShelfSnapshot"

    nonisolated static func load() -> Self? {
        guard let data = UserDefaults(suiteName: group)?.data(forKey: key) else {
            return nil
        }

        return try? JSONDecoder().decode(Self.self, from: data)
    }

    nonisolated func save() {
        guard let data = try? JSONEncoder().encode(self) else {
            return
        }

        UserDefaults(suiteName: Self.group)?.set(data, forKey: Self.key)
    }
}
