import Foundation
@preconcurrency import GRDB

/// Persistent buffer of pending CloudKit pushes. Survives app relaunches and
/// network outages. Drained in FIFO order by `CloudKitSyncEngine.drainQueue()`.
final class SyncQueue: @unchecked Sendable {

    private let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    /// Enqueue an upsert for a row. Idempotent — collapses repeated upserts on
    /// the same `(recordType, rowId)` to avoid unbounded queue growth.
    func enqueueUpsert(recordType: SyncQueueItem.RecordType, rowId: String) async throws {
        try await db.pool.write { writeDB in
            try writeDB.execute(
                sql: "DELETE FROM syncQueue WHERE recordType = ? AND rowId = ? AND operation = 'upsert'",
                arguments: [recordType.rawValue, rowId]
            )
            let item = SyncQueueItem(recordType: recordType, rowId: rowId, operation: .upsert)
            try item.insert(writeDB)
        }
    }

    /// Enqueue a delete. Coalesces with any prior upsert of the same row.
    func enqueueDelete(recordType: SyncQueueItem.RecordType, rowId: String) async throws {
        try await db.pool.write { writeDB in
            try writeDB.execute(
                sql: "DELETE FROM syncQueue WHERE recordType = ? AND rowId = ?",
                arguments: [recordType.rawValue, rowId]
            )
            let item = SyncQueueItem(recordType: recordType, rowId: rowId, operation: .delete)
            try item.insert(writeDB)
        }
    }

    func pending(limit: Int = 100) async throws -> [SyncQueueItem] {
        try await db.pool.read { db in
            try SyncQueueItem
                .order(Column("createdAt"))
                .limit(limit)
                .fetchAll(db)
        }
    }

    func remove(id: String) async throws {
        try await db.pool.write { db in
            _ = try SyncQueueItem.deleteOne(db, key: id)
        }
    }

    func recordFailure(id: String, error: String) async throws {
        try await db.pool.write { db in
            try db.execute(
                sql: "UPDATE syncQueue SET retryCount = retryCount + 1, lastError = ? WHERE id = ?",
                arguments: [error, id]
            )
        }
    }

    func count() async throws -> Int {
        try await db.pool.read { db in
            try SyncQueueItem.fetchCount(db)
        }
    }
}
