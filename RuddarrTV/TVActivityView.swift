import SwiftUI

struct TVActivityView: View {
    private var queue = Queue.shared

    @State private var path: [TVRoute] = []
    @State private var selection: QueueItem?
    @State private var hasFetched = false
    // each poll clears the error until it ends, an unreachable instance mustn't read as an empty queue
    @State private var lastError: API.Error?

    var body: some View {
        NavigationStack(path: $path) {
            content
                .tvRouteDestinations()
        }
        .sheet(item: $selection) { selected in
            // the queue refreshes while the sheet is open
            TVQueueItemSheet(item: current(selected) ?? selected) { route in
                selection = nil

                // pushing while the sheet is still closing would be ignored
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    path.append(route)
                }
            }
        }
        .onChange(of: queue.items) {
            // the download finished or was removed elsewhere
            if let selection, current(selection) == nil { self.selection = nil }
        }
        .task {
            // `Queue` polls every 5 seconds, fetch right away when the tab opens
            await queue.fetchTasks()
            // the fetch is skipped while a poll runs, which ends it
            if !queue.isLoading { fetched() }
        }
        .onChange(of: queue.isLoading) { _, isLoading in
            if !isLoading { fetched() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if items.isEmpty, let error = queue.error ?? lastError {
            TVErrorView(error: error)
        } else if items.isEmpty, queue.isLoading, !hasFetched {
            // only for the first fetch, the polling would flash it over the empty state
            TVLoadingView()
        } else if items.isEmpty {
            ContentUnavailableView(
                "Queues Empty",
                systemImage: "tray",
                description: Text("All instance queues are empty.")
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 32) {
                    // the rows of the last successful fetch stay, they mustn't read as up to date
                    if let lastError {
                        TVWarningLabel(text: errorLabel(lastError))
                            .font(.callout)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    ForEach(items, id: \.rowId) { item in
                        Button {
                            selection = item
                        } label: {
                            TVQueueRow(item: item)
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(.horizontal, TVLayout.horizontalMargin)
                .padding(.vertical, 40)
            }
        }
    }

    private func fetched() {
        hasFetched = true

        // announced once per failure, the next polls fail alike
        if let error = queue.error, lastError == nil, !items.isEmpty {
            AccessibilityNotification.Announcement(errorLabel(error)).post()
        }

        withAnimation { lastError = queue.error }
    }

    private func errorLabel(_ error: API.Error) -> String {
        error.errorDescription ?? String(localized: "Something Went Wrong")
    }

    // looked up by its task, another episode may lead its season pack by now
    private func current(_ selected: QueueItem) -> QueueItem? {
        guard let instanceId = selected.instanceId else { return nil }
        guard let task = queue.items[instanceId]?.first(where: { $0.id == selected.id }) else { return nil }

        return items.first { $0.taskGroup == task.taskGroup }
    }

    private var items: [QueueItem] {
        queue.items.values
            .flatMap { $0 }
            .groupedByTask()
            .sorted { ($0.added ?? .distantPast) > ($1.added ?? .distantPast) }
    }
}

private struct TVQueueRow: View {
    let item: QueueItem

    var body: some View {
        HStack(spacing: 36) {
            Group {
                if let poster = item.movie?.remotePoster ?? item.series?.remotePoster {
                    CachedAsyncImage(.poster, poster)
                } else {
                    // queue items of removed media have no artwork
                    Image(systemName: item.movieId != nil ? "film" : "tv")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.white.opacity(0.08))
                }
            }
            .frame(width: 100, height: 150)
            .clipShape(.rect(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 12) {
                Text(item.titleLabel)
                    .font(.headline)
                    .lineLimit(1)

                HStack(spacing: 12) {
                    Label(item.tvStatusLabel, systemImage: item.hasIssue ? "exclamationmark.triangle.fill" : statusIcon)
                        .foregroundStyle(item.hasIssue ? .orange : .primary)

                    Text(details)
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                .lineLimit(1)

                ProgressView(value: progress)
                    .tint(item.hasIssue ? .orange : .accentColor)
            }

            VStack(alignment: .trailing, spacing: 6) {
                Text(item.progressLabel)
                    .font(.title3.bold())
                    .monospacedDigit()

                if let remaining = item.remainingLabel {
                    Text(remaining)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 240, alignment: .trailing)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var details: String {
        [item.quality.quality.label, formatBytes(item.size)].joined(separator: " · ")
    }

    private var statusIcon: String {
        switch item.status {
        case "downloading": "arrow.down.circle"
        case "paused": "pause.circle"
        case "queued", "delay": "clock"
        default: "checkmark.circle"
        }
    }

    private var progress: Double {
        guard item.size > 0 else { return 1 }
        let remaining = item.sizeleft ?? item.size

        return Double(max(0, min(1, (item.size - remaining) / item.size)))
    }
}

private extension QueueItem {
    // queue item ids are only unique within a single instance
    var rowId: String {
        "\(instanceId?.uuidString ?? ""):\(id)"
    }
}
