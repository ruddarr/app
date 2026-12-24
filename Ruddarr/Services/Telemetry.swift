import Foundation
import CloudKit
#if !os(tvOS)
    import TelemetryDeck
#endif
@preconcurrency import Sentry

enum Metric: String {
    case ping

    case movieAdded
    case seriesAdded

    case movieDownloaded
    case seasonDownloaded
    case episodeDownloaded

    case movieSearchDispatched
    case seriesSearchDispatched
    case seasonSearchDispatched
    case episodeSearchDispatched
}

actor Telemetry {
    static func record(_ metric: Metric, attributes: [String: any Sentry.SentryAttributeValue] = [:]) {
        switch metric {
        case .movieDownloaded:
            SentrySDK.metrics.count("releaseDownloaded", value: 1, options: .init(attributes: ["type": "movie"]))
        case .seasonDownloaded:
            SentrySDK.metrics.count("releaseDownloaded", value: 1, options: .init(attributes: ["type": "season"]))
        case .episodeDownloaded:
            SentrySDK.metrics.count("releaseDownloaded", value: 1, options: .init(attributes: ["type": "episode"]))
        case .movieSearchDispatched:
            SentrySDK.metrics.count("automaticSearchDispatched", value: 1, options: .init(attributes: ["type": "movie"]))
        case .seriesSearchDispatched:
            SentrySDK.metrics.count("automaticSearchDispatched", value: 1, options: .init(attributes: ["type": "series"]))
        case .seasonSearchDispatched:
            SentrySDK.metrics.count("automaticSearchDispatched", value: 1, options: .init(attributes: ["type": "season"]))
        case .episodeSearchDispatched:
            SentrySDK.metrics.count("automaticSearchDispatched", value: 1, options: .init(attributes: ["type": "episode"]))
        default:
            SentrySDK.metrics.count(metric.rawValue, value: 1, options: .init(attributes: attributes))
        }
    }

#if !os(tvOS)
    static func maybePing(with settings: AppSettings) {
        let hoursSincePing = Occurrence.hoursSince("telemetryUploaded")

        #if DEBUG
        // hoursSincePing = 24
        #endif

        guard hoursSincePing > 12 else {
            leaveBreadcrumb(.info, category: "telemetry", message: "Too early", data: ["hours": hoursSincePing])

            return
        }

        Task(priority: .background) {
            guard dependencies.cloudkit == .live else {
                leaveBreadcrumb(.info, category: "telemetry", message: "Skipping ping (CloudKit mock)")
                return
            }

            let accountStatus = try? await CKContainer.default().accountStatus()

            let payload: [String: String] = await [
                "icon": settings.icon.rawValue,
                "theme": settings.theme.rawValue,
                "tab": settings.tab.rawValue,
                "appearance": settings.appearance.rawValue,
                "grid": settings.grid.rawValue,
                "releases": settings.releases.rawValue,
                "releaseFilters": settings.releaseFilters.rawValue,
                "deviceType": Platform.deviceType.rawValue,
                "radarrInstances": String(settings.radarrInstances.count),
                "sonarrInstances": String(settings.sonarrInstances.count),
                "cloudkit": cloudKitStatusString(accountStatus),
                "subscribed": String(await Subscription.entitledToService()),
            ]

            await TelemetryDeck.event("ping", parameters: EventParameters(payload))
            Telemetry.record(.ping, attributes: payload)
            Occurrence.occurred("telemetryUploaded")

            leaveBreadcrumb(.info, category: "telemetry", message: "Sent ping", data: payload)
        }
    }
#endif
}
