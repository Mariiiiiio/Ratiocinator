import Foundation
import GRDB

final class LoanRepository: Repository, @unchecked Sendable {
    typealias Model = Loan

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    // MARK: - Queries

    func findAll() async throws -> [Loan] {
        try await db.read { db in
            try Loan.order(Column("loanDate").desc).fetchAll(db)
        }
    }

    func findOutstanding() async throws -> [Loan] {
        try await db.read { db in
            try Loan
                .filter(Column("status") == Loan.Status.outstanding.rawValue)
                .order(Column("dueDate"))
                .fetchAll(db)
        }
    }

    /// Outstanding receivable (lent out, 待收款) and payable (borrowed, 待付款).
    func totals() async throws -> (receivable: Double, payable: Double) {
        try await db.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT
                      COALESCE(SUM(CASE WHEN kind = 'lend'   THEN outstandingAmount ELSE 0 END), 0) AS receivable,
                      COALESCE(SUM(CASE WHEN kind = 'borrow' THEN outstandingAmount ELSE 0 END), 0) AS payable
                    FROM loans
                    WHERE status = 'outstanding'
                """
            )
            let receivable = rows.first?["receivable"] as? Double ?? 0
            let payable = rows.first?["payable"] as? Double ?? 0
            return (receivable, payable)
        }
    }

    // MARK: - Sync hooks

    func create(_ model: Loan) async throws -> Loan {
        try await db.write { db in
            try model.insert(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .loan,
            rowId: model.id,
            table: "loans"
        )
        await Self.postChanged(object: model.id)
        return model
    }

    func update(_ model: Loan) async throws -> Loan {
        var updated = model
        updated.updatedAt = Date()
        let snapshot = updated
        try await db.write { db in
            try snapshot.update(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .loan,
            rowId: snapshot.id,
            table: "loans"
        )
        await Self.postChanged(object: snapshot.id)
        return snapshot
    }

    func delete(_ id: String) async throws {
        try await db.write { db in
            _ = try Loan.deleteOne(db, key: id)
        }
        await CloudKitSyncEngine.shared.enqueueDelete(recordType: .loan, rowId: id)
        await Self.postChanged(object: id)
    }

    @MainActor
    private static func postChanged(object: String) {
        NotificationCenter.default.post(name: .countinLoansChanged, object: object)
        // Due-date reminders track the outstanding set — rebuild after any mutation.
        Task { await LoanNotificationService.shared.reschedule() }
    }
}
