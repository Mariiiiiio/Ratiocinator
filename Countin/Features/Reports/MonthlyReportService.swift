import Foundation
@preconcurrency import GRDB

final class MonthlyReportService: @unchecked Sendable {
    static let shared = MonthlyReportService()

    private let db: DatabaseManager
    private let repo: MonthlyReportRepository

    private static let incomeTypes = ["income", "refund"]
    private static let expenseTypes = ["expense", "creditCardCharge", "fee"]

    init(
        db: DatabaseManager = .shared,
        repo: MonthlyReportRepository = MonthlyReportRepository()
    ) {
        self.db = db
        self.repo = repo
    }

    func generateIfMissingForPreviousMonth(now: Date = Date()) async throws -> MonthlyReportRecord? {
        let target = Self.previousMonthComponents(now: now)
        if try await repo.find(year: target.year, month: target.month) != nil {
            return nil
        }
        let report = try await generate(year: target.year, month: target.month)
        try await MonthlyReportNotificationService.shared.notifyGenerated(report)
        return report
    }

    func generate(year: Int, month: Int) async throws -> MonthlyReportRecord {
        let bounds = try Self.monthBounds(year: year, month: month)
        let previous = try Self.previousMonth(year: year, month: month)
        let previousBounds = try Self.monthBounds(year: previous.year, month: previous.month)
        return try await makeReport(
            year: year,
            month: month,
            bounds: bounds,
            previousBounds: previousBounds,
            persist: true
        )
    }

    func previewCurrentMonth(now: Date = Date()) async throws -> MonthlyReportRecord {
        let cal = Calendar.current
        let year = cal.component(.year, from: now)
        let month = cal.component(.month, from: now)
        let monthBounds = try Self.monthBounds(year: year, month: month)
        let previous = try Self.previousMonth(year: year, month: month)
        let previousBounds = try Self.monthBounds(year: previous.year, month: previous.month)
        let elapsed = now.timeIntervalSince(monthBounds.start)
        let comparablePreviousEnd = min(
            previousBounds.end,
            previousBounds.start.addingTimeInterval(max(0, elapsed))
        )
        return try await makeReport(
            year: year,
            month: month,
            bounds: (monthBounds.start, now),
            previousBounds: (previousBounds.start, comparablePreviousEnd),
            persist: false
        )
    }

    private func makeReport(
        year: Int,
        month: Int,
        bounds: (start: Date, end: Date),
        previousBounds: (start: Date, end: Date),
        persist: Bool
    ) async throws -> MonthlyReportRecord {
        let metrics = try await totals(in: bounds)
        let previousMetrics = try await totals(in: previousBounds)
        let categories = try await categoryBreakdowns(in: bounds, expenseTotal: metrics.expenses)
        let merchants = try await topMerchants(in: bounds)
        let budgets = try await budgetStatuses(in: bounds)
        let fixedIncomeExpected = try await fixedIncomeExpectedTotal()
        let fixedIncomePosted = try await fixedIncomePostedTotal(in: bounds)
        let subscriptionExpense = try await subscriptionExpenseTotal(in: bounds)

        let snapshot = MonthlyReportSnapshot(
            periodStart: bounds.start,
            periodEnd: bounds.end,
            transactionCount: metrics.transactionCount,
            incomeTransactionCount: metrics.incomeCount,
            expenseTransactionCount: metrics.expenseCount,
            categoryBreakdowns: categories,
            topMerchants: merchants,
            budgetStatuses: budgets,
            subscriptionExpenseTotal: subscriptionExpense,
            fixedIncomeExpectedTotal: fixedIncomeExpected,
            fixedIncomePostedTotal: fixedIncomePosted
        )

        let draft = MonthlyReportRecord(
            year: year,
            month: month,
            incomeTotal: metrics.income,
            expenseTotal: metrics.expenses,
            surplus: metrics.income - metrics.expenses,
            savingsRate: metrics.income > 0 ? (metrics.income - metrics.expenses) / metrics.income : 0,
            previousIncomeTotal: previousMetrics.income,
            previousExpenseTotal: previousMetrics.expenses,
            previousSurplus: previousMetrics.income - previousMetrics.expenses,
            topCategoryName: categories.first?.name,
            topCategoryAmount: categories.first?.amount ?? 0,
            topMerchantName: merchants.first?.name,
            topMerchantAmount: merchants.first?.amount ?? 0,
            insights: [],
            snapshot: snapshot
        )

        let insights = MonthlyReportInsightEngine.makeInsights(report: draft, snapshot: snapshot)
        let report = MonthlyReportRecord(
            year: year,
            month: month,
            incomeTotal: metrics.income,
            expenseTotal: metrics.expenses,
            surplus: metrics.income - metrics.expenses,
            savingsRate: metrics.income > 0 ? (metrics.income - metrics.expenses) / metrics.income : 0,
            previousIncomeTotal: previousMetrics.income,
            previousExpenseTotal: previousMetrics.expenses,
            previousSurplus: previousMetrics.income - previousMetrics.expenses,
            topCategoryName: categories.first?.name,
            topCategoryAmount: categories.first?.amount ?? 0,
            topMerchantName: merchants.first?.name,
            topMerchantAmount: merchants.first?.amount ?? 0,
            insights: insights,
            snapshot: snapshot
        )

        if persist {
            return try await repo.upsert(report)
        }
        return report
    }

