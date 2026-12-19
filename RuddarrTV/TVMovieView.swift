import SwiftUI

struct TVMovieView: View {
    @Binding var movie: Movie

    @Environment(RadarrInstance.self) private var instance

    @State private var message: String?

    var body: some View {
        TVDetailPage(backdrop: movie.remoteFanart ?? movie.remotePoster) {
            TVDetailHeader(
                title: movie.title,
                metadata: [movie.yearLabel, movie.runtimeLabel ?? "", movie.genreLabel],
                certification: movie.certification.flatMap { $0.isEmpty || $0 == "0" ? nil : $0 },
                overview: movie.overview,
                information: information
            ) {
                TVTag(label: movie.stateLabel, systemImage: stateIcon, tint: stateTint)

                TVTag(
                    label: movie.monitored ? String(localized: "Monitored") : String(localized: "Unmonitored"),
                    systemImage: movie.monitored ? "bookmark.fill" : "bookmark.slash"
                )

                TVMovieRatings(movie: movie)
                    .padding(.leading, 12)
            } actions: {
                Group {
                    Button {
                        Task { await dispatchSearch() }
                    } label: {
                        Label("Automatic Search", systemImage: "magnifyingglass")
                    }
                    .tvDebugFocus("action")

                    Button {
                        Task { await toggleMonitor() }
                    } label: {
                        Label(
                            movie.monitored ? "Unmonitor" : "Monitor",
                            systemImage: movie.monitored ? "bookmark.slash" : "bookmark"
                        )
                    }
                }
                .disabled(instance.movies.isWorking)

                TVStatusMessage(message: message)
                    .padding(.leading, 8)
            }
        }
        .task {
            _ = await instance.movies.get(movie)
        }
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

    private func toggleMonitor() async {
        movie.monitored.toggle()

        guard await instance.movies.update(movie) else {
            movie.monitored.toggle()
            message = instance.movies.error?.errorDescription
            instance.movies.error = nil
            return
        }

        message = movie.monitored
            ? String(localized: "Monitored")
            : String(localized: "Unmonitored")
    }

    private func dispatchSearch() async {
        guard await instance.movies.command(.search([movie.id])) else {
            message = instance.movies.error?.errorDescription
            instance.movies.error = nil
            return
        }

        message = String(localized: "Movie Search Queued")
    }
}

struct TVMovieRatings: View {
    let movie: Movie

    var body: some View {
        HStack(spacing: 28) {
            if let rating = movie.ratings?.imdb?.value, rating > 0 {
                badge("imdb", rating.formatted(.number.precision(.fractionLength(1))))
            }

            if let rating = movie.ratings?.rottenTomatoes?.value, rating > 0 {
                badge(rating > 60 ? "rt-fresh" : "rt-rotten", "\(Int(rating))%")
            }

            if let rating = movie.ratings?.metacritic?.value, rating > 0 {
                badge("metacritic", "\(Int(rating))")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    private func badge(_ image: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Image(image)
                .resizable()
                .scaledToFit()
                .frame(height: 28)

            Text(value)
                .monospacedDigit()
        }
    }
}
