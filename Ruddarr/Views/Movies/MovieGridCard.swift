import SwiftUI

struct MovieGridCard: View {
    var movie: Movie

    @Environment(\.deviceType) private var deviceType
    @Environment(RadarrInstance.self) private var instance

    @State private var queueStatus: QueueItemStatus?

    var body: some View {
        HStack(alignment: .top, spacing: deviceType == .phone ? 10 : 14) {
            poster
                .frame(width: posterWidth)

            VStack(alignment: .leading) {
                Text(movie.title)
                    .lineLimit(1)
                    .font(.headline)

                HStack(spacing: 6) {
                    Text(movie.yearLabel)

                    if let runtime = movie.runtimeLabel {
                        Bullet()
                        Text(runtime)
                    }
                }
                .lineLimit(1)
                .font(.subheadline)
                .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    if let file = movie.movieFile {
                        Text(file.quality.quality.label)

                        if let size = movie.sizeLabel {
                            Bullet()
                            Text(size)
                        }
                    } else {
                        Text(qualityProfile)
                        Bullet()
                        Text(movie.minimumAvailability.label)
                    }
                }
                .lineLimit(1)
                .font(.subheadline)
                .foregroundStyle(.secondary)

                Spacer()

                icons
            }
            .padding(.vertical, deviceType == .phone ? 8 : 10)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(.card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contextMenu {
            MovieContextMenu(movie: movie)
        } preview: {
            poster.frame(width: 300, height: 450)
        }
        .tracksQueueStatus(movie.queueKey, into: $queueStatus)
    }

    var poster: some View {
        CachedAsyncImage(.poster, movie.remotePoster)
            .aspectRatio(
                CGSize(width: 150, height: 225),
                contentMode: .fill
            )
    }

    var posterWidth: CGFloat {
        deviceType == .phone ? 80 : 90
    }

    var icons: some View {
        HStack {
            let iconScale: Image.Scale = deviceType == .phone ? .small : .medium

            Image(systemName: "bookmark")
                .symbolVariant(movie.monitored ? .fill : .none)
                .imageScale(iconScale)

            Group {
                if let queueStatus {
                    QueueStatusIcon(status: queueStatus)
                } else if movie.isDownloaded {
                    Image(systemName: "checkmark").symbolVariant(.circle.fill)
                } else if movie.isWaiting {
                    Image(systemName: "clock")
                } else if movie.monitored {
                    Image(systemName: "xmark").symbolVariant(.circle)
                }
            }
            .imageScale(iconScale)

            if !movie.isDownloaded, let release = movie.nextReleaseDate {
                nextRelease(release)
                    .imageScale(iconScale)
            }
        }
        .font(.body)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    func nextRelease(_ release: MovieReleaseDate) -> some View {
        HStack(spacing: 6) {
            Image(systemName: release.type == .cinema ? "popcorn" : "opticaldisc")

            Text(release.relativeLabel)
                .font(.footnote)
                .fontWeight(.semibold)
        }
        .foregroundStyle(release.type == .cinema ? .orange : .blue)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(release.type.label), \(release.relativeLabel)"))
    }

    var qualityProfile: String {
        instance.qualityProfiles.first(
            where: { $0.id == movie.qualityProfileId }
        )?.name ?? String(localized: "Unknown")
    }
}

#Preview {
    let movies: [Movie] = PreviewData.load(name: "movies")

    NavigationStack {
        ScrollView {
            MediaGrid(items: movies, style: .cards) { movie in
                MovieGridCard(movie: movie)
            }
            .scenePadding(.horizontal)
        }
        .withAppState()
    }
}