    // MARK: - Queries

    private struct PeriodMetrics: Sendable {
        var income: Double
        var expenses: Double
        var transactionCount: Int
        var incomeCount: Int
        var expenseCount: Int
    }

    private func totals(in bounds: (start: Date, end: Date)) async throws -> PeriodMetrics {
        try await db.read { db in
            let incomeIn = Self.placeholderList(for: Self.incomeTypes.count)
            let expenseIn = Self.placeholderList(for: Self.expenseTypes.count)
            var args: [DatabaseValueConvertible] = []
            args.append(contentsOf: Self.incomeTypes)
            args.append(contentsOf: Self.expenseTypes)
            args.append(contentsOf: Self.incomeTypes)
            args.append(contentsOf: Self.expenseTypes)
            args.append(bounds.start)
            args.append(bounds.end)
            let row = try Row.fetchOne(
                db,
                sql: """
                    SELECT
                      COALESCE(SUM(CASE WHEN type IN \(incomeIn) THEN amount ELSE 0 END), 0) AS incomeTotal,
                      COALESCE(SUM(CASE WHEN type IN \(expenseIn) THEN amount ELSE 0 END), 0) AS expenseTotal,
                      COUNT(*) AS transactionCount,
                      COALESCE(SUM(CASE WHEN type IN \(incomeIn) THEN 1 ELSE 0 END), 0) AS incomeCount,
                      COALESCE(SUM(CASE WHEN type IN \(expenseIn) THEN 1 ELSE 0 END), 0) AS expenseCount
                    FROM transactions
                    WHERE isConfirmed = 1
                      AND transactionDate >= ?
                      AND transactionDate < ?
                """,
                arguments: StatementArguments(args)
            )
            return PeriodMetrics(
                income: row?["incomeTotal"] ?? 0,
                expenses: row?["expenseTotal"] ?? 0,
                transactionCount: row?["transactionCount"] ?? 0,
                incomeCount: row?["incomeCount"] ?? 0,
                expenseCount: row?["expenseCount"] ?? 0
            )
        }
    }

