import Foundation
import GRDB

final class ReviewQueueRepository: Repository, @unchecked Sendable {
    typealias Model = ReviewQueueItem

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findPending() async throws -> [ReviewQueueItem] {
        try await db.read { db in
            try ReviewQueueItem
                .filter(Column("status") == ReviewStatus.pending.rawValue)
                .order(Column("priority").desc, Column("createdAt"))
                .fetchAll(db)
        }
    }

    func pendingCount() async throws -> Int {
        try await db.read { db in
            try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM reviewQueue WHERE status = 'pending'"
            ) ?? 0
        }
    }

    func approve(_ id: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: """
                    UPDATE reviewQueue
                    SET status = 'approved', resolvedAt = ?, resolution = 'approved'
                    WHERE id = ?
                """,
                arguments: [Date(), id]
            )
        }
    }

    func reject(_ id: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: """
                    UPDATE reviewQueue
                    SET status = 'rejected', resolvedAt = ?, resolution = 'rejected'
                    WHERE id = ?
                """,
                arguments: [Date(), id]
            )
        }
    }
}
