import SwiftUI

struct TVSettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    var body: some View {
        NavigationStack {
            // tvOS settings layout: artwork on the leading half, the form on the trailing half
            HStack(spacing: 80) {
                about
                    .frame(maxWidth: .infinity)

                form
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, TVLayout.horizontalMargin)
        }
        .onChange(of: settings.radarrInstanceId) {
            if let instance = settings.radarrInstance, instance.id != radarrInstance.id {
                radarrInstance.switchTo(instance)
            }
        }
        .onChange(of: settings.sonarrInstanceId) {
            if let instance = settings.sonarrInstance, instance.id != sonarrInstance.id {
                sonarrInstance.switchTo(instance)
            }
        }
    }

    private var about: some View {
        VStack(spacing: 32) {
            Image("AppIconPreviewDefault")
                .resizable()
                .scaledToFit()
                .frame(width: 360, height: 360)
                .clipShape(.rect(cornerRadius: 72))
                .shadow(color: .black.opacity(0.35), radius: 30, y: 16)

            Text(Ruddarr.name)
                .font(.title2.bold())
        }
    }

    private var form: some View {
        @Bindable var settings = settings

        return Form {
            Section {
                if !settings.radarrInstances.isEmpty {
                    instancePicker("Radarr", systemImage: "film", selection: $settings.radarrInstanceId, instances: settings.radarrInstances)
                }

                if !settings.sonarrInstances.isEmpty {
                    instancePicker("Sonarr", systemImage: "tv", selection: $settings.sonarrInstanceId, instances: settings.sonarrInstances)
                }
            } header: {
                Text("Instances")
            } footer: {
                Text("Instances are added on your iPhone, iPad or Mac and synced through iCloud.")
            }

            Section {
                LabeledContent("Version", value: version)
            } header: {
                Text("About")
            }
        }
    }

    // a menu over the form, like the pickers of the add and edit forms:
    // the list a form picker pushes stays empty, and Menu then leaves the app
    private func instancePicker(
        _ title: String,
        systemImage: String,
        selection: Binding<Instance.ID?>,
        instances: [Instance]
    ) -> some View {
        Menu {
            Picker(selection: selection) {
                ForEach(instances) { instance in
                    Text(instance.label).tag(Optional(instance.id))
                }
            } label: {
                Text(verbatim: title)
            }
            .pickerStyle(.inline)
        } label: {
            LabeledContent {
                Text(instances.first { $0.id == selection.wrappedValue }?.label ?? "")
            } label: {
                Label { Text(verbatim: title) } icon: { Image(systemName: systemImage) }
            }
        }
        .foregroundStyle(TVControlLabelStyle())
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"

        return "\(version) (\(build))"
    }
}
