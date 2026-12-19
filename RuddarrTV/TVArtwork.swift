import SwiftUI
import Nuke
import NukeUI

extension Movie {
    var remoteFanart: String? {
        images.first { $0.coverType == "fanart" }?.remoteURL
    }
}

extension Series {
    var remoteFanart: String? {
        images.first { $0.coverType == "fanart" }?.remoteURL
    }
}

struct TVPoster: View {
    let url: String?
    let title: String

    var body: some View {
        CachedAsyncImage(.poster, url, placeholder: title)
            .aspectRatio(2 / 3, contentMode: .fit)
            .clipShape(.rect(cornerRadius: TVLayout.cornerRadius))
    }
}

/// Landscape artwork (fanart) that fills its frame, loaded at a size suited for the TV.
struct TVArtwork: View {
    let url: String?
    var width: CGFloat = 1_920

    var body: some View {
        Color.black.opacity(0.3)
            .overlay {
                if let url = sizedURL {
                    LazyImage(
                        request: ImageRequest(url: url, processors: [.resize(width: width)]),
                        transaction: .init(animation: .smooth)
                    ) { state in
                        if let image = state.image {
                            image.resizable().scaledToFill()
                        }
                    }
                    .pipeline(Images.shared)
                }
            }
            .clipped()
    }

    // TMDb serves huge originals, a smaller rendition is plenty
    private var sizedURL: URL? {
        guard let url = URL(string: url ?? "") else { return nil }

        guard url.host()?.hasSuffix("image.tmdb.org") == true else { return url }

        let size = width > 800 ? "w1280" : "w780"
        let sized = url.absoluteString.replacingOccurrences(of: "/t/p/original/", with: "/t/p/\(size)/")

        return URL(string: sized) ?? url
    }
}

/// Full-bleed backdrop for detail pages, darkened towards the content for legibility.
struct TVBackdrop: View {
    let url: String?

    var body: some View {
        TVArtwork(url: url)
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.85), location: 0),
                        .init(color: .black.opacity(0.55), location: 0.45),
                        .init(color: .black.opacity(0.3), location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
            .overlay {
                // the information column on the trailing side needs a dark base as well
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.25),
                        .init(color: .black.opacity(0.55), location: 0.6),
                        .init(color: .black, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .ignoresSafeArea()
    }
}

enum TVPosterBadge {
    case missing
    case waiting
    case unmonitored
    case downloading

    var systemImage: String {
        switch self {
        case .missing: "exclamationmark"
        case .waiting: "clock"
        case .unmonitored: "bookmark.slash"
        case .downloading: "arrow.down"
        }
    }

    // existing state labels, read by VoiceOver instead of the symbol names
    var label: LocalizedStringKey {
        switch self {
        case .missing: "Missing"
        case .waiting: "Waiting"
        case .unmonitored: "Unmonitored"
        case .downloading: "Downloading"
        }
    }

    var tint: Color {
        switch self {
        case .missing: .orange
        case .waiting, .unmonitored: .white
        case .downloading: .blue
        }
    }
}

/// A poster with its title underneath, lifting with the focus like the Apple TV app.
struct TVPosterLockup: View {
    let url: String?
    let title: String
    var subtitle: String?
    var badge: TVPosterBadge?
    var progress: Float?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVPoster(url: url, title: title)
                .overlay(alignment: .topTrailing) {
                    if let badge {
                        Image(systemName: badge.systemImage)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(badge.tint)
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.65), in: .circle)
                            .padding(12)
                            .accessibilityLabel(badge.label)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let progress {
                        ProgressView(value: progress)
                            .tint(.white)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 14)
                    }
                }
                .hoverEffect(.highlight)

            TVLockupCaption(title: Text(title), subtitle: subtitle.map { Text($0) })
        }
    }
}

/// Title and subtitle under a lockup, moving down while the artwork above is lifted by the focus.
struct TVLockupCaption: View {
    let title: Text
    var subtitle: Text?

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            title
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)

            subtitle?
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .offset(y: isFocused ? 20 : 0)
        .animation(.smooth(duration: 0.2), value: isFocused)
    }
}

extension TVPosterLockup {
    init(movie: Movie) {
        self.init(url: movie.remotePoster, title: movie.title, subtitle: movie.yearLabel, badge: movie.posterBadge)
    }

    init(series: Series) {
        let percent = series.percentOfEpisodes

        self.init(
            url: series.remotePoster,
            title: series.title,
            subtitle: "\(series.yearLabel) · \(String(localized: "\(series.seasonCount) Season"))",
            badge: series.posterBadge,
            progress: series.monitored && percent > 0 && percent < 100 ? percent / 100 : nil
        )
    }
}

@MainActor
private extension Movie {
    var posterBadge: TVPosterBadge? {
        if Queue.shared.active.contains(where: { $0.movieId == id && $0.instanceId == instanceId }) { return .downloading }
        if isDownloaded { return nil }
        if !monitored { return .unmonitored }
        if isWaiting { return .waiting }
        return isAvailable ? .missing : .waiting
    }
}

@MainActor
private extension Series {
    var posterBadge: TVPosterBadge? {
        if Queue.shared.active.contains(where: { $0.seriesId == id && $0.instanceId == instanceId }) { return .downloading }
        if isDownloaded { return nil }
        if !monitored { return .unmonitored }
        if isWaiting { return .waiting }
        return episodeFileCount == 0 ? .missing : nil
    }
}

struct TVPosterGrid<Item: Identifiable, Label: View>: View {
    let items: [Item]
    let route: (Item) -> TVRoute
    @ViewBuilder let label: (Item) -> Label

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: TVLayout.posterSpacing, alignment: .top),
        count: 6
    )

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 72) {
                ForEach(items) { item in
                    NavigationLink(value: route(item)) {
                        label(item)
                    }
                    .buttonStyle(.borderless)
                    .tvDebugFocus("grid", if: item.id == items.first?.id)
                }
            }
            .padding(.horizontal, TVLayout.horizontalMargin)
            .padding(.vertical, 40)
        }
    }
}
