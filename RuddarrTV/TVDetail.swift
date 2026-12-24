import SwiftUI

extension FocusedValues {
    // set while the focus is inside a detail page header
    @Entry var tvDetailHeaderFocused: Bool?
    // set while the focus is inside the content below a detail page header
    @Entry var tvDetailContentFocused: Bool?
}

/// Detail page scaffold: a full-bleed backdrop, a hero header filling the first screen and optional content below it.
struct TVDetailPage<Header: View, Content: View>: View {
    let backdrop: String?
    var heroHeight: CGFloat = 1
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content

    @State private var position = ScrollPosition(edge: .top)
    @State private var scrollOffset: CGFloat = 0
    @FocusedValue(\.tvDetailHeaderFocused) private var headerFocused
    @FocusedValue(\.tvDetailContentFocused) private var contentFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TVLayout.sectionSpacing) {
                header
                    .focusedValue(\.tvDetailHeaderFocused, true)
                    .frame(maxWidth: .infinity, alignment: .bottomLeading)
                    .containerRelativeFrame(.vertical, alignment: .bottomLeading) { length, _ in
                        length * heroHeight
                    }

                content
                    .focusedValue(\.tvDetailContentFocused, true)
            }
            .padding(.horizontal, TVLayout.horizontalMargin)
        }
        .scrollPosition($position)
        .scrollClipDisabled()
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, offset in
            scrollOffset = offset
        }
        .background {
            // dim the artwork as the content below the hero scrolls over it
            TVBackdrop(url: backdrop)
                .overlay(Color.black.opacity(min(0.65, max(0, scrollOffset) / 700)))
                .ignoresSafeArea()
        }
        .onChange(of: headerFocused) {
            // keep the title visible when the focus moves back up into the header
            if headerFocused == true {
                withAnimation(reduceMotion ? nil : .smooth) { position.scrollTo(edge: .top) }
            }
        }
        .onChange(of: contentFocused) {
            // the content below fits on screen: it scrolls in once, rather than a step for each of its rows
            if contentFocused == true {
                withAnimation(reduceMotion ? nil : .smooth) { position.scrollTo(edge: .bottom) }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        // text and controls sit on darkened artwork, they must stay light in the light appearance too
        .environment(\.colorScheme, .dark)
    }
}

extension TVDetailPage where Content == EmptyView {
    init(backdrop: String?, @ViewBuilder header: () -> Header) {
        self.init(backdrop: backdrop, header: header, content: { EmptyView() })
    }
}

/// Actions of a detail page header, to return to the last one used.
enum TVDetailAction: Hashable {
    case search
    case interactiveSearch
    case monitor
    case more
}

extension View {
    /// Makes the actions of a detail page header a row of its own: moving into it, down from the overview
    /// or up from the content below, returns to the last focused action rather than the nearest one.
    func tvDetailActions(_ focus: FocusState<TVDetailAction?>.Binding, last: TVDetailAction) -> some View {
        focusSection()
            .defaultFocus(focus, last, priority: .userInitiated)
    }
}

/// Hero header shared by movies and series: title, metadata, tags, overview, actions and an information column.
struct TVDetailHeader<Tags: View, Actions: View>: View {
    let title: String
    let metadata: [String]
    let certification: String?
    let overview: String?
    let information: [TVInformationItem]
    /// Result of the last action, shown below the actions.
    var message: TVStatus?
    var isWorking = false
    @ViewBuilder let tags: Tags
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(alignment: .bottom, spacing: 80) {
            VStack(alignment: .leading, spacing: 28) {
                Text(title)
                    .font(.largeTitle.bold())
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .shadow(color: .black.opacity(0.4), radius: 12)

                HStack(spacing: 18) {
                    Text(metadata.filter { !$0.isEmpty }.joined(separator: " · "))
                        .lineLimit(1)

                    if let certification, !certification.isEmpty, certification != "0" {
                        TVCertification(label: certification)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)

                HStack(spacing: 16) {
                    tags
                }

                if let overview, !overview.isEmpty {
                    TVOverviewButton(title: title, overview: overview)
                        .padding(.top, 8)
                }

                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 32) {
                        actions
                    }
                    .foregroundStyle(TVControlLabelStyle())

                    TVStatusMessage(status: message, isWorking: isWorking)
                }
                .padding(.top, 12)
            }
            .frame(maxWidth: 1_060, alignment: .leading)

            Spacer(minLength: 0)

            TVInformationList(items: information)
                .frame(width: 400, alignment: .leading)
        }
    }
}

struct TVInformationItem: Identifiable {
    var id: String { label }

    let label: String
    let value: String?

    init(_ label: String, _ value: String?) {
        self.label = label
        self.value = value
    }
}

struct TVInformationList: View {
    let items: [TVInformationItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(items.filter { !($0.value ?? "").isEmpty }) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.label)
                        .font(.caption2.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)

                    Text(item.value ?? "")
                        .font(.caption)
                        .lineLimit(2)
                }
            }
        }
    }
}

/// Truncated overview that can be focused and pressed to read the full text.
struct TVOverviewButton: View {
    let title: String
    let overview: String

    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(overview)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)

                Text("More")
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(TVHighlightButtonStyle())
        .sheet(isPresented: $isPresented) {
            TVTextSheet(title: title, text: overview)
        }
    }
}

struct TVTextSheet: View {
    let title: String
    var subtitle: String?
    let text: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.title2.bold())

                    if let subtitle {
                        Text(subtitle)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                // focusable so long texts can be scrolled with the remote, with a visible focus
                Text(text)
                    .font(.body)
                    .lineSpacing(6)
                    .tvHighlight()
                    .focusable(!text.isEmpty)
            }
            // a fixed width, so the sheet is sized for the wrapped text rather than a single line
            .frame(width: 1_200, alignment: .leading)
            .padding(60)
        }
    }
}

/// Subtle focus treatment for text content: a soft platter that appears and grows on focus.
struct TVHighlightButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tvHighlight(isPressed: configuration.isPressed)
    }
}

private struct TVHighlight: ViewModifier {
    let isPressed: Bool

    // the focus of the button or focusable view around this one
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View {
        content
            .padding(24)
            .background(.primary.opacity(isFocused ? 0.2 : 0), in: .rect(cornerRadius: 20))
            .shadow(color: .black.opacity(isFocused ? 0.3 : 0), radius: 16, y: 8)
            .padding(-24)
            .scaleEffect(isFocused ? (isPressed ? 1 : 1.03) : 1)
            .animation(.smooth(duration: 0.2), value: isFocused)
            .animation(.smooth(duration: 0.1), value: isPressed)
    }
}

extension View {
    /// The focus treatment of `TVHighlightButtonStyle`, for text made focusable to be read or scrolled.
    /// Apply it inside `.focusable()`, which provides the focus.
    func tvHighlight(isPressed: Bool = false) -> some View {
        modifier(TVHighlight(isPressed: isPressed))
    }
}
