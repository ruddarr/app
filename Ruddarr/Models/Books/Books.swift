import SwiftUI
import Sentry

struct BookSearchResult: Codable, Sendable {
    let authors: [AuthorSearchMatch]
    let books: [BookSearchMatch]

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)

        authors = try values.decodeLossyArrayIfPresent([AuthorSearchMatch].self, forKey: .authors) ?? []
        books = try values.decodeLossyArrayIfPresent([BookSearchMatch].self, forKey: .books) ?? []
    }
}

struct BookSearchMatch: Codable, Sendable {
    let id: Int
    let authorName: String?
}

struct AuthorSearchMatch: Codable, Sendable {
    let id: Int
    let name: String?
}

struct BooksPage: Codable, Sendable {
    var records: [Book]
    let totalCount: Int

    init(records: [Book], totalCount: Int) {
        self.records = records
        self.totalCount = totalCount
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)

        records = try values.decodeLossyArrayIfPresent([Book].self, forKey: .records) ?? []
        totalCount = try values.decodeIfPresent(Int.self, forKey: .totalCount) ?? 0
    }
}

@MainActor
@Observable
class Books {
    var instance: Instance

    var items: [Book] = []
    var itemsCount: Int = 0

    var cachedItems: [Book] = []

    var authors: [Author] = []
    var authorLibrary: [Author.ID: [Book]] = [:] // the library books of each author, for their counts
    private var authorLibraryType: BookSort.BookMediaType?
    var authorItems: [Book] = [] // the library books of the author being viewed
    private var cachedSeries: [Int: [BookSeries]] = [:]

    var error: API.Error?
    var errorBinding: Binding<Bool> { .init(get: { self.error != nil }, set: { _ in }) }

    var isWorking: Bool = false
    var isFiltering: Bool = false
    var isLoadingMore: Bool = false
    var isMonitoring: Book.ID = 0

    private var sortAndFilterTask: Task<Void, Never>?

    enum Operation {
        case fetch(BookSort)
        case fetchAuthors(BookSort.BookMediaType, refresh: Bool)
        case fetchAuthorBooks(Int)
        case updateAuthor(Author, AuthorSettings, BookSort.BookMediaType, Bool)
        case deleteAuthor(Author, Bool, Bool)
        case get(Book)
        case add(Book)
        case delete(Book, Bool, Bool)
        case selectEdition(Book, BookEditionDetails?)
        case download(String, Int, Book.ID?)
        case command(InstanceCommand)
    }

    init(_ instance: Instance) {
        self.instance = instance
    }

    func updateCachedItems(_ sort: BookSort, _ searchQuery: String) {
        sortAndFilterTask?.cancel()

        let query = searchQuery.trimmed()

        guard query.isEmpty else {
            isFiltering = true

            sortAndFilterTask = Task(priority: .userInitiated) {
                let results = (try? await dependencies.api.chaptarr.search(instance, query)) ?? []

                guard !Task.isCancelled else { return }

                cachedItems = results.filter(sort.filter)
                isFiltering = false
            }

            return
        }

        cachedItems = items
        isFiltering = false
    }

    func byId(_ id: Book.ID) -> Book? {
        items.first { $0.id == id } ?? cachedItems.first { $0.id == id } ?? authorItems.first { $0.id == id }
    }

    // The book and its edition copies, the book first
    func versions(of book: Book) -> [Book] {
        guard let key = book.versionKey else { return [book] }

        var seen: Set<Book.ID> = []

        return (items + cachedItems + authorItems)
            .filter { $0.versionKey == key && seen.insert($0.id).inserted }
            .sorted { !$0.isEditionCopy && $1.isEditionCopy }
    }

    func binding(for id: Book.ID) -> Binding<Book>? {
        guard let displayed = byId(id) else { return nil }

        return Binding(
            get: { [weak self] in
                self?.byId(id) ?? displayed
            },
            set: { [weak self] book in
                if let index = self?.items.firstIndex(where: { $0.id == id }) {
                    self?.items[index] = book
                }

                if let index = self?.cachedItems.firstIndex(where: { $0.id == id }) {
                    self?.cachedItems[index] = book
                }

                if let index = self?.authorItems.firstIndex(where: { $0.id == id }) {
                    self?.authorItems[index] = book
                }
            }
        )
    }

