import SwiftUI
import Sentry

struct MoviePreviewView: View {
    @State var movie: Movie

    @State private var presentingForm: Bool = false

    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var instance

    @Environment(\.dismiss) private var dismiss
    @Environment(\.deviceType) private var deviceType

    @AppStorage("movieDefaults", store: dependencies.store) var movieDefaults: MovieDefaults = .init()

    var body: some View {
        ScrollView {
            MovieDetails(movie: movie)
                .padding(.top)
                .containerHorizontalMargins()
                .environment(settings)
        }
        .scrollContainerMargins()
        .safeNavigationBarTitleDisplayMode(.inline)
        .toolbar {
            toolbarNextButton
        }
        .sensoryAlert(
            isPresented: instance.movies.errorBinding,
            error: instance.movies.error
        ) { _ in
            Button("OK") { instance.movies.error = nil }
        } message: { error in
            Text(error.recoverySuggestionFallback)
        }.untintedAlerts()
        .sheet(isPresented: $presentingForm) {
            NavigationStack {
                MovieForm(movie: $movie)
                    .toolbar {
                        toolbarCancelButton
                        toolbarSaveButton
                    }
                    #if os(iOS)
                        .padding(.top, -25)
                    #endif
                    .horizontalToolbarOnly()
            }
            .environment(instance)
            .environment(settings)
            .presentationDetents(dynamic: [deviceType == .phone ? .medium : .large])
            .presentationBackground(.sheetBackground)
        }
    }

    @ToolbarContentBuilder
    var toolbarCancelButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button {
                presentingForm = false
            } label: {
                Label("Cancel", systemImage: "xmark")
                    .hideIconOnMac()
            }
            .toolbarTextButtonOnMac()
            .tint(.primary)
        }
    }

    @ToolbarContentBuilder
    var toolbarNextButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("Add Movie", systemImage: "plus") {
                presentingForm = true
            }
            .hideIconOnMac()
            .buttonStyle(.glassProminent)
            .disabled(presentingForm)
        }
    }

    @ToolbarContentBuilder
    var toolbarSaveButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                Task {
                    await addMovie()
                }
            } label: {
                if instance.movies.isWorking {
                    ButtonProgressView()
                } else {
                    Label("Add Movie", systemImage: "checkmark")
                        .hideIconOnMac()
                }
            }
            .prominentGlassButtonStyle(!instance.movies.isWorking)
            .disabled(instance.movies.isWorking || instance.rootFolders.isEmpty || instance.qualityProfiles.isEmpty)
        }
    }

    func addMovie() async {
        movieDefaults = .init(from: movie)

        guard await instance.movies.add(movie) else {
            leaveBreadcrumb(.error, category: "view.movie.preview", message: "Failed to add movie", data: ["error": instance.movies.error ?? ""])

            return
        }

        guard let addedMovie = instance.movies.byTmdbId(movie.tmdbId) else {
            fatalError("Failed to locate added movie by TMDB id")
        }

        instance.lookup.updateItem(addedMovie)

        #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif

        presentingForm = false

        let moviePath = MoviesPath.movie(addedMovie.id)

        if !dependencies.router.moviesPath.isEmpty {
            dependencies.router.moviesPath.removeLast()
        }

        try? await Task.sleep(for: .milliseconds(50))
        dependencies.router.moviesPath.append(moviePath)

        Telemetry.record(.movieAdded, attributes: [
            "tmdb": movie.tmdbId,
            "imdb": movie.imdbId ?? 0,
        ])

        maybeAskForReview()

        if movie.monitored, movie.addOptions?.searchForMovie == true {
            try? await Task.sleep(for: .seconds(1))
            dependencies.toast.show(.movieSearchQueued)
        }
    }
}

#Preview {
    let movies: [Movie] = PreviewData.load(name: "movie-lookup")
    let movie = movies.first(where: { $0.tmdbId == 432_383 }) ?? movies[0]

    dependencies.router.selectedTab = .movies

    dependencies.router.moviesPath.append(
        MoviesPath.preview(
            try? JSONEncoder().encode(movie)
        )
    )

    return ContentView()
        .withRadarrInstance(movies: movies)
        .withAppState()
        .macPreviewFrame()
}
