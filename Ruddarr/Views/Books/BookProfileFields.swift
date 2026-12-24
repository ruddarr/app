import SwiftUI

// The profile and tag fields shared by the add book and edit author forms
struct BookProfileFields: View {
    var mediaType: BookSort.BookMediaType
    @Binding var qualityProfileId: Int
    @Binding var metadataProfileId: Int
    @Binding var tags: [Int]

    @Environment(ChaptarrInstance.self) private var instance

    var body: some View {
        profilePicker(
            "Quality Profile", short: "Quality", selection: $qualityProfileId,
            profiles: instance.qualityProfiles.filter(mediaType.matches).map { ($0.id, $0.name) }
        )

        profilePicker(
            "Metadata Profile", short: "Metadata", selection: $metadataProfileId,
            profiles: instance.metadataProfiles.filter(mediaType.matches).map { ($0.id, $0.name) }
        )

        if !instance.tags.isEmpty {
            tagsField
        }
    }

    @ViewBuilder
    func profilePicker(
        _ label: LocalizedStringKey, short: LocalizedStringKey, selection: Binding<Int>, profiles: [(id: Int, name: String)]
    ) -> some View {
        if profiles.isEmpty {
            LabeledContent(label) {
                Text("Error")
            }
        } else {
            Picker(selection: selection) {
                ForEach(profiles, id: \.id) { profile in
                    Text(profile.name).tag(profile.id)
                }
            } label: {
                ViewThatFits(in: .horizontal) {
                    Text(label)
                    Text(short)
                }
            }
            .tint(.secondary)
        }
    }

#if os(macOS)
    var tagsField: some View {
        LabeledContent("Tags") {
            TagMenu(selected: selectedTags, tags: instance.tags)
        }
    }
#else
    var tagsField: some View {
        NavigationLink {
            TagList(selected: selectedTags, tags: instance.tags)
        } label: {
            LabeledContent("Tags") {
                Text(tags.isEmpty ? "None" : "\(tags.count) Tag")
            }
        }
    }
#endif

    var selectedTags: Binding<Set<Tag.ID>> {
        Binding(
            get: { Set(tags) },
            set: { tags = Array($0) }
        )
    }
}

struct BookRootFolderPicker: View {
    @Binding var path: String

    @Environment(AppSettings.self) private var settings
    @Environment(ChaptarrInstance.self) private var instance

    var body: some View {
        Picker("Root Folder", selection: $path) {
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
