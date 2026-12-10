import SwiftUI

struct MediaFileSheet: View {
    var file: MediaFile
    var runtime: Int

    @Environment(\.dismiss) private var dismiss
    @Environment(\.deviceType) private var deviceType
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    generalMetadata
                    videoMetadata
                    audioMetadata
                    textMetadata

                    Spacer().frame(height: 42)
                }
                .padding(.top, deviceType == .mac ? 24 : (reduceTransparency ? 0 : -52))
                .scenePadding(.horizontal)
            }
            #if os(macOS)
                .padding(.bottom)
            #endif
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
            .ignoresSafeArea(edges: .bottom)
        }
    }

    @ViewBuilder
    var generalMetadata: some View {
        Section {
            VStack(spacing: 6) {
                row(
                    String(localized: "Added"),
                    file.dateAdded.formatted(date: .long, time: .shortened)
                )
                Divider()
                row(
                    String(localized: "File Size"),
                    file.sizeLabel
                )
                Divider()
                row(
                    String(localized: "Score", comment: "Custom score of media file"),
                    file.scoreLabel
                )

                if let formats = file.customFormatsList {
                    Divider()
                    row(
                        String(localized: "Custom Formats", comment: "Custom formats of media file"),
                        formats.formattedList()
                    )
                }
            }
        } header: {
            headline("Information")
                .padding(.bottom, 4)
        }
    }

    @ViewBuilder
    var videoMetadata: some View {
        // swiftlint:disable closure_body_length
        if let media = file.mediaInfo {
            Section {
                VStack(spacing: 6) {
                    row(
                        String(localized: "Runtime", comment: "Video runtime"),
                        media.runTime ?? "--"
                    )
                    Divider()
                    row(
                        String(localized: "Resolution", comment: "Video file resolution"),
                        media.resolution?.replacingOccurrences(of: "x", with: "×") ?? "--"
                    )
                    Divider()
                    row(
                        String(localized: "Codec"),
                        media.videoCodecLabel ?? "--"
                    )
                    Divider()

                    if let dynamicRange = media.videoDynamicRangeLabel {
                        row(
                            String(localized: "Dynamic Range", comment: "Video file dynamic range"),
                            dynamicRange
                        )
                        Divider()
                    }

                    row(
                        String(localized: "Bitrate"),
                        file.videoBitrateLabel(runtime) ?? "--"
                    )
                    Divider()
                    row(
                        String(localized: "Framerate", comment: "Video frame rate"),
                        "\(media.videoFps.formatted(.decimal(0))) fps"
                    )
                    Divider()
                    row(
                        String(localized: "Color Depth", comment: "Video color depth"),
                        "\(media.videoBitDepth) bit"
                    )
                    Divider()
                    row(
                        String(localized: "Scan Type", comment: "Video scan Type"),
                        media.scanType ?? "--"
                    )
                }
            } header: {
                headline("Video")
                    .padding(.bottom, 4)
            }
        }
        // swiftlint:enable closure_body_length
    }

    @ViewBuilder
    var audioMetadata: some View {
        if let streams = file.mediaInfo?.audioStreams, !streams.isEmpty {
            Section {
                tracks(streams.map { stream in
                    let title = streams.count { $0.language == stream.language } > 1 ? stream.displayTitle : nil

                    return (stream.label, title, stream.codec ?? "--", stream.detail)
                })
            } header: {
                headline("Audio")
                    .padding(.bottom, 4)
            }
        } else if let media = file.mediaInfo {
            Section {
                VStack(spacing: 6) {
                    row(
                        String(localized: "Codec", comment: "Audio/video codec"),
                        media.audioCodec ?? "--"
                    )
                    Divider()
                    row(
                        String(localized: "Channels", comment: "Audio channel count"),
                        media.audioChannels.map { "\($0)" } ?? "--"
                    )
                    Divider()
                    row(
                        String(localized: "Bitrate", comment: "Audio/video bitrate"),
                        media.audioBitrate.flatMap { formatBitrate($0) } ?? "--"
                    )
                    Divider()
                    row(
                        String(localized: "Streams", comment: "Audio stream count"),
                        media.audioStreamCount.map { "\($0)" } ?? "--"
                    )
                    Divider()

                    if let codes = media.audioLanguageCodes {
                        row(
                            String(localized: "Languages"),
                            codes.count <= 3 ? languagesList(codes) : ""
                        )

                        if codes.count > 3 {
                            Text(languagesList(codes))
                                .foregroundStyle(.primary)
                                .font(.subheadline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        row(
                            String(localized: "Languages"),
                            "--"
                        )
                    }
                }
            } header: {
                headline("Audio")
                    .padding(.bottom, 4)
            }
        }
    }

    @ViewBuilder
    var textMetadata: some View {
        if let media = file.mediaInfo, let streams = media.subtitleStreams, !streams.isEmpty {
            Section {
                tracks(streams.map { ($0.label, nil, $0.detail, nil) })
            } header: {
                headline("Subtitles")
                    .padding(.bottom, 4)
            }
        } else if let media = file.mediaInfo, let codes = media.subtitleCodes {
            Section {
                VStack(spacing: 6) {
                    row(
                        String(localized: "Languages", comment: "Metadata row label"),
                        codes.count <= 3 ? languagesList(codes) : ""
                    )

                    if codes.count > 3 {
                        Text(languagesList(codes))
                            .foregroundStyle(.primary)
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } header: {
                headline("Subtitles")
                    .padding(.bottom, 4)
            }
        }
    }

    func tracks(_ tracks: [(label: String, title: String?, value: String, detail: String?)]) -> some View {
        VStack(spacing: 6) {
            ForEach(Array(tracks.enumerated()), id: \.offset) { index, track in
                if index > 0 {
                    Divider()
                }

                row(track.label, track.value, title: track.title, detail: track.detail)
            }
        }
    }

    func headline(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.title2.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top)
    }

    func row(_ label: String, _ value: String, title: String? = nil, detail: String? = nil) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)

                if let title {
                    Text(title)
                        .font(.caption)
                }
            }
            .foregroundStyle(.secondary)

            Spacer()
            Spacer()
            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                    .foregroundStyle(.primary)

                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .font(.subheadline)
        .padding(.vertical, 4)
    }
}

#Preview {
    @Previewable @State var show: Bool = false

    let movies: [Movie] = PreviewData.load(name: "movies")
    let movie = movies.first(where: { $0.id == 235 }) ?? movies[0]

    Button {
        show.toggle()
    } label: {
        Text(verbatim: "Hello")
    }
    .sheet(isPresented: $show) {
        MediaFileSheet(file: movie.movieFile!, runtime: 42)
            .presentationDetents([.fraction(0.8)])
            .presentationBackground(.sheetBackground)
    }
}
