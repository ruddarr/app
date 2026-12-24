import SwiftUI
import MetricKit
import Sentry
import TelemetryDeck

#if os(iOS)
class AppDelegate:
    NSObject,
    UIApplicationDelegate,
    MXMetricManagerSubscriber,
    @preconcurrency UNUserNotificationCenterDelegate
{
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        MXMetricManager.shared.add(self)
        UNUserNotificationCenter.current().delegate = self

        URLSession.shared.configuration.waitsForConnectivity = true

        configureTelemetryDeck()

        QuickActions().registerShortcutItems()

        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if let shortcutItem = options.shortcutItem {
            handleShortcutItem(shortcutItem)
        }

        let sceneConfiguration = UISceneConfiguration(
            name: "Scene Configuration",
            sessionRole: connectingSceneSession.role
        )

        sceneConfiguration.delegateClass = SceneDelegate.self

        return sceneConfiguration
    }

    // Called after successful registration with APNs
    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let token = deviceToken.hexEncoded()

        Task {
            await Notifications.registerDevice(token)
        }
    }

    // Called after failed registration with APNs
    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: any Error
    ) {
        Notifications.registrationFailed(error)
    }

    // Called when the app receives a notification and is in foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        guard await Subscription.entitledToService() else {
            return []
        }

        let userInfo = notification.request.content.userInfo
        let hideInForeground = userInfo["hideInForeground"] as? Bool ?? false

        if hideInForeground && UIApplication.shared.applicationState == .active {
            return []
        }

        return [.banner, .list, .sound]
    }

    // Called after a notification was tapped
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let payload = response.notification.request.content.userInfo

        if let deeplink = payload["deeplink"] as? String, let url = URL(string: deeplink) {
            _ = await UIApplication.shared.open(url)
        }
    }

    func configureTelemetryDeck() {
        let deviceId = Platform.deviceId

        Task {
            do {
                try await TelemetryDeck.initialize(
                    appID: Secrets.TelemetryAppId,
                    namespace: Secrets.TelemetryNamespace,
                    defaultUser: deviceId,
                    sendSessionStartedEvent: false
                )
            } catch {
                leaveBreadcrumb(.error, category: "telemetry", message: "Failed to initialize", data: ["error": error])
            }
        }
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(handleShortcutItem(shortcutItem))
    }
}

@MainActor
@discardableResult private func handleShortcutItem(_ item: UIApplicationShortcutItem) -> Bool {
    guard let action = QuickActions.ShortcutItem(shortcutItem: item) else {
        return false
    }

    action()

    return true
}
#endif
