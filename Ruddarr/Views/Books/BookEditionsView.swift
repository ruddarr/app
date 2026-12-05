import SwiftUI

struct BookEditionsView: View {
    var book: Book

    @State private var editions: [BookEditionDetails] = []
    @State private var selected: BookEditionDetails.ID = 0 // `0` is any edition
    @State private var saving: BookEditionDetails.ID?
    @State private var fetched: Bool = false

    @Environment(AppSettings.self) private var settings
    @Environment(ChaptarrInstance.self) private var instance

    var body: some View {
        List {
            Section {
                row(nil) {
                    Text("Any Edition")
                }
            } footer: {
                Text("Pick a specific edition to only download and import that edition.")
            }

            if !editions.isEmpty {
                Section("Editions") {
                    ForEach(editions) { edition in
                        row(edition) {
                            editionLabel(edition)
                        }
                    }
                }
            }
        }
        .navigationTitle("Edition")
        .safeNavigationBarTitleDisplayMode(.inline)
        .disabled(saving != nil)
        .task {
            await fetchEditions()
        }
        .overlay {
            if !fetched {
                ProgressView().tint(.secondary)
            }
        }
        .sensoryAlert(
            isPresented: instance.books.errorBinding,
            error: instance.books.error
        ) { _ in
            Button("OK") { instance.books.error = nil }
        } message: { error in
            Text(error.recoverySuggestionFallback)
        }.untintedAlerts()
    }

    func row(_ edition: BookEditionDetails?, @ViewBuilder label: () -> some View) -> some View {
        Button {
            Task { await select(edition) }
        } label: {
            HStack {
                label()
                Spacer()

                if saving == edition?.id ?? 0 {
                    ProgressView()
                } else if selected == edition?.id ?? 0 {
                    Image(systemName: "checkmark")
                        .foregroundStyle(settings.theme.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    func editionLabel(_ edition: BookEditionDetails) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: edition.format == "ebook" ? "book" : "headphones")
                    .foregroundStyle(.secondary)

                Text(edition.title ?? book.title)
                    .fontWeight(.medium)
            }

            Group {
                if let narrator = edition.narrator, !narrator.isEmpty {
                    Text(narrator)
                }

                Text(edition.detailsLabel)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }

    func fetchEditions() async {
        defer { fetched = true }

        guard let fetched = try? await dependencies.api.chaptarr.editions(book.id, instance.books.instance) else {
            return
        }

        editions = fetched
        selected = book.anyEditionOk ? 0 : fetched.first(where: \.monitored)?.id ?? 0
    }

    func select(_ edition: BookEditionDetails?) async {
        let id = edition?.id ?? 0
        guard selected != id else { return }

        saving = id
        defer { saving = nil }

        guard await instance.books.selectEdition(edition, of: book) else { return }

        selected = id
    }
}

#Preview {
    let books: [Book] = PreviewData.load(name: "books")

    NavigationStack {
        BookEditionsView(book: books[0])
    }
    .withChaptarrInstance(books: books)
    .withAppState()
}