    func fetch(_ sort: BookSort) async -> Bool {
        await request(.fetch(sort))
    }

    func fetchAuthors(_ mediaType: BookSort.BookMediaType, refresh: Bool = false) async -> Bool {
        await request(.fetchAuthors(mediaType, refresh: refresh))
    }

    func fetchAuthorBooks(_ authorId: Int) async -> Bool {
        await request(.fetchAuthorBooks(authorId))
    }

    func updateAuthor(
        _ author: Author, _ settings: AuthorSettings, _ mediaType: BookSort.BookMediaType, moveFiles: Bool = false
    ) async -> Bool {
        await request(.updateAuthor(author, settings, mediaType, moveFiles))
    }

    func deleteAuthor(_ author: Author, addExclusion: Bool, deleteFiles: Bool) async -> Bool {
        await request(.deleteAuthor(author, addExclusion, deleteFiles))
    }

    func series(_ authorId: Int) -> [BookSeries]? {
        cachedSeries[authorId]
    }

    func fetchSeries(_ authorId: Int) async -> [BookSeries] {
        if let cached = cachedSeries[authorId] {
            return cached
        }

        guard let fetched = try? await dependencies.api.chaptarr.series(authorId, instance) else {
            return []
        }

        cachedSeries[authorId] = fetched

        return fetched
    }

    func get(_ book: Book) async -> Bool {
        await request(.get(book))
    }

    func add(_ book: Book) async -> Bool {
        await request(.add(book))
    }

    func selectEdition(_ edition: BookEditionDetails?, of book: Book) async -> Bool {
        await request(.selectEdition(book, edition))
    }

    func delete(_ book: Book, addExclusion: Bool, deleteFiles: Bool) async -> Bool {
        await request(.delete(book, addExclusion, deleteFiles))
    }

    func download(guid: String, indexerId: Int, bookId: Book.ID?) async -> Bool {
        await request(.download(guid, indexerId, bookId))
    }

    func command(_ command: InstanceCommand) async -> Bool {
        await request(.command(command))
    }

    func monitor(_ ids: [Book.ID], _ monitored: Bool) async -> Bool {
        error = nil
        isMonitoring = ids[0]

        defer { isMonitoring = 0 }

        do {
            _ = try await dependencies.api.chaptarr.monitor(ids, monitored, instance)

            for id in ids {
                if let index = items.firstIndex(where: { $0.id == id }) {
                    items[index].monitored = monitored
                }

                if let index = cachedItems.firstIndex(where: { $0.id == id }) {
                    cachedItems[index].monitored = monitored
                }
            }
        } catch is CancellationError {
            // do nothing
        } catch let apiError as API.Error {
            error = apiError

            leaveBreadcrumb(.error, category: "books", message: "Book monitor failed", data: ["error": apiError])
        } catch {
            self.error = API.Error(from: error)
        }

        return error == nil
    }

    func request(_ operation: Operation) async -> Bool {
        error = nil
        isWorking = true

        do {
            try await performOperation(operation)
        } catch is CancellationError {
            // do nothing
        } catch let apiError as API.Error {
            error = apiError

            leaveBreadcrumb(.error, category: "books", message: "Request failed", data: ["operation": operation, "error": apiError])
        } catch {
            self.error = API.Error(from: error)
        }

        isWorking = false

        return error == nil
    }

    static let pageSize: Int = 200

    var hasMoreItems: Bool {
        items.count < itemsCount
    }

    func loadMore(_ sort: BookSort) async {
        guard !isLoadingMore, hasMoreItems, error == nil else { return }

        isLoadingMore = true
        defer { isLoadingMore = false }

        do {
            let page = try await dependencies.api.chaptarr.page(instance, sort.query, items.count, Self.pageSize)

            items += page.records
            itemsCount = page.totalCount
            cachedItems = items
        } catch is CancellationError {
            // do nothing
        } catch {
            leaveBreadcrumb(.error, category: "books", message: "Failed to load more", data: ["error": error])
        }
    }

