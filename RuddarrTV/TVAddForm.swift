import SwiftUI

/// Full screen form to add a movie or series: the poster on the left and the options on the right, like tvOS settings.
struct TVAddForm<Fields: View>: View {
    let title: String
    let subtitle: String
    let poster: String?
    let backdrop: String?
    let actionTitle: String
    let isWorking: Bool
    let disabled: Bool
    let action: () -> Void
    @ViewBuilder let fields: Fields

    var body: some View {
        HStack(alignment: .center, spacing: 120) {
            VStack(spacing: 32) {
                TVPoster(url: poster, title: title)
                    .frame(width: 460)
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 16)

                VStack(spacing: 6) {
                    Text(title)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 560)

            // pickers push their options inside this column, like in tvOS settings
            NavigationStack {
                Form {
                    Section {
                        fields
                    }

                    Section {
                        Button(action: action) {
                            HStack {
                                Spacer()

                                if isWorking {
                                    ProgressView()
                                } else {
                                    Text(actionTitle)
                                        .fontWeight(.semibold)
                                }

                                Spacer()
                            }
                        }
                        .disabled(isWorking || disabled)
                    }
                }
            }
            .frame(width: 1_000)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            TVArtwork(url: backdrop ?? poster)
                .blur(radius: 60)
                .overlay(Color.black.opacity(0.6))
                .ignoresSafeArea()
        }
    }
}
