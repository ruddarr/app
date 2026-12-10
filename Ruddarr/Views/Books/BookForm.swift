import SwiftUI

struct BookForm: View {
    @Binding var book: Book

    @Environment(AppSettings.self) private var settings
    @Environment(ChaptarrInstance.self) private var instance

    @State private var defaultsSet = false
    @State private var format: BookFormat = .audiobook

    let mediaType: BookSort.BookMediaType = .audiobook

    enum BookFormat: CaseIterable, Identifiable {
        case audiobook
        case both
        case ebook

        var id: Self { self }

        var label: some View {
            switch self {
            case .audiobook: Label(String(localized: "Audiobooks", comment: "Media grid format"), systemImage: "headphones")
            case .both: Label(String(localized: "Both", comment: "Audiobooks and eBooks"), systemImage: "square.stack")
            case .ebook: Label(String(localized: "eBooks", comment: "Media grid format"), systemImage: "book")
            }
        }
    }

    @AppStorage("bookDefaults", store: dependencies.store) var bookDefaults: BookDefaults = .init()

    var body: some View {
        Form {
            Section {
                mediaTypeField
            }

            Section {
                BookProfileFields(
                    mediaType: mediaType,
                    qualityProfileId: $book.audiobookQualityProfileId,
                    metadataProfileId: $book.audiobookMetadataProfileId,
                    tags: $book.authorTags
                )

                Toggle("Monitor New Books", isOn: $book.audiobookMonitorFuture)
                    .tint(settings.theme.safeTint)
            } header: {
                Text("Audiobooks", comment: "Media grid format")
            }

            if instance.rootFolders.count > 1 {
                BookRootFolderPicker(path: $book.audiobookRootFolderPath)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            selectDefaultValues()
        }
    }

    var qualityProfiles: [InstanceQualityProfile] {
        instance.qualityProfiles.filter(mediaType.matches)
    }

    var metadataProfiles: [InstanceMetadataProfile] {
        instance.metadataProfiles.filter(mediaType.matches)
    }

    var mediaTypeField: some View {
        Picker(selection: $format) {
            ForEach(BookFormat.allCases) { format in
                format.label.tag(format)
            }
        } label: {
            Text("Format", comment: "Audiobook or eBook")
        }
        .tint(.secondary)
        .disabled(true)
    }

    func selectDefaultValues() {
        guard !defaultsSet else { return }
        defaultsSet = true

        book.audiobookRootFolderPath = bookDefaults.rootFolder
        book.audiobookQualityProfileId = bookDefaults.qualityProfile
        book.audiobookMetadataProfileId = bookDefaults.metadataProfile
        book.audiobookMonitorFuture = bookDefaults.monitorNewBooks

        if !qualityProfiles.contains(where: { $0.id == book.audiobookQualityProfileId }) {
            book.audiobookQualityProfileId = qualityProfiles.first?.id ?? 0
        }

        if !metadataProfiles.contains(where: { $0.id == book.audiobookMetadataProfileId }) {
            book.audiobookMetadataProfileId = metadataProfiles.first?.id ?? 0
        }

        book.audiobookRootFolderPath = book.audiobookRootFolderPath.untrailingSlashIt ?? ""

        if let fallback = instance.rootFolders.first?.path,
           !instance.rootFolders.contains(where: {
               $0.path?.untrailingSlashIt == book.audiobookRootFolderPath
           }) {
            book.audiobookRootFolderPath = fallback.untrailingSlashIt ?? fallback
        }
    }
}

#Preview {
    let books: [Book] = PreviewData.load(name: "book-lookup")
    let book = books[0]

    NavigationStack {
        BookForm(book: Binding(get: { book }, set: { _ in }))
    }
    .withChaptarrInstance(books: books)
    .withAppState()
}
