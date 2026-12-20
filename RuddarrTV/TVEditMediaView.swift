import SwiftUI

/// Full screen form to edit a movie of the library, with the same fields as `MovieForm` on iOS and macOS.
struct TVEditMovieForm: View {
    @Binding var movie: Movie
    @Binding var message: TVStatus?

    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var instance
    @Environment(\.dismiss) private var dismiss

    // changes stay local until saved, so cancelling leaves the movie untouched
    @State private var draft: Movie
    @State private var confirmingMove = false
    @State private var isSaving = false
    @State private var error: String?
    @State private var isLoadingMetadata = true

    init(movie: Binding<Movie>, message: Binding<TVStatus?>) {
        self._movie = movie
        self._message = message
        self._draft = State(initialValue: movie.wrappedValue)
    }

    var body: some View {
        TVAddForm(
            title: movie.title,
            subtitle: movie.yearLabel,
            poster: movie.remotePoster,
            backdrop: movie.remoteFanart,
            actionTitle: String(localized: "Save"),
            isWorking: isSaving,
            disabled: false,
            message: error
        ) {
            if hasRootFolderChanged {
                confirmingMove = true
            } else {
                Task { await save() }
            }
        } fields: {
            Toggle("Monitored", isOn: $draft.monitored)

            TVFormPicker(
                title: String(localized: "Minimum Availability"),
                selection: $draft.minimumAvailability,
                options: [MovieStatus.announced, .inCinemas, .released].map { ($0, $0.label) }
            )

            TVFormPicker(
                title: String(localized: "Quality Profile"),
                selection: $draft.qualityProfileId,
                options: instance.qualityProfiles.map { ($0.id, $0.name) }
            )

            if instance.rootFolders.count != 1 {
                TVFormPicker(
                    title: String(localized: "Root Folder"),
                    selection: $draft.rootFolderPath,
                    options: instance.rootFolders.map { ($0.path?.untrailingSlashIt, $0.label) }
                )
            }

            if !instance.tags.isEmpty {
                TVTagsMenu(selection: $draft.tags, tags: instance.tags)
            }
        }
        .environment(\.tvIsLoadingMetadata, isLoadingMetadata)
        .alert("Move the movie files to \"\(draft.rootFolderPath ?? "")\"?", isPresented: $confirmingMove) {
            Button("Move Files", role: .destructive) { Task { await save(moveFiles: true) } }
            Button("No") { Task { await save() } }
            Button("Cancel", role: .cancel) {}
        }
        .onAppear {
            // the root folder list holds paths without trailing slashes
            draft.rootFolderPath = draft.rootFolderPath?.untrailingSlashIt
        }
        .task {
            if let model = await instance.fetchMetadata() {
                settings.saveInstanceMetadata(model)
            }
            isLoadingMetadata = false
        }
    }

    private var hasRootFolderChanged: Bool {
        draft.rootFolderPath?.untrailingSlashIt != movie.rootFolderPath?.untrailingSlashIt
    }

    // waits for the background refreshes of the page, which would otherwise make the button flicker
    private func save(moveFiles: Bool = false) async {
        error = nil

        await tvPerform($isSaving, after: instance.movies.isWorking) {
            // the form stays open on failure, the changes made with the remote aren't lost
            guard await instance.movies.update(draft, moveFiles: moveFiles) else {
                error = instance.movies.error?.errorDescription
                instance.movies.error = nil
                return
            }

            movie = draft
            message = TVStatus(String(localized: "Saved"))
            dismiss()
        }
    }
}

/// Full screen form to edit a series of the library, with the same fields as `SeriesForm` on iOS and macOS.
struct TVEditSeriesForm: View {
    @Binding var series: Series
    @Binding var message: TVStatus?

    @Environment(AppSettings.self) private var settings
    @Environment(SonarrInstance.self) private var instance
    @Environment(\.dismiss) private var dismiss

    // changes stay local until saved, so cancelling leaves the series untouched
    @State private var draft: Series
    @State private var confirmingMove = false
    @State private var isSaving = false
    @State private var error: String?
    @State private var isLoadingMetadata = true

    init(series: Binding<Series>, message: Binding<TVStatus?>) {
        self._series = series
        self._message = message
        self._draft = State(initialValue: series.wrappedValue)
    }

