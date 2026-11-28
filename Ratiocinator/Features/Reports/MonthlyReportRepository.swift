import Foundation
import GRDB

final class MonthlyReportRepository: @unchecked Sendable {
    private let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func latest() async throws -> MonthlyReportRecord? {
        try await db.read { db in
            try MonthlyReportRecord
                .order(Column("year").desc, Column("month").desc)
                .fetchOne(db)
        }
    }

    func find(year: Int, month: Int) async throws -> MonthlyReportRecord? {
        try await db.read { db in
            try MonthlyReportRecord
                .filter(Column("year") == year)
                .filter(Column("month") == month)
                .fetchOne(db)
        }
    }

    func recent(limit: Int = 12) async throws -> [MonthlyReportRecord] {
        try await db.read { db in
            try MonthlyReportRecord
                .order(Column("year").desc, Column("month").desc)
                .limit(limit)
                .fetchAll(db)
        }
    }

    func upsert(_ report: MonthlyReportRecord) async throws -> MonthlyReportRecord {
        let stored = try await db.write { db in
            var stored = report
            if let existing = try MonthlyReportRecord
                .filter(Column("year") == report.year)
                .filter(Column("month") == report.month)
                .fetchOne(db) {
                stored.id = existing.id
                stored.createdAt = existing.createdAt
            }
            stored.updatedAt = Date()
            try stored.save(db)
            return stored
        }
        await Self.postChanged(object: stored.id)
        return stored
    }

    @MainActor
    private static func postChanged(object: String) {
        NotificationCenter.default.post(name: .ratiocinatorMonthlyReportsChanged, object: object)
    }
}
