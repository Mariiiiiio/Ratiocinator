import Foundation
import GRDB

final class FixedIncomeRepository: Repository, @unchecked Sendable {
    typealias Model = FixedIncome

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findAll() async throws -> [FixedIncome] {
        try await db.read { db in
            try FixedIncome.order(Column("name")).fetchAll(db)
        }
    }

    func findActive() async throws -> [FixedIncome] {
        try await db.read { db in
            try FixedIncome
                .filter(Column("status") == FixedIncome.Status.active.rawValue)
                .order(Column("payday"), Column("name"))
                .fetchAll(db)
        }
    }

    func create(_ model: FixedIncome) async throws -> FixedIncome {
        try await db.write { db in
            try model.insert(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .fixedIncome,
            rowId: model.id,
            table: "fixedIncomes"
        )
        await FixedIncomeService.shared.processPostings()
        NotificationCenter.default.post(name: .countinFixedIncomesChanged, object: model.id)
        return model
    }

    func update(_ model: FixedIncome) async throws -> FixedIncome {
        var updated = model
        updated.updatedAt = Date()
        let snapshot = updated
        try await db.write { db in
            try snapshot.update(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .fixedIncome,
            rowId: snapshot.id,
            table: "fixedIncomes"
        )
        await FixedIncomeService.shared.processPostings()
        NotificationCenter.default.post(name: .countinFixedIncomesChanged, object: snapshot.id)
        return snapshot
    }

    func markPosted(id: String, lastPostedAt: Date) async throws {
        try await db.write { db in
            try db.execute(
                sql: """
                    UPDATE fixedIncomes
                    SET lastPostedAt = ?,
                        updatedAt = ?
                    WHERE id = ?
                """,
                arguments: [lastPostedAt, Date(), id]
            )
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .fixedIncome,
            rowId: id,
            table: "fixedIncomes"
        )
        NotificationCenter.default.post(name: .countinFixedIncomesChanged, object: id)
    }

    func delete(_ id: String) async throws {
        try await db.write { db in
            _ = try FixedIncome.deleteOne(db, key: id)
        }
        await CloudKitSyncEngine.shared.enqueueDelete(recordType: .fixedIncome, rowId: id)
        NotificationCenter.default.post(name: .countinFixedIncomesChanged, object: id)
    }
}
