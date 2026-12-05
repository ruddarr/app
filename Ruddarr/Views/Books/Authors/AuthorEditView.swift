import SwiftUI

struct AuthorEditView: View {
    var author: Author
    var mediaType: BookSort.BookMediaType

    init(author: Author, mediaType: BookSort.BookMediaType) {
        self.author = author
        self.mediaType = mediaType
        self._authorSettings = State(initialValue: author.settings(mediaType))
    }

    @Environment(AppSettings.self) private var settings
    @Environment(ChaptarrInstance.self) private var instance

    @Environment(\.dismiss) private var dismiss

    @State private var authorSettings: AuthorSettings
    @State private var showConfirmation: Bool = false

    var body: some View {
        Form {
            Section {
                Toggle("Monitored", isOn: $authorSettings.monitored)
                    .tint(settings.theme.safeTint)

                Picker("Monitor New Books", selection: $authorSettings.monitorNewItems) {
                    Text("All Books").tag("all")
                    Text("New Books").tag("new")
                    Text("None").tag("none")
                }
                .tint(.secondary)

                Picker("Quality Profile", selection: $authorSettings.qualityProfileId) {
                    ForEach(instance.qualityProfiles.filter(mediaType.matches)) { profile in
                        Text(profile.name).tag(profile.id)
                    }
                }
                .tint(.secondary)

                Picker("Metadata Profile", selection: $authorSettings.metadataProfileId) {
                    ForEach(instance.metadataProfiles.filter(mediaType.matches)) { profile in
                        Text(profile.name).tag(profile.id)
                    }
                }
                .tint(.secondary)

                if !instance.tags.isEmpty {
                    tagsField
                }
            } header: {
                mediaType.label
            }

            if instance.rootFolders.count > 1 {
                Picker("Root Folder", selection: $authorSettings.rootFolderPath) {
                    ForEach(instance.rootFolders) { folder in
                        folder.labelWithSpace
                            .tag(folder.path?.untrailingSlashIt ?? "")
                    }
                }
                .pickerStyle(.inline)
                .tint(settings.theme.tint)
                .accentColor(settings.theme.tint) // `.tint()` is broken on inline pickers
            }
        }
        .formStyle(.grouped)
        .navigationTitle(author.authorName)
        .safeNavigationBarTitleDisplayMode(.inline)
        .onAppear {
            authorSettings.rootFolderPath = authorSettings.rootFolderPath.untrailingSlashIt ?? ""
        }
        .toolbar {
            toolbarSaveButton
        }
        .sensoryAlert(
            isPresented: instance.books.errorBinding,
            error: instance.books.error
        ) { _ in
            Button("OK") { instance.books.error = nil }
        } message: { error in
            Text(error.recoverySuggestionFallback)
        }
        .alert(
            "Move the author files to \"\(authorSettings.rootFolderPath)\"?",
            isPresented: $showConfirmation
        ) {
            Button("Move Files", role: .destructive) {
                Task { await save(moveFiles: true) }
            }
            Button("No") {
                Task { await save() }
            }
            Button("Cancel", role: .cancel) {}
        }.untintedAlerts()
    }

    @ToolbarContentBuilder
    var toolbarSaveButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                if authorSettings.rootFolderPath != author.settings(mediaType).rootFolderPath.untrailingSlashIt {
                    showConfirmation = true
                } else {
                    Task { await save() }
                }
            } label: {
                if instance.books.isWorking {
                    ButtonProgressView()
                } else {
                    Label("Save", systemImage: "checkmark")
                        .hideIconOnMac()
                }
            }
            .prominentGlassButtonStyle(!instance.books.isWorking)
        }
    }

#if os(macOS)
    var tagsField: some View {
        LabeledContent("Tags") {
            TagMenu(selected: tags(), tags: instance.tags)
        }
    }
#else
    var tagsField: some View {
        NavigationLink {
            TagList(selected: tags(), tags: instance.tags)
        } label: {
            LabeledContent("Tags") {
                Text(authorSettings.tags.isEmpty ? "None" : "\(authorSettings.tags.count) Tag")
            }
        }
    }
#endif

    func tags() -> Binding<Set<Tag.ID>> {
        Binding(
            get: { Set(authorSettings.tags) },
            set: { authorSettings.tags = Array($0) }
        )
    }

    func save(moveFiles: Bool = false) async {
        guard await instance.books.updateAuthor(author, authorSettings, mediaType, moveFiles: moveFiles) else { return }

        #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif

        dismiss()
    }
}

#Preview {
    let authors: [Author] = PreviewData.load(name: "authors")

    NavigationStack {
        AuthorEditView(author: authors[0], mediaType: .audiobook)
    }
    .withChaptarrInstance()
    .withAppState()
}
