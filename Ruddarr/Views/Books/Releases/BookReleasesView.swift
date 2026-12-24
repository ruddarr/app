import SwiftUI
import Sentry

struct BookReleasesView: View {
    var book: Book

    @State private var releases: [BookRelease] = []
    @State private var isSearching: Bool = true
    @State private var error: API.Error?
    @State private var selectedRelease: BookRelease?

    @Environment(AppSettings.self) private var settings
    @Environment(ChaptarrInstance.self) private var instance
    @Environment(\.deviceType) private var deviceType
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Chaptarr ranks and filters releases server-side, so they're shown as returned
        List(releases) { release in
            Button {
                selectedRelease = release
            } label: {
                BookReleaseRow(release: release)
            }
            .buttonStyle(.plain)
            #if os(macOS)
                .padding(.vertical, 4)
            #endif
        }
        .listStyle(.inset)
        .task {
            await search()
        }
        .sensoryAlert(
            isPresented: .init(get: { error != nil }, set: { _ in }),
            error: error
        ) { _ in
            Button("OK") {
                error = nil
                dismiss()
            }
        } message: { error in
            Text(error.recoverySuggestionFallback)
        }.untintedAlerts()
        .overlay {
            if isSearching {
                SearchingIndicator()
            } else if releases.isEmpty && error == nil {
                ContentUnavailableView(
                    "No Releases Found",
                    systemImage: "slash.circle",
                    description: Text("No releases found for \"\(book.title)\".")
                )
            }
        }
        .sheet(item: $selectedRelease) { release in
            BookReleaseSheet(release: release, book: book)
                .presentationDetents(dynamic: [deviceType == .phone ? .medium : .large])
                .presentationBackground(.systemBackground)
                .environment(instance)
                .environment(settings)
        }
    }

    func search() async {
        isSearching = true
        defer { isSearching = false }

        do {
            releases = try await dependencies.api.chaptarr.releases(book.id, instance.books.instance)
        } catch is CancellationError {
            // do nothing
        } catch let apiError as API.Error {
            error = apiError

            leaveBreadcrumb(.error, category: "book.releases", message: "Book releases lookup failed", data: ["error": apiError])
        } catch {
            self.error = API.Error(from: error)
        }
    }
}

#Preview {
    let books: [Book] = PreviewData.load(name: "books")

    dependencies.router.selectedTab = .books
    dependencies.router.booksPath.append(BooksPath.book(books[0].id))
    dependencies.router.booksPath.append(BooksPath.releases(books[0].id))

    return ContentView()
        .withChaptarrInstance(books: books)
        .withAppState()
}
