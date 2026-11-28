import Foundation
import GRDB

final class CardRepository: Repository, @unchecked Sendable {
    typealias Model = Card

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findActive() async throws -> [Card] {
        try await db.read { db in
            try Card.filter(Column("isActive") == true)
                .order(Column("bankCode"), Column("cardName"))
                .fetchAll(db)
        }
    }

    func findByLast4(_ last4: String, bankCode: String) async throws -> Card? {
        try await db.read { db in
            try Card
                .filter(Column("cardLast4") == last4)
                .filter(Column("bankCode") == bankCode)
                .fetchOne(db)
        }
    }

    func totalCreditOutstanding() async throws -> Double {
        try await db.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT COALESCE(SUM(outstandingBalance + pendingBalance), 0) as total FROM cards WHERE isActive = 1"
            )
            return rows.first?["total"] ?? 0
        }
    }

    func updateOutstandingBalance(_ cardId: String, outstanding: Double, pending: Double) async throws {
        try await db.write { db in
            try db.execute(
                sql: "UPDATE cards SET outstandingBalance = ?, pendingBalance = ?, updatedAt = ? WHERE id = ?",
                arguments: [outstanding, pending, Date(), cardId]
            )
        }
    }
}
