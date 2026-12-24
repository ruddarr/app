import SwiftUI

/// Result of an action, a failure shows as a warning.
struct TVStatus: Equatable {
    let text: String
    var isError = false

    init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }

    static func error(_ text: String?) -> TVStatus? {
        text.map { TVStatus($0, isError: true) }
    }

    static func monitored(_ isMonitored: Bool) -> TVStatus {
        TVStatus(isMonitored ? String(localized: "Monitored") : String(localized: "Unmonitored"))
    }
}

extension LocalizedError {
    var errorDescriptionFallback: String {
        errorDescription ?? String(localized: "Something Went Wrong")
    }
}

/// A warning: the orange icon is the signal, the text stays legible on light sheets too.
struct TVWarningLabel: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }
}

struct TVStatusMessage: View {
    let status: TVStatus?
    /// Shows a spinner while an action waits or runs, so the press visibly registered.
    var isWorking = false
    var lineLimit = 2

    private var message: String? { status?.text }

    var body: some View {
        label
            .font(.callout)
            .lineLimit(lineLimit)
            .opacity(message == nil || isWorking ? 0 : 1)
            .accessibilityHidden(message == nil || isWorking)
            .overlay(alignment: .leading) {
                if isWorking {
                    ProgressView()
                        .tint(.primary)
                        .accessibilityLabel(Text("Loading..."))
                }
            }
            .animation(.default, value: message)
            .animation(.default, value: isWorking)
            .onChange(of: message) {
                if let message { AccessibilityNotification.Announcement(message).post() }
            }
    }

    @ViewBuilder
    private var label: some View {
        if let status, status.isError {
            TVWarningLabel(text: status.text)
                .foregroundStyle(.primary)
        } else {
            // the result of a press, it must read at a distance over artwork too
            Text(message ?? " ")
                .foregroundStyle(.primary)
        }
    }
}

/// Runs an action of a page once the requests in flight are done, like a background refresh,
/// so a press is never dropped; presses while the action runs are ignored.
@MainActor
func tvPerform(_ isActing: Binding<Bool>, after isBusy: @autoclosure () -> Bool, _ action: () async -> Void) async {
    guard !isActing.wrappedValue else { return }

    isActing.wrappedValue = true
    defer { isActing.wrappedValue = false }

    while isBusy(), !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(50))
    }

    guard !Task.isCancelled else { return }

    await action()
}
