import SwiftUI

/// Horizontal shelf of episode cards, pressing a card shows the full episode overview.
struct TVEpisodeShelf: View {
    let episodes: [Episode]

    @State private var selection: Episode?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 40) {
                ForEach(episodes) { episode in
                    Button {
                        selection = episode
                    } label: {
                        TVEpisodeCard(episode: episode)
                    }
                    .buttonStyle(.card)
                    .tvDebugFocus("episode", if: episode.id == episodes.first?.id)
                }
            }
            .padding(.vertical, 24)
        }
        .scrollClipDisabled()
        .focusSection()
        .sheet(item: $selection) { episode in
            TVTextSheet(
                title: episode.titleLabel,
                subtitle: [episode.episodeLabel, episode.airDateTimeLabel, episode.stateLabel].joined(separator: " · "),
                text: episode.overview ?? ""
            )
        }
    }
}

struct TVEpisodeCard: View {
    let episode: Episode

    static let size = CGSize(width: 540, height: 300)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(episode.episodeLabel)
                    .monospacedDigit()

                if episode.isPremiere {
                    Text(episode.premiereLabel)
                } else if episode.isSpecial {
                    Text(episode.specialLabel)
                }

                Spacer()

                Image(systemName: status.icon)
                    .foregroundStyle(status.tint)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)

            Text(episode.titleLabel)
                .font(.headline)
                .lineLimit(2)

            if let overview = episode.overview, !overview.isEmpty {
                Text(overview)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            Spacer(minLength: 0)

            Text([episode.airDateLabel, episode.runtimeLabel].compactMap { $0 }.joined(separator: " · "))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(28)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    }

    private var status: (icon: String, tint: Color) {
        if episode.isDownloaded { return ("checkmark.circle.fill", .green) }
        if !episode.monitored { return ("bookmark.slash", .secondary) }
        if episode.isMissing { return ("exclamationmark.circle.fill", .orange) }
        return ("clock", .secondary)
    }
}
