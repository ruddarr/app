import SwiftUI

struct TVCalendarView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    @State private var calendar = MediaCalendar()

    var body: some View {
        NavigationStack {
            content
                .tvRouteDestinations()
        }
        // not the instances themselves, which change whenever their profiles or tags are refreshed
        .task(id: settings.configuredInstances.map(\.configuration)) {
            await load()
        }
        .onBecomeActive(perform: load)
    }

    private func load() async {
        let instances = settings.configuredInstances

        if !calendar.instances.sameConfiguration(as: instances) {
            // a new calendar, the previous one may still be loading and would skip this load
            calendar = MediaCalendar()
            calendar.instances = instances
        }

        // finishes when the tab is left, a cancelled load would read as an empty calendar
        await Task { await calendar.load() }.value
    }

    @ViewBuilder
    private var content: some View {
        if upcomingDates.isEmpty, let error = calendar.error {
            TVErrorView(error: error) {
                Task { await load() }
            }
        } else if upcomingDates.isEmpty, calendar.isLoading {
            TVLoadingView()
        } else if upcomingDates.isEmpty {
            ContentUnavailableView(
                "Nothing Scheduled",
                systemImage: "calendar",
                description: Text("Upcoming movies and episodes of your instances will appear here.")
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 40) {
                    ForEach(upcomingDates, id: \.self) { timestamp in
                        day(timestamp)
                    }
                }
                .padding(.horizontal, TVLayout.horizontalMargin)
                .padding(.vertical, 40)
            }
        }
    }

    private func day(_ timestamp: TimeInterval) -> some View {
        let date = Date(timeIntervalSince1970: timestamp)
        let movies = calendar.movies[timestamp] ?? []
        // grouped by instance as they load
        let episodes = (calendar.episodes[timestamp] ?? [])
            .sorted { ($0.airDateUtc ?? .distantPast) < ($1.airDateUtc ?? .distantPast) }
        let isFirstDay = timestamp == upcomingDates.first

        return VStack(alignment: .leading, spacing: 0) {
            TVSectionHeader(title: dayLabel(date), subtitle: date.formatted(.dateTime.month(.wide).day()))

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: TVLayout.posterSpacing) {
                    ForEach(movies) { movie in
                        TVCalendarItem(
                            artwork: movie.remoteFanart ?? movie.remotePoster,
                            title: movie.title,
                            subtitle: movie.releaseType(for: date).map { Text($0) } ?? Text(movie.yearLabel),
                            caption: nil,
                            instance: instanceLabel(movie.instanceId, opens: movie.instanceId == radarrInstance.id),
                            isDownloaded: movie.isDownloaded,
                            // detail pages show the selected instance, items of others can't be opened
                            route: movie.instanceId == radarrInstance.id ? .movie(movie.id, instance: radarrInstance.id) : nil
                        )
                        .tvDebugFocus("calendar", if: isFirstDay && movie.id == movies.first?.id)
                    }

                    ForEach(episodes) { episode in
                        TVCalendarItem(
                            artwork: episode.series?.remoteFanart ?? episode.series?.remotePoster,
                            title: episode.series?.title ?? episode.titleLabel,
                            subtitle: Text(verbatim: "\(episode.episodeLabel) · \(episode.titleLabel)"),
                            caption: episode.airDateUtc?.formatted(date: .omitted, time: .shortened),
                            instance: instanceLabel(episode.instanceId, opens: episode.instanceId == sonarrInstance.id),
                            isDownloaded: episode.isDownloaded,
                            route: episode.instanceId == sonarrInstance.id ? .series(episode.seriesId, instance: sonarrInstance.id) : nil
                        )
                        .tvDebugFocus("calendar", if: isFirstDay && movies.isEmpty && episode.id == episodes.first?.id)
                    }
                }
                .padding(.vertical, 28)
            }
            .scrollClipDisabled()
            // days have different numbers of items, moving down must reach the next one from any item
            .focusSection()
        }
    }

    private var upcomingDates: [TimeInterval] {
        let today = calendar.today()

        return calendar.dates.filter { timestamp in
            timestamp >= today && (
                !(calendar.movies[timestamp] ?? []).isEmpty || !(calendar.episodes[timestamp] ?? []).isEmpty
            )
        }
    }

    // items of other instances can't be opened, their instance tells why
    private func instanceLabel(_ id: Instance.ID?, opens: Bool) -> String? {
        guard !opens, let id else { return nil }
        return settings.instanceById(id)?.label
    }

    private func dayLabel(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return RelativeDate.today.label }
        if Calendar.current.isDateInTomorrow(date) { return RelativeDate.tomorrow.label }

        return date.formatted(.dateTime.weekday(.wide)).localizedCapitalized
    }
}

/// Landscape lockup with the artwork lifting on focus, used for scheduled releases.
private struct TVCalendarItem: View {
    let artwork: String?
    let title: String
    let subtitle: Text
    let caption: String?
    let instance: String?
    let isDownloaded: Bool
    let route: TVRoute?

    var body: some View {
        if let route {
            NavigationLink(value: route) { label }
                .buttonStyle(.borderless)
        } else {
            // still focusable so the shelves can be scrolled with the remote, but not a button
            label
                .focusable()
                .accessibilityElement(children: .combine)
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVArtwork(url: artwork, width: 800)
                .frame(width: 480, height: 270)
                .overlay(alignment: .bottomLeading) {
                    if let caption { capsule(caption) }
                }
                .overlay(alignment: .topLeading) {
                    if let instance { capsule(instance) }
                }
                .overlay(alignment: .topTrailing) {
                    if isDownloaded {
                        Image(systemName: "checkmark")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.green)
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.65), in: .circle)
                            .padding(12)
                            .accessibilityLabel("Downloaded")
                    }
                }
                .clipShape(.rect(cornerRadius: TVLayout.cornerRadius))
                .hoverEffect(.highlight)

            TVLockupCaption(title: Text(title), subtitle: subtitle)
                .frame(width: 480, alignment: .leading)
        }
    }

    private func capsule(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            // the capsule is always dark, also in the light appearance
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(.black.opacity(0.65), in: .capsule)
            .padding(14)
    }
}