    var body: some View {
        TVAddForm(
            title: series.title,
            subtitle: series.yearLabel,
            poster: series.remotePoster,
            backdrop: series.remoteFanart,
            actionTitle: String(localized: "Save"),
            isWorking: isSaving,
            disabled: false,
            message: error
        ) {
            if hasRootFolderChanged {
                confirmingMove = true
            } else {
                Task { await save() }
            }
        } fields: {
            fields
        }
        .environment(\.tvIsLoadingMetadata, isLoadingMetadata)
        .alert("Move the series files to \"\(draft.rootFolderPath ?? "")\"?", isPresented: $confirmingMove) {
            Button("Move Files", role: .destructive) { Task { await save(moveFiles: true) } }
            Button("No") { Task { await save() } }
            Button("Cancel", role: .cancel) {}
        }
        .onAppear {
            // the root folder list holds paths without trailing slashes
            draft.rootFolderPath = draft.rootFolderPath?.untrailingSlashIt
        }
        .task {
            if let model = await instance.fetchMetadata() {
                settings.saveInstanceMetadata(model)
            }
            isLoadingMetadata = false
        }
    }

    @ViewBuilder
    private var fields: some View {
        Toggle("Monitored", isOn: $draft.monitored)

        Toggle("Monitor New Seasons", isOn: Binding(
            get: { draft.monitorNewItems == .all },
            set: { draft.monitorNewItems = $0 ? .all : SeriesMonitorNewItems.none }
        ))

        TVFormPicker(
            title: String(localized: "Quality Profile"),
            selection: $draft.qualityProfileId,
            options: instance.qualityProfiles.map { (Optional($0.id), $0.name) }
        )

        TVFormPicker(
            title: String(localized: "Series Type"),
            selection: $draft.seriesType,
            options: SeriesType.allCases.map { ($0, $0.label) }
        )

        Toggle("Season Folders", isOn: $draft.seasonFolder)

        if !instance.tags.isEmpty {
            TVTagsMenu(selection: $draft.tags, tags: instance.tags)
        }

        if instance.rootFolders.count != 1 {
            TVFormPicker(
                title: String(localized: "Root Folder"),
                selection: $draft.rootFolderPath,
                options: instance.rootFolders.map { ($0.path?.untrailingSlashIt, $0.label) }
            )
        }
    }

    private var hasRootFolderChanged: Bool {
        draft.rootFolderPath?.untrailingSlashIt != series.rootFolderPath?.untrailingSlashIt
    }

    // waits for the background refreshes of the page, which would otherwise make the button flicker
    private func save(moveFiles: Bool = false) async {
        error = nil

        await tvPerform($isSaving, after: instance.series.isWorking) {
            // the form stays open on failure, the changes made with the remote aren't lost
            guard await instance.series.update(draft, moveFiles: moveFiles) else {
                error = instance.series.error?.errorDescription
                instance.series.error = nil
                return
            }

            series = draft
            message = TVStatus(String(localized: "Saved"))
            dismiss()
        }
    }
}

/// Confirms the removal of a movie or series, with the options of `MediaDeleteSheet` on iOS and macOS.
struct TVDeleteMediaSheet: View {
    let title: String
    let isWorking: Bool
    let confirm: (_ addExclusion: Bool, _ deleteFiles: Bool) -> Void

    @State private var exclude = false
    @State private var deleteFiles = false

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            Text(title)
                .font(.title2.bold())
                .lineLimit(2)

            // the deletion is sent with the options of the press
            option("Add Exclusion", "Prevent from being readded to library by lists.", isOn: $exclude)
                .disabled(isWorking)
            option("Delete Files", "Permanently erase the folder and its contents.", isOn: $deleteFiles)
                .disabled(isWorking)

            Button(role: .destructive) {
                if !isWorking { confirm(exclude, deleteFiles) }
            } label: {
                if isWorking {
                    ProgressView()
                        // the accent tint would vanish on the focused platter
                        .tint(TVControlLabelStyle())
                        .frame(maxWidth: .infinity)
                } else {
                    Label("Delete", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
            }
            // the red label of the destructive role is hard to read on its red platter
            .foregroundStyle(TVControlLabelStyle())
            .padding(.top, 16)
        }
        .frame(width: 900)
        .padding(60)
    }

    private func option(_ label: LocalizedStringKey, _ caption: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(label, isOn: isOn)
                .foregroundStyle(TVControlLabelStyle())

            Text(caption)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.leading, 24)
        }
    }
}

/// The less frequent actions of a detail page, behind an ellipsis button.
struct TVMediaMenu: View {
    let edit: () -> Void
    let delete: () -> Void

    var body: some View {
        Menu {
            Button(action: edit) {
                Label("Edit", systemImage: "pencil")
            }

            Button(role: .destructive, action: delete) {
                Label("Delete", systemImage: "trash")
            }
        } label: {
            Label("More", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
        }
    }
}
