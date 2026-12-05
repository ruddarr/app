import SwiftUI

struct AuthorView: View {
    var author: Author

    @AppStorage("bookSort", store: dependencies.store) private var sort: BookSort = .init()

    @State private var overview: String = ""
    @State private var fetched: Bool = false

    @Environment(AppSettings.self) private var settings
    @Environment(ChaptarrInstance.self) private var instance

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                if !overview.isEmpty {
                    Text(overview)
                        .font(.callout)
                        .lineLimit(6)
                        .textSelection(.enabled)
                }

                MediaGrid(items: books, style: settings.grid) { book in
                    NavigationLink(value: BooksPath.book(book.id)) {
                        switch settings.grid {
                        case .posters: BookGridPoster(book: book)
                        case .cards: BookGridCard(book: book)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top)
            .viewBottomPadding()
            .scenePadding(.horizontal)
        }
        .safeNavigationBarTitleDisplayMode(.inline)
        .task(id: author.overview) {
            // HTML decoding spins a run loop, so it must not happen while rendering
            overview = author.overview?.htmlDecoded ?? ""
        }
        .task(id: author.id) {
            instance.books.authorItems = []
            _ = await instance.books.fetchAuthorBooks(author.id)
            fetched = true
        }
        .refreshable {
            await Task { _ = await instance.books.fetchAuthorBooks(author.id) }.value
        }
        .overlay {
            if !fetched {
                Loading()
            } else if books.isEmpty {
                ContentUnavailableView("No Books Match", systemImage: "books.vertical")
            }
        }
    }

    var books: [Book] {
        instance.books.authorItems.filter(sort.mediaType.matches)
    }

    var header: some View {
        HStack(alignment: .top, spacing: 16) {
            AuthorPoster(author: author)
                .modifier(MediaDetailsPosterModifier())
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                Text(author.authorName)
                    .font(.title2.bold())
                    .kerning(-0.5)

                Text(author.booksLabel(sort.mediaType))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
