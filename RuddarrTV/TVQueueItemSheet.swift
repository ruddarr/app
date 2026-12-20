import SwiftUI

/// Details of a download in the queue, with its messages and the options to remove it.
struct TVQueueItemSheet: View {
    let item: QueueItem
    /// Opens the movie or series of the download, in the tab that presented the sheet.
    let open: (TVRoute) -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance
    @Environment(\.dismiss) private var dismiss

    @State private var removeFromClient = false
    @State private var blocklist = false
    @State private var searchReplacement = false
    @State private var isWorking = false
    @State private var error: API.Error?

    var body: some View {
        HStack(alignment: .top, spacing: 100) {
            // compact when it fits, long import warnings scroll as their groups get the focus
            ViewThatFits(in: .vertical) {
                details
                    .frame(maxWidth: .infinity, alignment: .leading)

                ScrollView {
                    details
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollClipDisabled()
            }

            actions
                .frame(width: 760)
        }
        .padding(80)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 12) {
                // without its media, the download is titled with its release name, which needs more room
                Text(item.titleLabel)
                    .font(item.titleLabel == item.title ? .title3.bold() : .title2.bold())
                    .lineLimit(item.titleLabel == item.title ? 5 : 3)

                // the release name, unless it's already the title above
                if let title = item.title, title != item.titleLabel {
                    Text(title)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            HStack(spacing: 16) {
                TVDownloadTag(item: item)

                // the tag of a running download already shows its progress
                if item.queueStatus != .downloading {
                    Text(item.progressLabel)
                        .font(.callout.weight(.semibold))
                        .monospacedDigit()
                }
            }

            TVInformationList(items: [
                TVInformationItem(String(localized: "Quality"), item.quality.quality.label),
                TVInformationItem(String(localized: "Size"), formatBytes(item.size)),
                TVInformationItem(String(localized: "Client"), item.downloadClient),
                TVInformationItem(String(localized: "Indexer"), item.indexer),
                // the queue gathers every instance, say which one the removal applies to
                TVInformationItem(String(localized: "Instance"), settings.instances.count > 1 ? instanceLabel : nil),
            ])

            messages
        }
    }

    // warnings explain why a download doesn't import, like on iOS
    private var messages: some View {
        ForEach(item.messages, id: \.self) { message in
            VStack(alignment: .leading, spacing: 6) {
                if let title = message.title {
                    Text(title)
                        .font(.callout.weight(.semibold))
                }

                ForEach(message.messages, id: \.self) { line in
                    Label(line, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .tvHighlight()
            .focusable()
            .accessibilityElement(children: .combine)
        }
    }

    private var actions: some View {
        VStack(spacing: 24) {
            if let route {
                Button {
                    open(route)
                } label: {
                    Label(item.movieId != nil ? "Open Movie" : "Open Series", systemImage: "arrow.right.circle")
                        .frame(maxWidth: .infinity)
                }
            }

            Group {
                Toggle("Remove from Client", isOn: $removeFromClient)
                Toggle("Blocklist Release", isOn: $blocklist)

                if blocklist {
                    Toggle("Search for Replacement", isOn: $searchReplacement)
                }
            }
            .foregroundStyle(TVControlLabelStyle())

            Button(role: .destructive) {
                Task { await remove() }
            } label: {
                if isWorking {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    Label("Remove Task", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
            }
            // the red label of the destructive role is hard to read on its red platter
            .foregroundStyle(TVControlLabelStyle())
            .padding(.top, 16)

            // next to the button that failed, rather than below the messages
            if let error {
                Text(error.errorDescription ?? String(localized: "Something Went Wrong"))
                    .font(.callout)
                    .foregroundStyle(.red)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onChange(of: error?.errorDescription) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
    }

    private var instanceLabel: String? {
        item.instanceId.flatMap { settings.instanceById($0)?.label }
    }

    // detail pages show the selected instance, downloads of others can't be opened
    private var route: TVRoute? {
        if let movieId = item.movieId, item.instanceId == radarrInstance.id {
            return .movie(movieId, instance: radarrInstance.id)
        }

        if let seriesId = item.seriesId, item.instanceId == sonarrInstance.id {
            return .series(seriesId, instance: sonarrInstance.id)
        }

        return nil
    }

    // same request as `TaskRemovalView` on iOS and macOS
    private func remove() async {
        guard !isWorking else { return }
        guard let instanceId = item.instanceId, let instance = settings.instanceById(instanceId) else { return }

        error = nil
        isWorking = true
        defer { isWorking = false }

        do {
            _ = try await dependencies.api.instance.deleteQueueTask(
                item.id, removeFromClient, blocklist, blocklist && searchReplacement, instance
            )

            Queue.shared.markDeleted(item)
            await Queue.shared.fetchTasks()

            dismiss()
        } catch is CancellationError {
            // do nothing
        } catch let apiError as API.Error {
            error = apiError
        } catch {
            self.error = API.Error(from: error)
        }
    }
}
