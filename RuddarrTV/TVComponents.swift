import SwiftUI

/// Label of a button that sends a request: a spinner while it runs. The button isn't disabled, the focus would leave it.
struct TVWorkingLabel<Content: View>: View {
    let isWorking: Bool
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if isWorking {
                ProgressView()
                    // the accent tint would vanish on the focused platter
                    .tint(TVControlLabelStyle())
            } else {
                content
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct TVMonitoredTag: View {
    let isMonitored: Bool

    var body: some View {
        TVTag(
            label: isMonitored ? String(localized: "Monitored") : String(localized: "Unmonitored"),
            systemImage: isMonitored ? "bookmark.fill" : "bookmark.slash"
        )
    }
}

/// Label of the button that toggles the monitoring of a movie, series or episode.
struct TVMonitorLabel: View {
    let isMonitored: Bool

    var body: some View {
        Label(
            isMonitored ? "Unmonitor" : "Monitor",
            systemImage: isMonitored ? "bookmark.fill" : "bookmark"
        )
    }
}

/// State of a movie or series in the library, like "Downloaded" or "Missing".
struct TVStateTag: View {
    let label: String
    let isDownloaded: Bool
    let isWaiting: Bool
    let isMissing: Bool

    var body: some View {
        TVTag(label: label, systemImage: style.systemImage, tint: style.tint)
    }

    private var style: (systemImage: String, tint: Color) {
        if isDownloaded { return ("checkmark.circle.fill", .green) }
        if isWaiting { return ("clock.fill", .blue) }
        if isMissing { return ("exclamationmark.circle.fill", .orange) }
        return ("minus.circle.fill", .secondary)
    }
}

extension TVStateTag {
    init(movie: Movie) {
        self.init(
            label: movie.stateLabel,
            isDownloaded: movie.isDownloaded,
            isWaiting: movie.isWaiting,
            isMissing: movie.monitored && movie.isAvailable
        )
    }

    init(series: Series) {
        self.init(
            label: series.stateLabel,
            isDownloaded: series.isDownloaded,
            isWaiting: series.isWaiting,
            isMissing: series.monitored
        )
    }
}

struct TVSeriesRating: View {
    let series: Series

    var body: some View {
        if let rating = series.ratings, rating.votes > 0, rating.value > 0 {
            Label(rating.value.formatted(.decimal(1)), systemImage: "star.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}

/// Round symbol in the corner of an artwork.
struct TVArtworkBadge: View {
    let systemImage: String
    let tint: Color
    /// Read by VoiceOver instead of the symbol name.
    let label: LocalizedStringKey

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 44, height: 44)
            .background(.black.opacity(0.65), in: .circle)
            .padding(12)
            .accessibilityLabel(label)
    }
}

/// Titled row of items scrolling sideways.
struct TVShelf<Content: View>: View {
    let title: String
    let subtitle: String
    /// Room for the focused item to grow.
    let padding: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TVSectionHeader(title: title, subtitle: subtitle)

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: TVLayout.posterSpacing) {
                    content
                }
                .padding(.vertical, padding)
            }
            .scrollClipDisabled()
            // shelves have different lengths, moving down must reach the next one from any item
            .focusSection()
        }
    }
}
