import SwiftUI

struct MediaDeleteSheet: View {
    var label: LocalizedStringKey
    var confirm: (_ addExclusion: Bool, _ deleteFiles: Bool) -> Void

    @State private var delete: Bool = false
    @State private var exclude: Bool = false
    @State private var isWorking: Bool = false

    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Add Exclusion", isOn: $exclude)
                        .tint(settings.theme.safeTint)
                } footer: {
                    Text("Prevent from being readded to library by lists.")
                }

                Section {
                    Toggle("Delete Files", isOn: $delete)
                        .tint(settings.theme.safeTint)
                } footer: {
                    Text("Permanently erase the folder and its contents.")
                }
            }
            .formStyle(.grouped)
            .toolbar {
                toolbarCloseButton
                toolbarDeleteButton
            }
            #if os(iOS)
                .padding(.top, -25)
            #endif
            .horizontalToolbarOnly()
        }
    }

    var toolbarCloseButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button {
                dismiss()
            } label: {
                Label("Cancel", systemImage: "xmark")
                    .hideIconOnMac()
            }
            .toolbarTextButtonOnMac()
            .tint(.primary)
        }
    }

    var toolbarDeleteButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button(role: .destructive) {
                isWorking = true
                confirm(exclude, delete)
            } label: {
                if isWorking {
                    ButtonProgressView(tint: .white)
                } else {
                    Label("Delete", systemImage: "trash")
                        .hideIconOnMac()
                }
            }
            .tint(.red)
            .buttonStyle(.glassProminent)
        }
    }
}

#Preview {
    Text("Preview")
        .sheet(isPresented: .constant(true)) {
            MediaDeleteSheet(label: "Delete Movie") { _, _ in
                //
            }
            .presentationDetents(
                dynamic: [.fraction(0.33)]
            )
            .presentationBackground(.sheetBackground)
        }
        .withAppState()
}
