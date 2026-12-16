import Foundation
import CloudKit

struct AppDiagnostics: Equatable, Sendable {
    var subscription: String
    var entitled: String
    var entitledAt: String
    var lastRegistration: String
    var pushAuthorization: String
    var iCloudAccount: String
    var account: String
    var locale: String
    var region: String

    static func load() async -> AppDiagnostics {
        let status = await Subscription.entitlementStatus()
        let entitled = await Subscription.entitledToService()
        let entitledAt = Subscription.storedEntitledDate()
        let push = await Notifications.authorizationStatus()

        let registeredAt = Occurrence.date(of: Notifications.lastRegistration)
        let registrationResult = dependencies.store.string(forKey: Notifications.lastRegistrationResult) ?? "unknown"

        let iCloudAccount = dependencies.cloudkit == .live
            ? cloudKitStatusString(try? await CKContainer.default().accountStatus())
            : "mock"

        let account = dependencies.cloudkit == .live
            ? (try? await CKContainer.default().userRecordID())?.recordName
            : CKRecord.ID.mock.recordName

        return AppDiagnostics(
            subscription: (status ?? .unknown).label.lowercased(),
            entitled: entitled ? "yes" : "no",
            entitledAt: entitledAt?.formatted(.iso8601) ?? "never",
            lastRegistration: registeredAt.map { "\($0.formatted(.iso8601)) (\(registrationResult))" } ?? "never",
            pushAuthorization: pushAuthorizationStatusString(push),
            iCloudAccount: iCloudAccount,
            // record names are `_` and 32 hex characters, a prefix finds the account in the worker's KV
            account: account.map { String($0.prefix(9)) } ?? "unknown",
            locale: Locale.current.identifier,
            region: Locale.current.region?.identifier ?? "unknown"
        )
    }
}
