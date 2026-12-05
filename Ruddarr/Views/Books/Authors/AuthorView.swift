import SwiftUI

struct AuthorView: View {
    var author: Author

    @AppStorage("bookSort", store: dependencies.store) private var sort: BookSort = .init()

    @State private var overview: String = ""
    @State private var fetched: Bool = false
    @State private var togglingMonitor: Bool = false
    @State private var showEditForm: Bool = false
    @State private var showDeleteConfirmation: Bool = false

    @Environment(AppSettings.self) private var settings
    @Environment(ChaptarrInstance.self) private var instance
    @Environment(\.deviceType) private var deviceType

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

                if books.isEmpty {
                    if fetched {
                        ContentUnavailableView("No Books Match", systemImage: "books.vertical")
                    } else {
                        Loading()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 48)
                    }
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
        .toolbar {
            toolbarMonitorButton
            toolbarMenu
        }
        .sensoryAlert(
            isPresented: instance.books.errorBinding,
            error: instance.books.error
        ) { _ in
            Button("OK") { instance.books.error = nil }
        } message: { error in
            Text(error.recoverySuggestionFallback)
        }.tint(nil)
        .sheet(isPresented: $showDeleteConfirmation) {
            MediaDeleteSheet(label: "Delete Author") { exclude, delete in
                Task {
                    await deleteAuthor(exclude: exclude, delete: delete)
                    showDeleteConfirmation = false
                }
            }
            .environment(settings)
            .presentationDetents(dynamic: [deviceType == .phone ? .fraction(0.33) : .medium])
            .presentationBackground(.sheetBackground)
        }
        .task(id: author.overview) {
            // HTML decoding spins a run loop, so it must not happen while rendering
            overview = author.overview?.htmlDecoded ?? ""
        }
        .task(id: author.id) {
            // The task reruns when returning from a book, so only clear another author's books
            if instance.books.authorItems.first?.authorId != author.id {
                instance.books.authorItems = []
            }

            _ = await instance.books.fetchAuthorBooks(author.id)
            fetched = true
        }
        .refreshable {
            await Task { _ = await instance.books.fetchAuthorBooks(author.id) }.value
        }
    }

    @ToolbarContentBuilder
    var toolbarMonitorButton: some ToolbarContent {
        ToolbarItem(placement: .automatic) {
            Button {
                Task { await toggleMonitor() }
            } label: {
                ToolbarMonitorButton(monitored: author.settings(sort.mediaType).monitored, loading: togglingMonitor)
            }
            .allowsHitTesting(!togglingMonitor)
            #if os(iOS)
                .buttonStyle(.plain)
            #endif
        }
    }

    @ToolbarContentBuilder
    var toolbarMenu: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Section {
                    Button("Refresh", systemImage: "arrow.triangle.2.circlepath") {
                        Task { await command(.refreshAuthor(author.id), toast: .refreshQueued) }
                    }

                    Button("Search Monitored", systemImage: "magnifyingglass") {
                        Task { await command(.authorSearch(author.id), toast: .monitoredSearchQueued) }
                    }
                }

                Section {
                    editAction

                    Button("Delete", systemImage: "trash", role: .destructive) {
                        showDeleteConfirmation = true
                    }.tint(.red)
                }
            } label: {
                ToolbarActionButton()
            }
            .tint(.primary)
            .menuIndicator(.hidden)
            #if os(macOS)
                .sheet(isPresented: $showEditForm) {
                    NavigationStack {
                        AuthorEditView(author: author, mediaType: sort.mediaType)
                            .environment(instance)
                            .environment(settings)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Close") { showEditForm = false }
                                        .tint(.primary)
                                }
                            }
                    }
                }
            #endif
        }
    }

    var editAction: some View {
        #if os(macOS)
            Button("Edit", systemImage: "pencil") {
                showEditForm = true
            }
        #else
            NavigationLink(value: BooksPath.editAuthor(author.id)) {
                Label("Edit", systemImage: "pencil")
            }
        #endif
    }

    func toggleMonitor() async {
        togglingMonitor = true
        defer { togglingMonitor = false }

        var changes = author.settings(sort.mediaType)
        changes.monitored.toggle()

        guard await instance.books.updateAuthor(author, changes, sort.mediaType) else { return }

        dependencies.toast.show(changes.monitored ? .monitored : .unmonitored)
    }

    func command(_ command: InstanceCommand, toast: Toast.PresetMessage) async {
        guard await instance.books.command(command) else { return }

        dependencies.toast.show(toast)
    }

    func deleteAuthor(exclude: Bool, delete: Bool) async {
        guard await instance.books.deleteAuthor(author, addExclusion: exclude, deleteFiles: delete) else { return }

        if !dependencies.router.booksPath.isEmpty {
            dependencies.router.booksPath.removeLast()
        }

        dependencies.toast.show(.authorDeleted)
    }

    var books: [Book] {
        instance.books.authorItems.filter(sort.mediaType.matches).groupingEditionCopies()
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

                Text(author.booksLabel(fetched ? books : instance.books.authorLibrary[author.id] ?? [], sort.mediaType))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    let authors: [Author] = PreviewData.load(name: "authors")

    NavigationStack {
        AuthorView(author: authors.first { $0.id == 100 } ?? authors[0])
    }
    .withChaptarrInstance()
    .withAppState()
}
