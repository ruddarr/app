import SwiftUI

struct TVMovieView: View {
    @Binding var movie: Movie
    /// Set when the movie was just added with "Start Search", to follow that search too.
    var searchStarted: Bool = false

    @Environment(RadarrInstance.self) private var instance
    @Environment(\.dismiss) private var dismiss
    @Environment(\.tvIsClosingPage) private var isClosing

    @State private var message: TVStatus?
    @State private var search = TVSearchTracker()
    @State private var presentingEdit = false
    @State private var presentingDelete = false
    @State private var isActing = false
    @State private var isDeleting = false
    @State private var hasFocusedAction = false
    @State private var lastAction: TVDetailAction = .search
    @FocusState private var focusedAction: TVDetailAction?

    var body: some View {
        TVDetailPage(backdrop: movie.remoteFanart ?? movie.remotePoster) {
            TVDetailHeader(
                title: movie.title,
                metadata: [movie.yearLabel, movie.runtimeLabel ?? "", movie.genreLabel],
                certification: movie.certification.flatMap { $0.isEmpty || $0 == "0" ? nil : $0 },
                overview: movie.overview,
                information: information,
                message: message,
                isWorking: isActing
            ) {
                if let download {
                    TVDownloadTag(item: download)
                } else if let state = search.state {
                    TVTag(label: state.label, systemImage: state.systemImage, tint: state.tint)
                } else {
                    TVTag(label: movie.stateLabel, systemImage: stateIcon, tint: stateTint)
                }

                TVTag(
                    label: movie.monitored ? String(localized: "Monitored") : String(localized: "Unmonitored"),
                    systemImage: movie.monitored ? "bookmark.fill" : "bookmark.slash"
                )

                TVMovieRatings(movie: movie)
                    .padding(.leading, 12)
            } actions: {
                actions
            }
        }
        .defaultFocus($focusedAction, lastAction)
        .onChange(of: focusedAction) {
            if let focusedAction { lastAction = focusedAction }
        }
        .task {
            // pages pushed from the Top Shelf leave the focus on the hidden tab bar
            if !hasFocusedAction {
                hasFocusedAction = true
                focusedAction = .search
            }

            _ = await instance.movies.get(movie)
        }
        .task(id: search.startedAt) {
            await search.follow(
                // a new file, as searching a downloaded movie looks for an upgrade
                isDone: { download != nil || movie.movieFile?.id != search.fileId },
                refresh: { _ = await instance.movies.get(movie) }
            )
        }
        .onAppear {
            if searchStarted, search.startedAt == nil { search.start(fileId: movie.movieFile?.id) }
        }
        .fullScreenCover(isPresented: $presentingEdit) {
            TVEditMovieForm(movie: $movie, message: $message)
        }
        .sheet(isPresented: $presentingDelete) {
            TVDeleteMediaSheet(title: movie.title, isWorking: isDeleting) { exclude, deleteFiles in
                Task {
                    await tvPerform($isDeleting, after: instance.movies.isWorking) {
                        await deleteMovie(exclude: exclude, deleteFiles: deleteFiles)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 32) {
            Group {
                Button {
                    Task { await perform(dispatchSearch) }
                } label: {
                    Label("Automatic Search", systemImage: "magnifyingglass")
                }
                .focused($focusedAction, equals: .search)

                NavigationLink(value: TVRoute.movieReleases(movie.id, instance: instance.id)) {
                    Label("Interactive Search", systemImage: "list.bullet")
                }
                .focused($focusedAction, equals: .interactiveSearch)

                Button {
                    Task { await perform(toggleMonitor) }
                } label: {
                    Label(
                        movie.monitored ? "Unmonitor" : "Monitor",
                        systemImage: movie.monitored ? "bookmark.fill" : "bookmark"
                    )
                    .labelStyle(.iconOnly)
                }
                .focused($focusedAction, equals: .monitor)

                TVMediaMenu(edit: { presentingEdit = true }, delete: { presentingDelete = true })
                    .focused($focusedAction, equals: .more)
            }
            // not disabled while a request runs, the focus would leave the pressed button
            .fixedSize()
        }
        .tvDetailActions($focusedAction, last: lastAction)
    }

    // the most advanced download of this movie in the queue, if any
    private var download: QueueItem? {
        Queue.shared.active
            .filter { $0.movieId == movie.id && $0.instanceId == instance.id }
            .max { $0.queueStatus < $1.queueStatus }
    }

    private var information: [TVInformationItem] {
        [
            TVInformationItem(String(localized: "Studio"), movie.studio),
            TVInformationItem(String(localized: "In Cinemas"), movie.inCinemas?.formatted(date: .abbreviated, time: .omitted)),
            TVInformationItem(String(localized: "Digital Release"), movie.digitalRelease?.formatted(date: .abbreviated, time: .omitted)),
            TVInformationItem(String(localized: "Physical Release"), movie.physicalRelease?.formatted(date: .abbreviated, time: .omitted)),
            TVInformationItem(String(localized: "Quality"), movie.movieFile?.quality.quality.label),
            TVInformationItem(String(localized: "File Size"), movie.sizeLabel),
        ]
    }

    private var stateIcon: String {
        if movie.isDownloaded { return "checkmark.circle.fill" }
        if movie.isWaiting { return "clock.fill" }
        if movie.monitored && movie.isAvailable { return "exclamationmark.circle.fill" }
        return "minus.circle.fill"
    }

    private var stateTint: Color {
        if movie.isDownloaded { return .green }
        if movie.isWaiting { return .blue }
        if movie.monitored && movie.isAvailable { return .orange }
        return .secondary
    }

    // waits for the background refreshes of the page, a press is never dropped
    private func perform(_ action: () async -> Void) async {
        // cleared, so a repeated action shows and announces its result again
        message = nil
        await tvPerform($isActing, after: instance.movies.isWorking, action)
    }

    private func toggleMonitor() async {
        movie.monitored.toggle()

        guard await instance.movies.update(movie) else {
            movie.monitored.toggle()
            message = .error(instance.movies.error?.errorDescription)
            instance.movies.error = nil
            return
        }

        message = TVStatus(movie.monitored ? String(localized: "Monitored") : String(localized: "Unmonitored"))
    }

    private func deleteMovie(exclude: Bool, deleteFiles: Bool) async {
        let lookup = instance.lookup
        let tmdbId = movie.tmdbId

        isClosing.wrappedValue = true

        guard await instance.movies.delete(movie, addExclusion: exclude, deleteFiles: deleteFiles) else {
            isClosing.wrappedValue = false
            presentingDelete = false
            message = .error(instance.movies.error?.errorDescription)
            instance.movies.error = nil
            return
        }

        // leave the page once the sheet has closed, popping both at once may be ignored
        presentingDelete = false
        try? await Task.sleep(for: .milliseconds(400))
        dismiss()

        // search results still list the movie as added, refresh them once the page is gone
        if !lookup.isSearching, lookup.items?.contains(where: { $0.tmdbId == tmdbId }) == true {
            let query = lookup.searchedQuery
            lookup.searchedQuery = ""
            await lookup.search(query: query)
        }
    }

    private func dispatchSearch() async {
        guard await instance.movies.command(.search([movie.id])) else {
            message = .error(instance.movies.error?.errorDescription)
            instance.movies.error = nil
            return
        }

        message = nil
        search.start(fileId: movie.movieFile?.id)
    }
}

struct TVMovieRatings: View {
    let movie: Movie

    var body: some View {
        HStack(spacing: 28) {
            if let rating = movie.ratings?.imdb?.value, rating > 0 {
                badge("imdb", "IMDb", rating.formatted(.number.precision(.fractionLength(1))))
            }

            if let rating = movie.ratings?.rottenTomatoes?.value, rating > 0 {
                badge(rating > 60 ? "rt-fresh" : "rt-rotten", "Rotten Tomatoes", "\(Int(rating))%")
            }

            if let rating = movie.ratings?.metacritic?.value, rating > 0 {
                badge("metacritic", "Metacritic", "\(Int(rating))")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    private func badge(_ image: String, _ source: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Image(image)
                .resizable()
                .scaledToFit()
                .frame(height: 28)

            Text(value)
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(source) \(value)"))
    }
}
