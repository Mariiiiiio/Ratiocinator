import Foundation
@preconcurrency import GRDB

/// Aggregated views over the transactions table for analytics screens.
/// Direct SQL is used here (rather than going through TransactionRepository)
/// because every method is a GROUP BY / SUM that doesn't fit the row-oriented
/// repo API.
final class AnalyticsService: @unchecked Sendable {

    static let shared = AnalyticsService()

    private let db: DatabaseManager

    /// Which side of the ledger to aggregate. All queries default to expenses;
    /// pass .income for the income view of the analytics screen.
    enum Scope: String, Sendable, CaseIterable, Identifiable {
        case expense, income
        var id: String { rawValue }
        var types: [String] {
            switch self {
            case .expense: return ["expense", "creditCardCharge", "fee"]
            case .income:  return ["income", "refund"]
            }
        }
    }

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    // MARK: - Total spending

    /// Sum of all expense transactions (expense + creditCardCharge + fee) within the range.
    func totalSpending(in range: AnalyticsTimeRange, scope: Scope = .expense) async throws -> Double {
        try await db.read { db in
            let typesIn = Self.placeholderList(for: scope.types.count)
            var args: [DatabaseValueConvertible] = scope.types
            var sql = """
                SELECT COALESCE(SUM(amount), 0) AS total
                FROM transactions
                WHERE type IN \(typesIn)
                  AND isConfirmed = 1
            """
            if let bounds = range.dateRange {
                sql += " AND transactionDate >= ? AND transactionDate < ?"
                args.append(bounds.start)
                args.append(bounds.end)
            }
            let row = try Row.fetchOne(db, sql: sql, arguments: StatementArguments(args))
            return row?["total"] ?? 0
        }
    }

    // MARK: - Category breakdown

    struct CategoryTotal: Identifiable, Sendable, Hashable {
        let categoryId: String?
        let name: String
        let colorHex: String?
        let icon: String?
        let total: Double
        var id: String { categoryId ?? "uncategorized" }
    }

    func breakdownByCategory(in range: AnalyticsTimeRange, scope: Scope = .expense) async throws -> [CategoryTotal] {
        try await db.read { db in
            let typesIn = Self.placeholderList(for: scope.types.count)
            var args: [DatabaseValueConvertible] = scope.types
            var sql = """
                SELECT t.categoryId,
                       COALESCE(c.name, '未分類') AS name,
                       c.colorHex AS colorHex,
                       c.icon AS icon,
                       SUM(t.amount) AS total
                FROM transactions t
                LEFT JOIN categories c ON c.id = t.categoryId
                WHERE t.type IN \(typesIn)
                  AND t.isConfirmed = 1
            """
            if let bounds = range.dateRange {
                sql += " AND t.transactionDate >= ? AND t.transactionDate < ?"
                args.append(bounds.start)
                args.append(bounds.end)
            }
            sql += " GROUP BY t.categoryId ORDER BY total DESC"

            return try Row.fetchAll(db, sql: sql, arguments: StatementArguments(args)).map {
                CategoryTotal(
                    categoryId: $0["categoryId"],
                    name: $0["name"] ?? "未分類",
                    colorHex: $0["colorHex"],
                    icon: $0["icon"],
                    total: $0["total"] ?? 0
                )
            }
        }
    }

    // MARK: - Daily trend

    struct DailyTotal: Identifiable, Sendable, Hashable {
        let day: Date
        let total: Double
        var id: Date { day }
    }

    /// Returns one row per day in the range with non-zero spending, ordered ascending.
    func dailySpending(in range: AnalyticsTimeRange, scope: Scope = .expense) async throws -> [DailyTotal] {
        try await db.read { db in
            let typesIn = Self.placeholderList(for: scope.types.count)
            var args: [DatabaseValueConvertible] = scope.types
            var sql = """
                SELECT strftime('%Y-%m-%d', transactionDate) AS dayKey,
                       SUM(amount) AS total
                FROM transactions
                WHERE type IN \(typesIn)
                  AND isConfirmed = 1
            """
            if let bounds = range.dateRange {
                sql += " AND transactionDate >= ? AND transactionDate < ?"
                args.append(bounds.start)
                args.append(bounds.end)
            }
            sql += " GROUP BY dayKey ORDER BY dayKey ASC"

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            formatter.timeZone = .current

            return try Row.fetchAll(db, sql: sql, arguments: StatementArguments(args)).compactMap { row in
                guard let key: String = row["dayKey"],
                      let day = formatter.date(from: key) else { return nil }
                return DailyTotal(day: day, total: row["total"] ?? 0)
            }
        }
    }

    // MARK: - Top merchants

    struct MerchantTotal: Identifiable, Sendable, Hashable {
        let name: String
        let total: Double
        let count: Int
        var id: String { name }
    }

    func topMerchants(in range: AnalyticsTimeRange, limit: Int = 10, scope: Scope = .expense) async throws -> [MerchantTotal] {
        try await db.read { db in
            let typesIn = Self.placeholderList(for: scope.types.count)
            var args: [DatabaseValueConvertible] = scope.types
            var sql = """
                SELECT merchantName, SUM(amount) AS total, COUNT(*) AS cnt
                FROM transactions
                WHERE type IN \(typesIn)
                  AND isConfirmed = 1
                  AND merchantName IS NOT NULL AND merchantName <> ''
            """
            if let bounds = range.dateRange {
                sql += " AND transactionDate >= ? AND transactionDate < ?"
                args.append(bounds.start)
                args.append(bounds.end)
            }
            sql += " GROUP BY merchantName ORDER BY total DESC LIMIT ?"
            args.append(limit)

            return try Row.fetchAll(db, sql: sql, arguments: StatementArguments(args)).map {
                MerchantTotal(
                    name: $0["merchantName"] ?? "未知商家",
                    total: $0["total"] ?? 0,
                    count: $0["cnt"] ?? 0
                )
            }
        }
    }

    // MARK: - Period comparison

    struct SpendingDelta: Sendable {
        let current: Double
        let previous: Double

        var change: Double { current - previous }
        /// Percentage change in [-1, +∞). Returns nil when previous is 0.
        var percentChange: Double? {
            guard previous > 0 else { return nil }
            return (current - previous) / previous
        }
    }

    func compareToPrevious(in range: AnalyticsTimeRange, scope: Scope = .expense) async throws -> SpendingDelta {
        let current = try await totalSpending(in: range, scope: scope)
        guard let prev = range.previousRange else {
            return SpendingDelta(current: current, previous: 0)
        }
        let previous = try await db.read { db in
            let typesIn = Self.placeholderList(for: scope.types.count)
            var args: [DatabaseValueConvertible] = scope.types
            args.append(prev.start)
            args.append(prev.end)
            let row = try Row.fetchOne(
                db,
                sql: """
                    SELECT COALESCE(SUM(amount), 0) AS total
                    FROM transactions
                    WHERE type IN \(typesIn)
                      AND isConfirmed = 1
                      AND transactionDate >= ?
                      AND transactionDate < ?
                """,
                arguments: StatementArguments(args)
            )
            return row?["total"] as Double? ?? 0
        }
        return SpendingDelta(current: current, previous: previous)
    }

    // MARK: - Helpers

    private static func placeholderList(for count: Int) -> String {
        "(" + Array(repeating: "?", count: count).joined(separator: ",") + ")"
    }
}
