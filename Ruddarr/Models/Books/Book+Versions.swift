import Foundation

extension Book {
    // Chaptarr tracks another narration of a book as a copy pinned to that edition
    var isEditionCopy: Bool {
        titleSlug?.contains("_wanted_") == true
    }

    // The book and its edition copies share a work and format
    var versionKey: String? {
        foreignBookId.map { "\(mediaType ?? ""):\($0)" }
    }
}

extension [Book] {
    // Edition copies are listed on their book's screen, not next to it
    func groupingEditionCopies() -> [Book] {
        let books = Set(filter { !$0.isEditionCopy }.compactMap(\.versionKey))
        return filter { !$0.isEditionCopy || !books.contains($0.versionKey ?? "") }
    }
}
