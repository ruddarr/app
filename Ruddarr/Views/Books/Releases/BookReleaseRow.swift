import SwiftUI

struct BookReleaseRow: View {
    var release: BookRelease

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(release.title.breakable(minimumTail: 8))
                    .font(.headline)
                    .fontWeight(.semibold)

                Spacer()

                if release.rejected {
                    Image(systemName: "exclamationmark.square")
                        .symbolVariant(.fill)
                        .foregroundStyle(.orange)
                }
            }

            HStack(spacing: 6) {
                Text(release.qualityLabel)
                Bullet()
                Text(release.sizeLabel)
                Bullet()
                Text(release.ageLabel)
            }
            .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                Text(release.typeLabel)
                    .foregroundStyle(peerColor)

                Bullet()
                Text(release.indexerLabel)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .font(.subheadline)
        .contentShape(Rectangle())
    }

    var peerColor: any ShapeStyle {
        guard release.isTorrent else { return .green }

        return switch release.seeders ?? 0 {
        case 10...: .green
        case 1..<10: .orange
        default: .red
        }
    }
}
