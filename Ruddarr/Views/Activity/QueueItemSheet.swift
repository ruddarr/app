import SwiftUI
import Combine

struct QueueItemSheet: View {
    var item: QueueItem

    @Environment(AppSettings.self) private var settings

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.deviceType) private var deviceType
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var downloadProgress: Float = 0

    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading) {
                    header

                    if item.remainingLabel != nil {
                        progress
                            .padding(.top)
                    }

                    actions
                        .padding(.vertical)

                    if let error = item.errorMessage, !error.isEmpty {
                        LabeledGroupBox {
                            Text(error)
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        .padding(.bottom)
                    } else if !item.messages.isEmpty {
                        LabeledGroupBox {
                            statusMessages
                        }.padding(.bottom)
                    }

                    details
                }
                .scenePadding(.horizontal)
                .padding(.top, deviceType == .mac ? 24 : (reduceTransparency ? 0 : -45))
            }
            .toolbar {
                ToolbarItem(placement: .destructiveAction) {
                    Button("Close", systemImage: "xmark") {
                        dismiss()
                    }
                    .hideIconOnMac()
                    .toolbarTextButtonOnMac()
                    .tint(.primary)
                }
            }
            .horizontalToolbarOnly()
        }
    }

    @ViewBuilder
    var header: some View {
        Text(item.extendedStatusLabel)
            .foregroundStyle(settings.theme.tint)
            .font(.caption)
            .fontWeight(.semibold)
            .textCase(.uppercase)
            .tracking(1.1)

        Text(item.title?.breakable() ?? "Unknown")
            .font(.title3.bold())
            .kerning(-0.5)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.trailing, 56)

        HStack(spacing: 6) {
            Text(item.quality.quality.label)
            Bullet()
            Text(formatBytes(item.size, verbose: true))
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)

        CustomFormats(tags)
    }

    var statusMessages: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(item.messages, id: \.self) { status in
                VStack(alignment: .leading) {
                    Text(status.title ?? "")
                        .font(.subheadline)
                        .fontWeight(.medium)

                    ForEach(status.messages, id: \.self) { message in
                        Text(message)
                            .font(.footnote.italic())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var progress: some View {
        ProgressView(value: downloadProgress, total: item.size) {
            HStack {
                Text(item.progressLabel)
                    .animation(.default, value: item.progressLabel)

                Spacer()

                Text(item.remainingLabel ?? "")
                    .animation(.default, value: item.remainingLabel)
            }
            .font(.subheadline)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .onAppear {
            downloadProgress = item.size - (item.sizeleft ?? item.size)
        }
        .onReceive(timer) { _ in
            withAnimation {
                downloadProgress = item.size - (item.sizeleft ?? item.size)
            }
        }
    }

    var details: some View {
        Section {
            VStack(spacing: 6) {
                row("Language", item.languagesLabel)

                if let indexer = item.indexer {
                    Divider()
                    row("Indexer", formatIndexer(indexer))
                }

                Divider()
                row("Protocol", item.type.label)

                if let client = item.downloadClient {
                    Divider()
                    row("Client", client)
                }

                if let date = item.added {
                    Divider()
                    row("Added", date.formatted(date: .long, time: .shortened))
                }
            }
            .padding(.bottom)
        } header: {
            Text("Information")
                .font(.title2.bold())
        }
    }

    var actions: some View {
        HStack(spacing: 12) {
            primaryButton
            secondaryButtons
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 450, alignment: .leading)
    }

    @ViewBuilder
    var primaryButton: some View {
        if item.needsManualImport {
            manualImportButton
        } else {
            removeButton(wide: true)
        }
    }

    @ViewBuilder
    var secondaryButtons: some View {
        if item.needsManualImport {
            removeButton(wide: false)
        }

        if let deeplink = item.deeplink {
            openButton(deeplink)
        }

        if !item.needsManualImport {
            if item.isSABnzbd && sableInstalled() {
                sableLink
            } else if item.isDownloadStation && dsloadInstalled() {
                dsloadLink
            }
        }
    }

    @ViewBuilder
    func removeButton(wide: Bool) -> some View {
        let button = NavigationLink {
            TaskRemovalView(item: item, onRemove: { dismiss() })
                .environment(settings)
        } label: {
            if wide {
                let label: String = deviceType == .phone
                    ? String(localized: "Remove", comment: "(Short) Removing a queue task")
                    : String(localized: "Remove Task")

                pillLabel(label, "trash")
            } else {
                ButtonLabel(icon: "trash")
            }
        }
        .accessibilityLabel(Text("Remove Task"))

        if wide {
            button.actionButton()
        } else {
            button.circularActionButton()
        }
    }

    var manualImportButton: some View {
        NavigationLink {
            TaskImportView(item: item, onRemove: { dismiss() })
                .environment(settings)
        } label: {
            let label: String = deviceType == .phone
                ? String(localized: "Import", comment: "(Short) Importing a queue task")
                : String(localized: "Manual Import")

            pillLabel(label, "arrow.down.to.line", prominent: true)
        }
        .prominentActionButton(settings.theme.tint)
    }

    func openButton(_ deeplink: URL) -> some View {
        Button {
            try? QuickActions.Deeplink(url: deeplink)()
            dismiss()
        } label: {
            ButtonLabel(icon: "arrow.up.forward")
        }
        .accessibilityLabel(Text("Open"))
        .circularActionButton()
    }

    func pillLabel(_ text: String, _ icon: String, prominent: Bool = false) -> some View {
        ButtonLabel(text: text, icon: icon, prominent: prominent)
            .fixedSize(horizontal: true, vertical: false)
    }

    var tags: [String] {
        var tags: [String] = []

        if let score = item.scoreLabel {
            tags.append(score)
        }

        if let formats = item.customFormats, !formats.isEmpty {
            tags.append(contentsOf: formats.map { $0.label })
        }

        return tags
    }

    func row(_ label: LocalizedStringKey, _ value: String) -> some View {
        row(label, Text(value).foregroundStyle(.primary))
    }

    func row<V: View>(_ label: LocalizedStringKey, _ value: V) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .foregroundStyle(.secondary)

            Spacer()
            Spacer()
            Spacer()

            value
                .multilineTextAlignment(.trailing)
        }
        .font(.callout)
        .padding(.vertical, 4)
    }

    func sableInstalled() -> Bool {
        #if os(macOS)
            return false
        #else
            return UIApplication.shared.canOpenURL(URL(string: "sable://open")!)
        #endif
    }

    func dsloadInstalled() -> Bool {
        #if os(macOS)
            return false
        #else
            return UIApplication.shared.canOpenURL(URL(string: "dsdownload://")!)
        #endif
    }

    var sableLink: some View {
        Link(destination: URL(string: "sable://open")!) {
            ButtonLabel(icon: "arrow.down.app")
        }
        .circularActionButton()
        .accessibilityLabel(Text("Open \("Sable")", comment: "Open (app name)"))
    }

    var dsloadLink: some View {
        Link(destination: URL(string: "dsdownload://")!) {
            ButtonLabel(icon: "arrow.down.app")
        }
        .circularActionButton()
        .accessibilityLabel(Text("Open \("DSLoad")", comment: "Open (app name)"))
    }
}

#Preview {
    let items: QueueItems = PreviewData.loadObject(name: "series-queue")
    var item: QueueItem = items.records[2]
    item.stamp(UUID())

    return QueueItemSheet(item: item)
        .withAppState()
}

#Preview("Downloading") {
    let items: QueueItems = PreviewData.loadObject(name: "movie-queue")
    var item: QueueItem = items.records[0]

    item.estimatedCompletionTime = Date.now.addingTimeInterval(90)
    item.stamp(UUID())

    return QueueItemSheet(item: item)
        .withAppState()
}

#Preview("Waiting + Error") {
    let items: QueueItems = PreviewData.loadObject(name: "movie-queue")
    var item = items.records[1]
    item.stamp(UUID())

    return QueueItemSheet(item: item)
        .withAppState()
}

#Preview("Pending + Short") {
    let items: QueueItems = PreviewData.loadObject(name: "movie-queue")
    var item = items.records[2]
    item.stamp(UUID())

    return QueueItemSheet(item: item)
        .withAppState()
}
