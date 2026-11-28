import Foundation
import GRDB

final class AccountRepository: Repository, @unchecked Sendable {
    typealias Model = Account

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    // MARK: - Queries

    func findAll() async throws -> [Account] {
        try await db.read { db in
            try Account.order(Column("sortOrder"), Column("bankName")).fetchAll(db)
        }
    }

    func findActive() async throws -> [Account] {
        try await db.read { db in
            try Account
                .filter(Column("isActive") == true)
                .order(Column("sortOrder"), Column("bankName"))
                .fetchAll(db)
        }
    }

    func updateBalance(_ accountId: String, newBalance: Double) async throws {
        try await db.write { db in
            try db.execute(
                sql: "UPDATE accounts SET currentBalance = ?, updatedAt = ? WHERE id = ?",
                arguments: [newBalance, Date(), accountId]
            )
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(recordType: .account, rowId: accountId, table: "accounts")
        await Self.postChanged(object: accountId)
    }

    /// Total assets = sum of all active account balances.
    func totalAssets() async throws -> Double {
        try await db.read { db in
            try Double.fetchOne(db, sql: "SELECT COALESCE(SUM(currentBalance), 0) FROM accounts WHERE isActive = 1") ?? 0
        }
    }

    // MARK: - Sync hooks

    func create(_ model: Account) async throws -> Account {
        try await db.write { db in
            try model.insert(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(recordType: .account, rowId: model.id, table: "accounts")
        await Self.postChanged(object: model.id)
        return model
    }

    func update(_ model: Account) async throws -> Account {
        var updated = model
        updated.updatedAt = Date()
        let snapshot = updated
        try await db.write { db in
            try snapshot.update(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(recordType: .account, rowId: snapshot.id, table: "accounts")
        await Self.postChanged(object: snapshot.id)
        return snapshot
    }

    func delete(_ id: String) async throws {
        try await db.write { db in
            _ = try Account.deleteOne(db, key: id)
        }
        await CloudKitSyncEngine.shared.enqueueDelete(recordType: .account, rowId: id)
        await Self.postChanged(object: id)
    }

    @MainActor
    private static func postChanged(object: String) {
        NotificationCenter.default.post(name: .ratiocinatorAccountsChanged, object: object)
    }
}
