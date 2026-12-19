import SwiftUI
import StoreKit
import Sentry

class Subscription {
    static let group: String = "21452440"
    static let name: String = "Ruddarr+"

    static func entitledToService() async -> Bool {
        do {
            let subscriptions = try await Product.SubscriptionInfo.status(for: group)
            return containsEntitledState(subscriptions)
        } catch {
            leaveBreadcrumb(.error, category: "subscription", message: "entitledToService check failed", data: ["error": error])
        }

        return false
    }

    static func entitlementStatus() async -> SubscriptionStatus? {
        do {
            let subscriptions = try await Product.SubscriptionInfo.status(for: group)
            return status(from: subscriptions)
        } catch {
            leaveBreadcrumb(.error, category: "subscription", message: "entitledToService check failed", data: ["error": error])
        }

        return nil
    }

    static func containsEntitledState(_ statuses: [StoreKit.Product.SubscriptionInfo.Status]) -> Bool {
        var entitledStates: [Product.SubscriptionInfo.RenewalState] = [
            .subscribed,
            .inGracePeriod,
        ]

        // testflight subscriptions expire fast, accept `.expired` state
        if isRunningIn(.testflight) {
            entitledStates.append(.expired)
        }

        return statuses.contains { entitledStates.contains($0.state) }
    }

    static func lastEntitledDate() async -> Date? {
        let key = "lastEntitledAt"

        if await entitledToService() {
            dependencies.store.set(Date(), forKey: key)

            return Date()
        }

        if let lastDate = dependencies.store.object(forKey: key) as? Date {
            return lastDate
        }

        return nil
    }

    static func status(from statuses: [StoreKit.Product.SubscriptionInfo.Status]) -> SubscriptionStatus {
        if statuses.isEmpty {
            return .notSubscribed
        }

        if statuses.count > 1 {
            leaveBreadcrumb(.fatal, category: "subscription", message: "More than one status", data: ["statuses": statuses])
        }

        return switch statuses[0].state {
        case .subscribed: .subscribed
        case .expired: .expired
        case .inBillingRetryPeriod: .inBillingRetryPeriod
        case .inGracePeriod: .inGracePeriod
        case .revoked: .revoked
        default: .unknown
        }
    }

    static func context() async -> [String: Any] {
        let context: [String: Any] = [
            "entitled": await self.entitledToService(),
            "status": await self.entitlementStatus()?.label.lowercased() as Any,
            "entitled_at": await self.lastEntitledDate()?.formatted(.iso8601) as Any,
        ]

        return context
    }
}

enum SubscriptionStatus: String {
    case subscribed
    case notSubscribed
    case expired
    case inBillingRetryPeriod
    case inGracePeriod
    case revoked
    case error
    case unknown

    var label: String {
        switch self {
        case .subscribed: String(localized: "Active", comment: "Status of the app subscription")
        case .notSubscribed: String(localized: "Not Subscribed", comment: "Status of the app subscription")
        case .expired: String(localized: "Expired", comment: "Status of the app subscription")
        case .inBillingRetryPeriod: String(localized: "Inactive", comment: "Status of the app subscription")
        case .inGracePeriod: String(localized: "Active", comment: "Status of the app subscription")
        case .revoked: String(localized: "Revoked", comment: "Status of the app subscription")
        case .error: String(localized: "Error", comment: "Status of the app subscription")
        case .unknown: String(localized: "Unknown", comment: "Status of the app subscription")
        }
    }
}

struct RuddarrPlusSheet: View {
    let privacy = URL(string: "https://ruddarr.com/privacy")!
    let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    var body: some View {
        #if os(tvOS)
            SubscriptionStoreView(groupID: Subscription.group, visibleRelationships: .all) {
                 RuddarrPlusSheetContent()
            }
            .storeButton(.visible, for: .restorePurchases)
            .tint(.blue)
        #else
            SubscriptionStoreView(groupID: Subscription.group, visibleRelationships: .all) {
                 RuddarrPlusSheetContent()
            }
            .subscriptionStoreButtonLabel(.action)
            // .storeButton(.visible, for: .redeemCode)
            .storeButton(.visible, for: .restorePurchases)
            .subscriptionStorePolicyDestination(url: privacy, for: .privacyPolicy)
            .subscriptionStorePolicyDestination(url: terms, for: .termsOfService)
            .tint(.blue)
        #endif
    }
}

struct RuddarrPlusSheetContent: View {
    var body: some View {
        VStack {
            Image("AppIconPreviewDefault")
                .resizable()
                .frame(width: 75, height: 75)
                .clipShape(.rect(cornerRadius: (15 / 57) * 75))
                .padding(.bottom, 8)

            Text(verbatim: Subscription.name)
                .font(.largeTitle.bold())
                .padding(.bottom, 4)

            Text("Subscription unlocks instance notifications, alternate app icons and supports the continued indie development of \(Ruddarr.name).")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
                .padding(.bottom, 8)

            Text("Sending push notifications to devices requires reliable server infrastructure, which incurs monthly operating expenses for this free, open-source project.")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .padding()
    }
}
