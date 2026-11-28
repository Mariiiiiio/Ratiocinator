import Foundation
import GRDB

final class BudgetRepository: Repository, @unchecked Sendable {
    typealias Model = Budget

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    // MARK: - Queries

    func findAll() async throws -> [Budget] {
        try await db.read { db in
            try Budget.order(Column("createdAt").desc).fetchAll(db)
        }
    }

    func findByCategory(_ categoryId: String?) async throws -> Budget? {
        try await db.read { db in
            if let categoryId {
                return try Budget.filter(Column("categoryId") == categoryId).fetchOne(db)
            } else {
                return try Budget.filter(Column("categoryId") == nil).fetchOne(db)
            }
        }
    }

    // MARK: - Sync hooks

    func create(_ model: Budget) async throws -> Budget {
        try await db.write { db in
            try model.insert(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .budget,
            rowId: model.id,
            table: "budgets"
        )
        await Self.postChanged(object: model.id)
        return model
    }

    func update(_ model: Budget) async throws -> Budget {
        var updated = model
        updated.updatedAt = Date()
        let snapshot = updated
        try await db.write { db in
            try snapshot.update(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .budget,
            rowId: snapshot.id,
            table: "budgets"
        )
        await Self.postChanged(object: snapshot.id)
        return snapshot
    }

    func delete(_ id: String) async throws {
        try await db.write { db in
            _ = try Budget.deleteOne(db, key: id)
        }
        await CloudKitSyncEngine.shared.enqueueDelete(recordType: .budget, rowId: id)
        await Self.postChanged(object: id)
    }

    @MainActor
    private static func postChanged(object: String) {
        NotificationCenter.default.post(name: .ratiocinatorBudgetsChanged, object: object)
    }
}
