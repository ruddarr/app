import SwiftUI

/// The options of a movie in the add and edit forms, the same as those of `MovieForm` on iOS and macOS.
struct TVMovieFields: View {
    @Binding var movie: Movie

    @Environment(RadarrInstance.self) private var instance

    var body: some View {
        if movie.exists {
            Toggle("Monitored", isOn: $movie.monitored)
        } else {
            TVFormPicker(
                title: String(localized: "Monitor"),
                selection: monitor,
                options: MovieMonitorType.allCases.map { ($0, $0.label) }
            )
        }

        TVFormPicker(
            title: String(localized: "Minimum Availability"),
            selection: $movie.minimumAvailability,
            options: [MovieStatus.announced, .inCinemas, .released].map { ($0, $0.label) }
        )

        TVFormPicker(
            title: String(localized: "Quality Profile"),
            selection: $movie.qualityProfileId,
            options: instance.qualityProfiles.map { ($0.id, $0.name) }
        )

        TVRootFolderPicker(selection: $movie.rootFolderPath, folders: instance.rootFolders)

        if !instance.tags.isEmpty {
            TVTagsMenu(selection: $movie.tags, tags: instance.tags)
        }

        if !movie.exists {
            Toggle("Start Search", isOn: searchForMovie)
                .disabled(!movie.monitored)
        }
    }

    private var monitor: Binding<MovieMonitorType> {
        Binding(
            get: { movie.addOptions?.monitor ?? .movieOnly },
            set: { type in
                movie.addOptions?.monitor = type
                movie.monitored = type != .none

                if type == .none {
                    movie.addOptions?.searchForMovie = false
                }
            }
        )
    }

    private var searchForMovie: Binding<Bool> {
        Binding(
            get: { movie.addOptions?.searchForMovie ?? false },
            set: { movie.addOptions?.searchForMovie = $0 }
        )
    }
}

/// The options of a series in the add and edit forms, the same as those of `SeriesForm` on iOS and macOS.
struct TVSeriesFields: View {
    @Binding var series: Series

    @Environment(SonarrInstance.self) private var instance

    var body: some View {
        if series.exists {
            Toggle("Monitored", isOn: $series.monitored)

            Toggle("Monitor New Seasons", isOn: Binding(
                get: { series.monitorNewItems == .all },
                set: { series.monitorNewItems = $0 ? .all : SeriesMonitorNewItems.none }
            ))
        } else {
            TVFormPicker(
                title: String(localized: "Monitor"),
                selection: monitor,
                options: SeriesMonitorType.allCases
                    .filter { ![.unknown, .latestSeason, .skip].contains($0) }
                    .map { ($0, $0.label) }
            )
        }

        TVFormPicker(
            title: String(localized: "Quality Profile"),
            selection: $series.qualityProfileId,
            options: instance.qualityProfiles.map { (Optional($0.id), $0.name) }
        )

        TVFormPicker(
            title: String(localized: "Series Type"),
            selection: $series.seriesType,
            options: SeriesType.allCases.map { ($0, $0.label) }
        )

        Toggle("Season Folders", isOn: $series.seasonFolder)

        if !instance.tags.isEmpty {
            TVTagsMenu(selection: $series.tags, tags: instance.tags)
        }

        TVRootFolderPicker(selection: $series.rootFolderPath, folders: instance.rootFolders)

        if !series.exists {
            TVFormPicker(
                title: String(localized: "Start Search"),
                selection: search,
                options: SeriesSearchType.allCases.map { ($0, $0.label) }
            )
            .disabled(series.addOptions?.monitor == SeriesMonitorType.none)
        }
    }

    private var monitor: Binding<SeriesMonitorType> {
        Binding(
            get: { series.addOptions?.monitor ?? .none },
            set: { type in
                series.addOptions?.monitor = type

                if type == .none {
                    series.addOptions?.search = .none
                }
            }
        )
    }

    private var search: Binding<SeriesSearchType> {
        Binding(
            get: { series.addOptions?.search ?? .none },
            set: { series.addOptions?.search = $0 }
        )
    }
}
