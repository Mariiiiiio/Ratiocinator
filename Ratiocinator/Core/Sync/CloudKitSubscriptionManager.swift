import CloudKit
import Foundation

/// Registers `CKDatabaseSubscription` so CloudKit sends a silent push whenever
/// any record in our zone changes. The push wakes the app and the
/// `CloudKitSyncEngine` issues a delta-fetch.
///
/// Subscription registration is idempotent: we set a "registered" flag in
/// UserDefaults to skip re-registration on every launch.
final class CloudKitSubscriptionManager: @unchecked Sendable {

    private let database: CKDatabase
    private let subscriptionID: String
    private let registeredKey = "com.ratiocinator.sync.subscriptionRegistered"

    init(database: CKDatabase, subscriptionID: String = "ratiocinator-private-changes") {
        self.database = database
        self.subscriptionID = subscriptionID
    }

    func registerIfNeeded() async throws {
        if UserDefaults.standard.bool(forKey: registeredKey) {
            return
        }

        let subscription = CKDatabaseSubscription(subscriptionID: subscriptionID)
        let notificationInfo = CKSubscription.NotificationInfo()
        notificationInfo.shouldSendContentAvailable = true   // silent push
        subscription.notificationInfo = notificationInfo

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let op = CKModifySubscriptionsOperation(
                subscriptionsToSave: [subscription],
                subscriptionIDsToDelete: nil
            )
            op.modifySubscriptionsResultBlock = { result in
                switch result {
                case .success:
                    UserDefaults.standard.set(true, forKey: self.registeredKey)
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            self.database.add(op)
        }
    }

    func unregister() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let op = CKModifySubscriptionsOperation(
                subscriptionsToSave: nil,
                subscriptionIDsToDelete: [subscriptionID]
            )
            op.modifySubscriptionsResultBlock = { result in
                switch result {
                case .success:
                    UserDefaults.standard.removeObject(forKey: self.registeredKey)
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            self.database.add(op)
        }
    }
}
