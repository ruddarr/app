import SwiftUI
import CloudKit
import StoreKit
import Sentry

struct InstanceView: View {
    var instance: Instance

    init(instance: Instance) {
        self.instance = instance
        self._webhook = State(wrappedValue: InstanceWebhook(instance))
    }

    @State var webhook: InstanceWebhook

    @State var entitledToService: Bool = false
    @State var showSubscription: Bool = false

    @State var notificationsAllowed: Bool = false
    @State var instanceNotifications: Bool = false

    @State var cloudKitStatus: CKAccountStatus = .couldNotDetermine
    @State var cloudKitUserId: CKRecord.ID?

    @State var version: String?
    @State var libraryState: MetadataState<InstanceStats> = .idle
    @State var libraryRefreshing: Bool = false
    @State var diskSpaceState: MetadataState<[InstanceDiskSpace]> = .idle
    @State var diskSpaceExpanded: Bool = false

    @State var webAccessState: MetadataState<URL> = .idle
    @State var networkToken: UUID?

    @Environment(AppSettings.self) var settings
    @Environment(RadarrInstance.self) var radarrInstance
    @Environment(SonarrInstance.self) var sonarrInstance
    @Environment(ChaptarrInstance.self) var chaptarrInstance
    @Environment(\.openURL) var openURL

    var body: some View {
        Form {
            instanceDetails

            if !instance.headers.isEmpty {
                instanceHeaders
            }

            if !diskSpaceUnavailable {
                diskSpaceSection
            }

            if instance.supportsNotifications {
                notifications
            }

            #if DEBUG
                Button {
                    Task { await Notifications.requestAuthorization() }
                } label: {
                    Text(verbatim: "Request Permissions")
                }
            #endif
        }
        .contentMargins(.bottom, 32, for: .scrollContent)
        .formStyle(.grouped)
        .toolbar {
            #if os(iOS)
                toolbarWebButton.preferVerticalToolbar()
                ToolbarSpacer(.fixed, placement: .primaryAction)
            #endif

            toolbarEditButton
        }
        .safeNavigationBarTitleDisplayMode(.inline)
        .task {
            await setup()
        }
        .task(id: networkToken) {
            guard networkToken != nil else { return }

            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }

            await checkWebAccess()
        }
        .onChange(of: instanceNotifications) {
            Task { await notificationsToggled() }
        }
        .onBecomeActive {
            await setup()
        }
        .onReceive(NotificationCenter.default.publisher(for: .networkChanged)) { _ in
            networkToken = UUID()
        }
        .sensoryAlert(
            isPresented: webhook.errorBinding,
            error: webhook.error
        ) { _ in
            Button("OK") { webhook.error = nil }
        } message: { error in
            Text(error.recoverySuggestionFallback)
        }
        .tint(nil)
        .subscriptionStatusTask(for: Subscription.group, action: handleSubscriptionStatusChange)
        .sheet(isPresented: $showSubscription) {
            RuddarrPlusSheet()
        }
    }

    func setup() async {
        async let summary: Void = loadSummary()
        async let webAccess: Void = checkWebAccess()

        if instance.supportsNotifications {
            await setAppNotificationsStatus()
            await setCloudKitAccountStatus()
            await setSubscriptionStatus()
            await initialWebhookSync()
        }

        await summary
        await webAccess
    }

    var instanceDetails: some View {
        Section {
            editRow {
                LabeledContent {
                    Text(instance.label)
                } label: {
                    Text("Label", comment: "Instance label/name")
                }
            }

            editRow {
                LabeledContent("Type", value: instance.type.rawValue)
            }

            editRow {
                LabeledContent("URL", value: instance.url)
            }

            editRow(advanced: instance.alternateURL.isEmpty) {
                LabeledContent("Alternate URL") {
                    if instance.alternateURL.isEmpty {
                        Text("Not Set").foregroundStyle(.secondary)
                    } else {
                        Text(instance.alternateURL)
                    }
                }
            }
        } footer: {
            metadataFooter
        }
    }

    func editRow<Content: View>(
        advanced: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .contentShape(Rectangle())
            .onTapGesture {
                dependencies.router.settingsPath.append(
                    SettingsView.Path.editInstance(instance.id, advanced: advanced)
                )
            }
    }

    var instanceHeaders: some View {
        Section(header: Text("Headers", comment: "HTTP Headers")) {
            ForEach(instance.headers) { header in
                LabeledContent(header.name) {
                    Text(header.value)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .frame(maxWidth: 92, alignment: .trailing)
                }
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            }
        }
    }

    var notifications: some View {
        Section {
            Toggle("Enable Notifications", isOn: $instanceNotifications)
                .tint(settings.theme.safeTint)
                .disabled(!notificationsAllowed || !cloudKitEnabled || !entitledToService || webhook.isSynchronizing)

            if instanceNotifications {
                Group {
                    if instance.type == .radarr {
                        radarrNotifications
                    }

                    if instance.type == .sonarr {
                        sonarrNotifications
                    }
                }
                .disabled(webhook.isSynchronizing)
                .tint(settings.theme.safeTint)
                .padding(.leading)
            }
        } header: {
            HStack(spacing: 4) {
                Text("Notifications")

                if webhook.isSynchronizing {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.secondary)
                }
            }
        } footer: {
            if !notificationsAllowed {
                enableNotifications
            } else if !cloudKitEnabled {
                enableCloudKit
            } else if !entitledToService {
                subscribeToService
            } else {
                disableNotifications
            }
        }
    }

    @ToolbarContentBuilder
    var toolbarWebButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                if case .loaded(let url) = webAccessState {
                    openURL(url, prefersInApp: true)
                }
            } label: {
                switch webAccessState {
                case .idle, .loading:
                    ProgressView()
                        .controlSize(.small)
                        .tint(.secondary)
                case .loaded, .failed:
                    Label("Open in \(instance.type.rawValue)", systemImage: "safari")
                }
            }
            .disabled(!webAccessState.isLoaded)
            .tint(.primary)
        }
    }

    func checkWebAccess() async {
        webAccessState = .loading

        let url = await instance.reachableWebURL()

        guard !Task.isCancelled else { return }

        if let url {
            webAccessState = .loaded(url)
        } else {
            webAccessState = .failed
        }
    }

    @ToolbarContentBuilder
    var toolbarEditButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            NavigationLink(value: SettingsView.Path.editInstance(instance.id)) {
                Label("Edit", systemImage: "pencil")
                    .hideIconOnMac()
            }
            .toolbarTextButtonOnMac()
            .tint(.primary)
        }
    }

    func handleSubscriptionStatusChange(
        taskState: EntitlementTaskState<[Product.SubscriptionInfo.Status]>
    ) async {
        switch taskState {
        case .success(let statuses):
            entitledToService = Subscription.containsEntitledState(statuses)
            showSubscription = false
        case .failure(let error):
            leaveBreadcrumb(.fatal, category: "subscription", message: "SubscriptionStatusTask failed", data: ["error": error])
            entitledToService = false
        case .loading: break
        @unknown default: break
        }
    }
}

#Preview {
    let settings = AppSettings()

    dependencies.router.selectedTab = .settings

    if let instance = settings.instances.first {
        dependencies.router.settingsPath.append(
            SettingsView.Path.viewInstance(instance.id)
        )
    }

    return ContentView()
        .withAppState()
}
