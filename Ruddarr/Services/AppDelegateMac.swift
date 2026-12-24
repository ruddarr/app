import SwiftUI
import MetricKit
import Sentry
import TelemetryDeck
import UserNotifications

#if os(macOS)
class AppDelegateMac:
    NSObject,
    NSApplicationDelegate,
    MXMetricManagerSubscriber,
    UNUserNotificationCenterDelegate
{
    func applicationDidFinishLaunching(_ aNotification: Notification) {
        MXMetricManager.shared.add(self)
        UNUserNotificationCenter.current().delegate = self

        NSWindow.allowsAutomaticWindowTabbing = false

        configureTelemetryDeck()

        if !NSApp.isActive {
            Lifecycle.shared.resignedActive()
        }
    }

    func applicationDidResignActive(_ notification: Notification) {
        Lifecycle.shared.resignedActive()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Lifecycle.shared.becameActive()
    }

    // Called after successful registration with APNs
    func application(
        _ application: NSApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let token = deviceToken.hexEncoded()

        Task {
            await Notifications.registerDevice(token)
        }
    }

    // Called after failed registration with APNs
    func application(
        _ application: NSApplication,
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

        if hideInForeground,
           let frontmostApplication = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           let bundleIdentifier = Bundle.main.bundleIdentifier,
           frontmostApplication == bundleIdentifier
        {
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
            NSWorkspace.shared.open(url)
        }
    }

    func configureTelemetryDeck() {
        let deviceId = Platform.deviceId

        Task {
            do {
                try await TelemetryDeck.initialize(
                    appID: Secrets.TelemetryAppId,
                    namespace: Secrets.TelemetryNamespace,
                    defaultUser: deviceId
                )
            } catch {
                leaveBreadcrumb(.error, category: "telemetry", message: "Failed to initialize", data: ["error": error])
            }
        }
    }
}
#endif