    private func loadAuthorLibrary(_ mediaType: BookSort.BookMediaType) async throws {
        var sort = BookSort()
        sort.mediaType = mediaType

        var books: [Book] = []

        while true {
            let page = try await dependencies.api.chaptarr.page(instance, sort.query, books.count, Self.pageSize)
            books += page.records

            if page.records.isEmpty || books.count >= page.totalCount { break }
        }

        authorLibrary = Dictionary(grouping: books.groupingEditionCopies(), by: \.authorId)
        authorLibraryType = mediaType
    }

    // swiftlint:disable:next cyclomatic_complexity
    private func performOperation(_ operation: Operation) async throws {
        switch operation {
        case .fetch(let sort):
            let page = try await dependencies.api.chaptarr.page(instance, sort.query, 0, Self.pageSize)

            items = page.records
            itemsCount = page.totalCount
            cachedItems = items
            cachedSeries = [:]

            leaveBreadcrumb(.info, category: "books", message: "Fetched books", data: ["count": items.count])

        case .fetchAuthors(let mediaType, let refresh):
            authors = try await dependencies.api.chaptarr.authors(instance)
                .sorted { ($0.sortName ?? $0.authorName).localizedStandardCompare($1.sortName ?? $1.authorName) == .orderedAscending }

            // The library is only for the book counts, so it's loaded once per format or on refresh
            if refresh || authorLibraryType != mediaType {
                try await loadAuthorLibrary(mediaType)
            }

        case .fetchAuthorBooks(let authorId):
            // `/book?authorId=` is the author's whole bibliography, keep only the library
            authorItems = try await dependencies.api.chaptarr.authorBooks(authorId, instance)
                .filter { $0.monitored || $0.hasFiles }
                .sorted { ($0.releaseDate ?? .distantFuture) < ($1.releaseDate ?? .distantFuture) }

        case .updateAuthor(let author, let settings, let mediaType, let moveFiles):
            let body = AuthorEditorResource(authorIds: [author.id], mediaType: mediaType, settings: settings, moveFiles: moveFiles)
            _ = try await dependencies.api.chaptarr.updateAuthor(body, instance)
            try await performOperation(.fetchAuthors(mediaType, refresh: false))

        case .deleteAuthor(let author, let addExclusion, let deleteFiles):
            let body = AuthorDeleteResource(authorIds: [author.id], deleteFiles: deleteFiles, addImportListExclusion: addExclusion)
            _ = try await dependencies.api.chaptarr.deleteAuthor(body, instance)

            let count = items.count
            authors.removeAll { $0.id == author.id }
            items.removeAll { $0.authorId == author.id }
            cachedItems.removeAll { $0.authorId == author.id }
            itemsCount -= count - items.count
            cachedSeries[author.id] = nil

        case .get(let book):
            let item = try await dependencies.api.chaptarr.book(book.id, instance)

            if let index = items.firstIndex(where: { $0.id == book.id }) {
                items[index] = item
            }

            if let index = cachedItems.firstIndex(where: { $0.id == book.id }) {
                cachedItems[index] = item
            }

        case .add(let book):
            var added = try await dependencies.api.chaptarr.add(book, instance)
            added.stamp(instance.id)

            items.append(added)
            itemsCount = items.count
            cachedSeries[added.authorId] = nil

        case .selectEdition(let book, let edition):
            _ = try await dependencies.api.chaptarr.selectEdition(book, edition, instance)
            try await performOperation(.get(book))

        case .delete(let book, let addExclusion, let deleteFiles):
            _ = try await dependencies.api.chaptarr.delete(book, addExclusion, deleteFiles, instance)

            items.removeAll { $0.id == book.id }
            cachedItems.removeAll { $0.id == book.id }
            itemsCount -= 1
            cachedSeries[book.authorId] = nil

        case .download(let guid, let indexerId, let bookId):
            let payload = DownloadReleaseCommand(guid: guid, indexerId: indexerId, bookId: bookId)
            _ = try await dependencies.api.instance.downloadRelease(payload, instance)

        case .command(let command):
            _ = try await dependencies.api.instance.command(command, instance)
        }
    }

}
