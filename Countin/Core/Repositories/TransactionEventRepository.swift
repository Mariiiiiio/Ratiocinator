import Foundation
import GRDB

final class TransactionEventRepository: Repository, @unchecked Sendable {
    typealias Model = TransactionEvent

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findByGmailMessageId(_ messageId: String) async throws -> TransactionEvent? {
        try await db.read { db in
            try TransactionEvent
                .filter(Column("gmailMessageId") == messageId)
                .fetchOne(db)
        }
    }

    func findPending(limit: Int = 20) async throws -> [TransactionEvent] {
        try await db.read { db in
            try TransactionEvent
                .filter(Column("parseStatus") == ParseStatus.pending.rawValue)
                .filter(Column("retryCount") < 3)
                .order(Column("receivedAt"))
                .limit(limit)
                .fetchAll(db)
        }
    }

    func markParsed(_ id: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: "UPDATE transactionEvents SET parseStatus = 'parsed' WHERE id = ?",
                arguments: [id]
            )
        }
    }

    func markFailed(_ id: String, error: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: """
                    UPDATE transactionEvents
                    SET parseStatus = 'failed', errorMessage = ?, retryCount = retryCount + 1
                    WHERE id = ?
                """,
                arguments: [error, id]
            )
        }
    }

    func existsByGmailId(_ gmailMessageId: String) async throws -> Bool {
        try await db.read { db in
            let count = try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM transactionEvents WHERE gmailMessageId = ?",
                arguments: [gmailMessageId]
            ) ?? 0
            return count > 0
        }
    }
}
