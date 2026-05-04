import Foundation
import GRDB

final class AccountRepository: Repository, @unchecked Sendable {
    typealias Model = Account

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findActive(userId: String) async throws -> [Account] {
        try await db.read { db in
            try Account
                .filter(Column("userId") == userId)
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
    }

    /// Calculate total liquid cash across all checking/cash/eWallet accounts
    func totalCashBalance(userId: String) async throws -> Double {
        try await db.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT COALESCE(SUM(currentBalance), 0) as total
                    FROM accounts
                    WHERE userId = ?
                      AND isActive = 1
                      AND accountType IN ('checking', 'cash', 'eWallet')
                """,
                arguments: [userId]
            )
            return rows.first?["total"] ?? 0
        }
    }

    /// Total assets = sum of all active account balances
    func totalAssets(userId: String) async throws -> Double {
        try await db.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT COALESCE(SUM(currentBalance), 0) as total
                    FROM accounts
                    WHERE userId = ? AND isActive = 1
                """,
                arguments: [userId]
            )
            return rows.first?["total"] ?? 0
        }
    }
}
