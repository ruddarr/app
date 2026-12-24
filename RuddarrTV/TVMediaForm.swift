import SwiftUI

/// Full screen form to add or edit a movie or series: the poster on the left and the options on the right, like tvOS settings.
struct TVMediaForm<Fields: View>: View {
    let title: String
    let subtitle: String
    let poster: String?
    let backdrop: String?
    let actionTitle: String
    let isWorking: Bool
    let disabled: Bool
    /// Error of the last attempt, shown under the button so the form and its changes stay open.
    var message: String?
    let action: () -> Void
    @ViewBuilder let fields: Fields

    var body: some View {
        HStack(alignment: .center, spacing: 120) {
            VStack(spacing: 32) {
                TVPoster(url: poster, title: title)
                    .frame(width: 460)
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 16)

                VStack(spacing: 6) {
                    Text(title)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 560)

            // a plain stack of buttons and menus, which unlike `Form` rows look alike on tvOS
            VStack(spacing: 24) {
                fields
                    .foregroundStyle(TVControlLabelStyle())
                    // the request is sent with the values of the press
                    .disabled(isWorking)

                // not disabled while working, the focus would leave the button
                Button {
                    if !isWorking { action() }
                } label: {
                    if isWorking {
                        ProgressView()
                            // the accent tint would vanish on the focused platter
                            .tint(TVControlLabelStyle())
                            .frame(maxWidth: .infinity)
                    } else {
                        Text(actionTitle)
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                }
                // the default style like the fields, the prominent tint would read as the focus
                .foregroundStyle(TVControlLabelStyle())
                .disabled(disabled)
                .padding(.top, 24)

                TVStatusMessage(message: message, isError: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: 1_000)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // opaque, the page underneath mustn't show through the blurred edges
            TVArtwork(url: backdrop ?? poster)
                .blur(radius: 60, opaque: true)
                .background(.black)
                .overlay(Color.black.opacity(0.6))
                .ignoresSafeArea()
        }
        // the form sits on darkened artwork, it must stay light in the light appearance too
        .environment(\.colorScheme, .dark)
    }
}

/// A form row showing its title and current value, with the choices in a menu over the form.
/// Plain pickers would push a list, and the menu picker style hides the title on tvOS.
struct TVFormPicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]

    @Environment(\.tvIsLoadingMetadata) private var isLoading

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options.indices, id: \.self) { index in
                    Text(options[index].label).tag(options[index].value)
                }
            }
            .pickerStyle(.inline)
        } label: {
            // like `MovieForm` on iOS, missing profiles explain why the form can't be saved
            LabeledContent(title, value: options.isEmpty ? emptyLabel : options.first { $0.value == selection }?.label ?? "")
        }
    }

    private var emptyLabel: String {
        isLoading ? String(localized: "Loading...") : String(localized: "Error")
    }
}

/// Hidden with a single root folder, like on iOS.
struct TVRootFolderPicker: View {
    @Binding var selection: String?
    let folders: [InstanceRootFolder]

    var body: some View {
        if folders.count != 1 {
            TVFormPicker(
                title: String(localized: "Root Folder"),
                selection: $selection,
                options: options
            )
        }
    }

    private var options: [(value: String?, label: String)] {
        let options = folders.map { (value: $0.path?.untrailingSlashIt, label: $0.label) }

        // the folder of an existing title may be gone from the instance, the row still tells which one it is
        guard !options.isEmpty, let selection, !selection.isEmpty, !options.contains(where: { $0.value == selection }) else {
            return options
        }

        return [(value: selection, label: selection)] + options
    }
}

extension EnvironmentValues {
    /// The profiles and folders of a form are still loading, empty pickers aren't an error yet.
    @Entry var tvIsLoadingMetadata = false
}

private struct TVMetadataLoader: ViewModifier {
    let fetch: @MainActor () async -> Instance?

    @Environment(AppSettings.self) private var settings
    @State private var isLoading = true

    func body(content: Content) -> some View {
        content
            .environment(\.tvIsLoadingMetadata, isLoading)
            .task {
                if let model = await fetch() {
                    settings.saveInstanceMetadata(model)
                }
                isLoading = false
            }
    }
}

extension View {
    /// Refreshes the profiles, folders and tags of an instance for the forms in or presented by this view.
    func tvLoadsMetadata(_ fetch: @escaping @MainActor () async -> Instance?) -> some View {
        modifier(TVMetadataLoader(fetch: fetch))
    }
}

/// Picks any number of tags from a menu, as tvOS has no multiple selection list.
struct TVTagsMenu: View {
    @Binding var selection: [Int]
    let tags: [Tag]

    var body: some View {
        Menu {
            ForEach(tags) { tag in
                Toggle(tag.label, isOn: Binding(
                    get: { selection.contains(tag.id) },
                    set: { isOn in
                        if isOn {
                            selection.append(tag.id)
                        } else {
                            selection.removeAll { $0 == tag.id }
                        }
                    }
                ))
            }
        } label: {
            LabeledContent("Tags", value: formatTags(selection, tags: tags))
        }
    }
}
