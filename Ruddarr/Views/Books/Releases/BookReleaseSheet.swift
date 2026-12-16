import SwiftUI

struct BookReleaseSheet: View {
    var release: BookRelease
    var book: Book

    @Environment(ChaptarrInstance.self) private var instance

    @Environment(\.dismiss) private var dismiss
    @Environment(\.deviceType) private var deviceType
    @Environment(\.inCalendarSheet) private var inCalendarSheet

    @State private var showGrabConfirmation: Bool = false

    var body: some View {
        NavigationStack {
            content
            .toolbar {
                ToolbarItem(placement: .destructiveAction) {
                    Button("Close", systemImage: "xmark") {
                        dismiss()
                    }
                    .hideIconOnMac()
                    .tint(.primary)
                }
            }
            .horizontalToolbarOnly()
            .sensoryAlert(
                isPresented: instance.books.errorBinding,
                error: instance.books.error
            ) { _ in
                Button("OK") { instance.books.error = nil }
            } message: { error in
                Text(error.recoverySuggestionFallback)
            }
            .alert(
                "Grab Release",
                isPresented: $showGrabConfirmation
            ) {
                Button("Grab Release") { Task { await downloadRelease(force: true) } }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("The release for this book could not be determined and it may not import automatically. Do you want to grab \"\(release.title)\"?")
            }.untintedAlerts()
        }
        .displayToasts()
    }

    var content: some View {
        ScrollView {
            VStack(alignment: .leading) {
                header
                    .padding(.bottom)

                if !release.rejections.isEmpty {
                    rejectionReasons
                        .padding(.bottom)
                }

                actions
                    .padding(.bottom)

                details
            }
            .scenePadding(.horizontal)
            .padding(.top, deviceType == .mac ? 24 : 0)
        }
    }

    var header: some View {
        VStack(alignment: .leading) {
            Text(release.title.breakable())
                .font(.title2.bold())
                .kerning(-0.5)
                .padding(.trailing, 56)

            HStack(spacing: 6) {
                Text(release.qualityLabel)
                Bullet()
                Text(formatBytes(release.size, verbose: true))
                Bullet()
                Text(release.ageLabel)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    var rejectionReasons: some View {
        VStack(alignment: .leading) {
            Label("Release Rejected", systemImage: "exclamationmark.triangle.fill")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.vertical, 7)
                .font(.footnote)
                .fontWeight(.semibold)
                .textCase(.uppercase)
                .background(.yellow)
                .foregroundStyle(.black)

            ForEach(release.rejections, id: \.self) { rejection in
                Text(rejection)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.subheadline)
            .fontWeight(.medium)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .background(.card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    var actions: some View {
        HStack(spacing: 20) {
            if let url = URL(string: release.infoUrl ?? "") {
                Link(destination: url) {
                    let label: LocalizedStringKey = deviceType == .phone ? "Website" : "Open Website"

                    ButtonLabel(text: label, icon: "arrow.up.right.square")
                }
                .actionButton()
                .actionButtonWidth()
            } else {
                ActionButtonSpacer()
            }

            Button {
                if release.downloadAllowed {
                    Task { await downloadRelease() }
                } else {
                    showGrabConfirmation = true
                }
            } label: {
                let label: String = deviceType == .phone
                    ? String(localized: "Download", comment: "Short version of Download Release")
                    : String(localized: "Download Release")

                ButtonLabel(text: label, icon: "arrow.down.circle", isLoading: instance.books.isWorking)
            }
            .actionButton()
            .actionButtonWidth()
            .allowsHitTesting(!instance.books.isWorking)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: deviceType == .phone ? .center : .leading)
    }

    var details: some View {
        Section {
            VStack(spacing: 6) {
                if let narrator = release.narrator, !narrator.isEmpty {
                    row(String(localized: "Narrator", comment: "The narrator of an audiobook"), value: narrator)
                    Divider()
                }

                row(String(localized: "Indexer"), value: release.indexerLabel)

                if release.isTorrent {
                    Divider()
                    row(String(localized: "Peers"), value: "S: %i  L: %i".placeholders(
                        release.seeders ?? 0,
                        release.leechers ?? 0
                    ))
                }
            }
            .padding(.bottom)
        } header: {
            Text("Information")
                .font(.title2.bold())
        }
    }

    func row(_ label: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
        }
        .font(.subheadline)
        .padding(.vertical, 4)
    }

    func downloadRelease(force: Bool = false) async {
        guard await instance.books.download(
            guid: release.guid,
            indexerId: release.indexerId,
            bookId: force ? book.id : nil
        ) else {
            return
        }

        dismiss()

        if let inCalendarSheet {
            inCalendarSheet.pop()
        } else if !dependencies.router.booksPath.isEmpty {
            dependencies.router.booksPath.removeLast()
        }

        dependencies.toast.show(.downloadQueued)
    }
}
