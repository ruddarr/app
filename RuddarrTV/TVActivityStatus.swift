import SwiftUI

/// Follows an automatic search, which Radarr runs in the background without reporting back,
/// by watching the queue until a download of the movie shows up.
@MainActor
@Observable
final class TVSearchTracker {
    enum State {
        case searching
        case nothingFound

        var label: String {
            switch self {
            case .searching: String(localized: "Searching...")
            case .nothingFound: String(localized: "No Release Grabbed")
            }
        }

        var systemImage: String {
            switch self {
            case .searching: "magnifyingglass.circle.fill"
            case .nothingFound: "questionmark.circle.fill"
            }
        }

        var tint: Color {
            switch self {
            case .searching: .blue
            case .nothingFound: .orange
            }
        }
    }

    private(set) var startedAt: Date?
    private(set) var state: State?
    /// The file of the movie when the search started, unset when it had none.
    private(set) var fileId: MediaFile.ID?

    // indexers can be slow, after this long a search most likely found nothing suitable
    private let timeout: TimeInterval = 120

    func start(fileId: MediaFile.ID?) {
        self.fileId = fileId
        startedAt = .now
        state = .searching
        // the tag is the only feedback, VoiceOver users hear it too
        AccessibilityNotification.Announcement(State.searching.label).post()
    }

    func follow(isDone: () -> Bool, refresh: () async -> Void) async {
        // called again whenever the page reappears, a search that ended keeps its result
        guard let startedAt, state == .searching else { return }

        while true {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }

            // `Queue` polls the downloads on its own
            await refresh()

            if isDone() {
                state = nil
                return
            }

            if Date.now.timeIntervalSince(startedAt) > timeout {
                state = .nothingFound
                AccessibilityNotification.Announcement(State.nothingFound.label).post()
                return
            }
        }
    }
}

extension Queue {
    /// The most advanced download of a movie or series, if any.
    func download(of instanceId: Instance.ID, where matches: (QueueItem) -> Bool) -> QueueItem? {
        active
            .filter { $0.instanceId == instanceId && matches($0) }
            .max { $0.queueStatus < $1.queueStatus }
    }
}

/// Status of a download in the queue, with its progress and remaining time.
struct TVDownloadTag: View {
    let item: QueueItem

    var body: some View {
        TVTag(label: label, systemImage: systemImage, tint: tint)
    }

    private var label: String {
        let status = item.queueStatus

        // the precise state, like "Import Pending", rather than its group
        guard status == .downloading else {
            return item.tvStatusLabel
        }

        return [status.label, item.progressLabel, item.remainingLabel]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private var systemImage: String {
        switch item.queueStatus {
        case .downloading, .importPending: "arrow.down.circle.fill"
        case .importing: "arrow.down.to.line.circle.fill"
        case .paused: "pause.circle.fill"
        case .importBlocked, .failed, .warning: "exclamationmark.circle.fill"
        default: "clock.fill"
        }
    }

    private var tint: Color {
        switch item.queueStatus {
        case .importBlocked, .failed: .red
        case .warning, .paused: .orange
        default: .blue
        }
    }
}

extension QueueItem {
    /// `statusLabel`, except for completed downloads that failed or were ignored, which it reads as downloading.
    var tvStatusLabel: String {
        guard status == "completed" else { return statusLabel }

        return switch trackedDownloadState {
        case .failed: String(localized: "Failed", comment: "(Short) State of task in queue")
        case .ignored: String(localized: "Ignored", comment: "(Short) Title of history event")
        default: statusLabel
        }
    }
}
