import SwiftUI

struct AuthorsView: View {
    var mediaType: BookSort.BookMediaType
    var searchQuery: String = ""

    @Environment(AppSettings.self) private var settings
    @Environment(ChaptarrInstance.self) private var instance

    var body: some View {
        ScrollView {
            MediaGrid(items: authors, style: settings.grid) { author in
                NavigationLink(value: BooksPath.author(author.id)) {
                    switch settings.grid {
                    case .posters: AuthorGridPoster(author: author, label: label(author, size: false))
                    case .cards: AuthorGridCard(author: author, label: label(author))
                    }
                }
                .buttonStyle(.plain)
            }
            .viewBottomPadding()
            .scenePadding(.horizontal)
            #if os(macOS)
                .padding(.vertical)
            #endif
        }
        .task(id: mediaType) {
            _ = await instance.books.fetchAuthors(mediaType)
        }
        .refreshable {
            await Task { _ = await instance.books.fetchAuthors(mediaType, refresh: true) }.value
        }
        .overlay {
            if authors.isEmpty {
                if instance.books.isWorking {
                    Loading()
                } else {
                    ContentUnavailableView("No Authors", systemImage: "person.2.slash")
                }
            }
        }
    }

    func label(_ author: Author, size: Bool = true) -> String {
        author.booksLabel(instance.books.authorLibrary[author.id] ?? [], mediaType, size: size)
    }

    var authors: [Author] {
        let query = searchQuery.trimmed()
        guard !query.isEmpty else { return instance.books.authors }

        return instance.books.authors.filter { $0.authorName.localizedCaseInsensitiveContains(query) }
    }
}

struct AuthorGridPoster: View {
    var author: Author
    var label: String

    var body: some View {
        AuthorPoster(author: author)
            .aspectRatio(CGSize(width: 150, height: 225), contentMode: .fit)
            .overlay(alignment: .bottom) {
                MediaGridPosterOverlay {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(author.authorName)
                            .font(.subheadline.weight(.semibold))
                        Text(label)
                            .font(.caption)
                    }
                    .lineLimit(1)
                    .foregroundStyle(.white)

                    Spacer(minLength: 0)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .tracksGridPosterWidth()
    }
}

struct AuthorGridCard: View {
    var author: Author
    var label: String

    @Environment(\.deviceType) private var deviceType

    var body: some View {
        HStack(alignment: .top, spacing: deviceType == .phone ? 10 : 14) {
            let width: CGFloat = deviceType == .phone ? 80 : 90

            AuthorPoster(author: author)
                .frame(width: width, height: width * 1.5)
                .clipped()

            VStack(alignment: .leading) {
                Text(author.authorName)
                    .font(.headline)

                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .padding(.vertical, deviceType == .phone ? 8 : 10)
            .padding(.trailing, deviceType == .phone ? 10 : 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct AuthorPoster: View {
    var author: Author

    var body: some View {
        Color.card.overlay {
            CachedAsyncImage(.poster, author.remotePoster, placeholder: author.authorName)
                .scaledToFill()
        }
    }
}

#Preview {
    NavigationStack {
        AuthorsView(mediaType: .audiobook)
    }
    .withChaptarrInstance()
    .withAppState()
}
