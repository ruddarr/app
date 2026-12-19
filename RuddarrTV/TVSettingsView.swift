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
                    Picker(selection: $settings.radarrInstanceId) {
                        ForEach(settings.radarrInstances) { instance in
                            Text(instance.label).tag(Optional(instance.id))
                        }
                    } label: {
                        Label { Text(verbatim: "Radarr") } icon: { Image(systemName: "film") }
                    }
                }

                if !settings.sonarrInstances.isEmpty {
                    Picker(selection: $settings.sonarrInstanceId) {
                        ForEach(settings.sonarrInstances) { instance in
                            Text(instance.label).tag(Optional(instance.id))
                        }
                    } label: {
                        Label { Text(verbatim: "Sonarr") } icon: { Image(systemName: "tv") }
                    }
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

    private var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"

        return "\(version) (\(build))"
    }
}
