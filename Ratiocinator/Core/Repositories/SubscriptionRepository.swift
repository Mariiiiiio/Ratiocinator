import Foundation
import GRDB

final class SubscriptionRepository: Repository, @unchecked Sendable {
    typealias Model = Subscription

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    // MARK: - Queries

    func findAll() async throws -> [Subscription] {
        try await db.read { db in
            try Subscription.order(Column("name")).fetchAll(db)
        }
    }

    func findActive() async throws -> [Subscription] {
        try await db.read { db in
            try Subscription
                .filter(Column("status") == "active")
                .order(Column("name"))
                .fetchAll(db)
        }
    }

    // MARK: - Sync hooks

    func create(_ model: Subscription) async throws -> Subscription {
        try await db.write { db in
            try model.insert(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .subscription,
            rowId: model.id,
            table: "subscriptions"
        )
        // Catch up any past billings between startedAt and now, then schedule
        // the next reminder.
        await SubscriptionService.shared.processBillings()
        await SubscriptionNotificationService.shared.reschedule()
        await Self.postChanged(object: model.id)
        return model
    }

    func update(_ model: Subscription) async throws -> Subscription {
        var updated = model
        updated.updatedAt = Date()
        let snapshot = updated
        try await db.write { db in
            try snapshot.update(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .subscription,
            rowId: snapshot.id,
            table: "subscriptions"
        )
        await SubscriptionNotificationService.shared.reschedule()
        await Self.postChanged(object: snapshot.id)
        return snapshot
    }

    func delete(_ id: String) async throws {
        try await db.write { db in
            _ = try Subscription.deleteOne(db, key: id)
        }
        await CloudKitSyncEngine.shared.enqueueDelete(
            recordType: .subscription,
            rowId: id
        )
        await SubscriptionNotificationService.shared.reschedule()
        await Self.postChanged(object: id)
    }

    @MainActor
    private static func postChanged(object: String) {
        NotificationCenter.default.post(name: .ratiocinatorSubscriptionsChanged, object: object)
    }
}
