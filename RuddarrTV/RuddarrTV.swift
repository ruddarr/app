import SwiftUI

@main
struct Ruddarr: App {
    nonisolated static let name: String = "Ruddarr"
    nonisolated static let group = TopShelfSnapshot.group

    init() {
        // instances sync through the iCloud key-value store, the app has no CloudKit entitlement
        dependencies.cloudkit = .mock

        Migrations.run()
        startSentry()
        InstancesStore.shared.start()

        #if DEBUG
            // `-mock` loads preview data, since debug builds don't sync instances through iCloud
            if ProcessInfo.processInfo.arguments.contains("-mock") {
                dependencies.api = .mock

                // dummy ids start with zeros, which `configuredInstances` ignores
                var radarr = Instance.radarrDummy
                radarr.id = UUID(uuidString: "D0D0D0D0-3000-0000-0000-000000000000")!
                var sonarr = Instance.sonarrDummy
                sonarr.id = UUID(uuidString: "D0D0D0D0-4000-0000-0000-000000000000")!

                AppSettings.shared.instances = [radarr, sonarr]
            }
        #endif

        Task {
            await NetworkMonitor.shared.start()
        }
    }

    var body: some Scene {
        WindowGroup {
            TVContentView()
                .withAppState()
        }
    }
}
