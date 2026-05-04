import Foundation
import GRDB

final class SyncJobRepository: Repository, @unchecked Sendable {
    typealias Model = SyncJob

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findRecent(limit: Int = 10) async throws -> [SyncJob] {
        try await db.read { db in
            try SyncJob
                .order(Column("createdAt").desc)
                .limit(limit)
                .fetchAll(db)
        }
    }

    func findActive() async throws -> SyncJob? {
        try await db.read { db in
            try SyncJob
                .filter(Column("status") == SyncJobStatus.running.rawValue)
                .fetchOne(db)
        }
    }

    func markRunning(_ id: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: "UPDATE syncJobs SET status = 'running', startedAt = ? WHERE id = ?",
                arguments: [Date(), id]
            )
        }
    }

    func markCompleted(_ id: String, found: Int, parsed: Int, failed: Int) async throws {
        try await db.write { db in
            try db.execute(
                sql: """
                    UPDATE syncJobs
                    SET status = 'completed', completedAt = ?,
                        messagesFound = ?, messagesParsed = ?, messagesFailed = ?
                    WHERE id = ?
                """,
                arguments: [Date(), found, parsed, failed, id]
            )
        }
    }

    func markFailed(_ id: String, error: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: """
                    UPDATE syncJobs
                    SET status = 'failed', completedAt = ?, errorMessage = ?
                    WHERE id = ?
                """,
                arguments: [Date(), error, id]
            )
        }
    }

    func appendLog(_ jobId: String, level: LogLevel, message: String) async throws {
        let log = SyncLog(syncJobId: jobId, level: level, message: message)
        try await db.write { db in
            try log.insert(db)
        }
    }
}