    private func categoryBreakdowns(
        in bounds: (start: Date, end: Date),
        expenseTotal: Double
    ) async throws -> [MonthlyReportCategoryBreakdown] {
        try await db.read { db in
            let typesIn = Self.placeholderList(for: Self.expenseTypes.count)
            var args: [DatabaseValueConvertible] = Self.expenseTypes
            args.append(bounds.start)
            args.append(bounds.end)
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT t.categoryId,
                           COALESCE(c.name, '未分類') AS name,
                           SUM(t.amount) AS total,
                           COUNT(*) AS cnt
                    FROM transactions t
                    LEFT JOIN categories c ON c.id = t.categoryId
                    WHERE t.type IN \(typesIn)
                      AND t.isConfirmed = 1
                      AND t.transactionDate >= ?
                      AND t.transactionDate < ?
                    GROUP BY t.categoryId
                    ORDER BY total DESC
                """,
                arguments: StatementArguments(args)
            )
            return rows.map { row in
                let amount = row["total"] as? Double ?? 0
                return MonthlyReportCategoryBreakdown(
                    categoryId: row["categoryId"],
                    name: row["name"] ?? "未分類",
                    amount: amount,
                    percentageOfExpenses: expenseTotal > 0 ? amount / expenseTotal : 0,
                    transactionCount: row["cnt"] ?? 0
                )
            }
        }
    }

    private func topMerchants(in bounds: (start: Date, end: Date)) async throws -> [MonthlyReportMerchantTotal] {
        try await db.read { db in
            let typesIn = Self.placeholderList(for: Self.expenseTypes.count)
            var args: [DatabaseValueConvertible] = Self.expenseTypes
            args.append(bounds.start)
            args.append(bounds.end)
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT merchantName, SUM(amount) AS total, COUNT(*) AS cnt
                    FROM transactions
                    WHERE type IN \(typesIn)
                      AND isConfirmed = 1
                      AND merchantName IS NOT NULL
                      AND merchantName <> ''
                      AND transactionDate >= ?
                      AND transactionDate < ?
                    GROUP BY merchantName
                    ORDER BY total DESC
                    LIMIT 10
                """,
                arguments: StatementArguments(args)
            )
            return rows.map {
                MonthlyReportMerchantTotal(
                    name: $0["merchantName"] ?? "未知",
                    amount: $0["total"] ?? 0,
                    transactionCount: $0["cnt"] ?? 0
                )
            }
        }
    }

    private func budgetStatuses(in bounds: (start: Date, end: Date)) async throws -> [MonthlyReportBudgetStatus] {
        // Previous calendar month, for carryover-enabled budgets.
        let cal = Calendar.current
        let prevStart = cal.date(byAdding: .month, value: -1, to: bounds.start) ?? bounds.start
        return try await db.read { db in
            let typesIn = Self.placeholderList(for: Self.expenseTypes.count)

            func spent(categoryId: String?, from: Date, to: Date) throws -> Double {
                var args: [DatabaseValueConvertible] = Self.expenseTypes
                args.append(from)
                args.append(to)
                var sql = """
                    SELECT COALESCE(SUM(amount), 0) AS total
                    FROM transactions
                    WHERE type IN \(typesIn)
                      AND isConfirmed = 1
                      AND transactionDate >= ?
                      AND transactionDate < ?
                """
                if let categoryId {
                    sql += " AND categoryId = ?"
                    args.append(categoryId)
                }
                let row = try Row.fetchOne(db, sql: sql, arguments: StatementArguments(args))
                return row?["total"] as? Double ?? 0
            }

            let rows = try Row.fetchAll(db, sql: "SELECT * FROM budgets ORDER BY categoryId")
            var statuses: [MonthlyReportBudgetStatus] = []
            for row in rows {
                guard let budget = try? Budget(row: row) else { continue }
                let monthSpent = try spent(categoryId: budget.categoryId, from: bounds.start, to: bounds.end)
                // Same carryover semantics as BudgetService: one-period lookback
                // against the base amount, effective limit floored at 0.
                var limit = budget.monthlyAmount
                if budget.carryoverEnabled {
                    let prevSpent = try spent(categoryId: budget.categoryId, from: prevStart, to: bounds.start)
                    limit = max(0, budget.monthlyAmount + (budget.monthlyAmount - prevSpent))
                }
                let categoryName = try self.categoryName(db: db, categoryId: budget.categoryId)
                statuses.append(MonthlyReportBudgetStatus(
                    budgetId: budget.id,
                    categoryName: categoryName,
                    limit: limit,
                    spent: monthSpent,
                    ratio: limit > 0 ? monthSpent / limit : 0
                ))
            }
            return statuses.sorted { $0.ratio > $1.ratio }
        }
    }

    private func fixedIncomeExpectedTotal() async throws -> Double {
        try await db.read { db in
            let row = try Row.fetchOne(
                db,
                sql: "SELECT COALESCE(SUM(amount), 0) AS total FROM fixedIncomes WHERE status = 'active'"
            )
            return row?["total"] ?? 0
        }
    }

    private func fixedIncomePostedTotal(in bounds: (start: Date, end: Date)) async throws -> Double {
        try await db.read { db in
            let row = try Row.fetchOne(
                db,
                sql: """
                    SELECT COALESCE(SUM(amount), 0) AS total
                    FROM transactions
                    WHERE type = 'income'
                      AND description = '固定收入'
                      AND isConfirmed = 1
                      AND transactionDate >= ?
                      AND transactionDate < ?
                """,
                arguments: [bounds.start, bounds.end]
            )
            return row?["total"] ?? 0
        }
    }

    private func subscriptionExpenseTotal(in bounds: (start: Date, end: Date)) async throws -> Double {
        try await db.read { db in
            let row = try Row.fetchOne(
                db,
                sql: """
                    SELECT COALESCE(SUM(amount), 0) AS total
                    FROM transactions
                    WHERE type IN ('expense','creditCardCharge','fee')
                      AND isConfirmed = 1
                      AND (description = '訂閱費' OR categoryId = 'cat_subscription')
                      AND transactionDate >= ?
                      AND transactionDate < ?
                """,
                arguments: [bounds.start, bounds.end]
            )
            return row?["total"] ?? 0
        }
    }

    private func categoryName(db: Database, categoryId: String?) throws -> String {
        guard let categoryId else { return "全部支出" }
        return try String.fetchOne(
            db,
            sql: "SELECT name FROM categories WHERE id = ?",
            arguments: [categoryId]
        ) ?? "未分類"
    }

    // MARK: - Date helpers

    static func previousMonthComponents(now: Date = Date()) -> (year: Int, month: Int) {
        let cal = Calendar.current
        let previous = cal.date(byAdding: .month, value: -1, to: now) ?? now
        return (
            cal.component(.year, from: previous),
            cal.component(.month, from: previous)
        )
    }

    static func previousMonth(year: Int, month: Int) throws -> (year: Int, month: Int) {
        let bounds = try monthBounds(year: year, month: month)
        return previousMonthComponents(now: bounds.start)
    }

    static func monthBounds(year: Int, month: Int) throws -> (start: Date, end: Date) {
        let cal = Calendar.current
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        guard let start = cal.date(from: comps),
              let end = cal.date(byAdding: .month, value: 1, to: start) else {
            throw ReportError.invalidMonth
        }
        return (start, end)
    }

    private static func placeholderList(for count: Int) -> String {
        "(" + Array(repeating: "?", count: count).joined(separator: ",") + ")"
    }

    enum ReportError: LocalizedError {
        case invalidMonth

        var errorDescription: String? {
            "無法產生指定月份的報告。"
        }
    }
}
