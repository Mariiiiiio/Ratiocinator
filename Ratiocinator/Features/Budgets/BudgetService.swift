import Foundation
@preconcurrency import GRDB

/// Read-side aggregation for budgets. Composes Budget + Category + period
/// spending into a `BudgetProgress` snapshot the UI can render directly.
///
/// Each budget has its own period bounds derived from `resetDayOfMonth` /
/// `resetHour` / `resetMinute` — so a credit-card-cycle budget reset on the
/// 25th computes spending in the [25th 09:00 → 25th 09:00) window, while a
/// default budget uses the calendar month.
final class BudgetService: @unchecked Sendable {

    static let shared = BudgetService()

    private let db: DatabaseManager
    private let budgetRepo: BudgetRepository
    private let catRepo: CategoryRepository
    static let expenseTypes = ["expense", "creditCardCharge", "fee"]

    init(
        db: DatabaseManager = .shared,
        budgetRepo: BudgetRepository = BudgetRepository(),
        catRepo: CategoryRepository = CategoryRepository()
    ) {
        self.db = db
        self.budgetRepo = budgetRepo
        self.catRepo = catRepo
    }

    struct BudgetProgress: Identifiable, Sendable {
        let budget: Budget
        let category: Category?
        let spent: Double
        let periodStart: Date
        let periodEnd: Date    // exclusive
        /// Last period's (limit − spent) when carryover is enabled; 0 otherwise.
        /// Negative when last period overran.
        var carryover: Double = 0

        var id: String { budget.id }
        /// The limit this period actually enforces: base amount ± carryover,
        /// floored at 0 so a huge overrun can't produce a negative limit.
        var effectiveLimit: Double { max(0, budget.monthlyAmount + carryover) }
        var ratio: Double {
            guard effectiveLimit > 0 else { return spent > 0 ? 2.0 : 0 }
            return min(2.0, spent / effectiveLimit)
        }
        var isOverBudget: Bool { spent > effectiveLimit }
        var isWarning: Bool {
            effectiveLimit > 0 && spent / effectiveLimit >= 0.8 && !isOverBudget
        }
    }

    // MARK: - Progress (per-budget periods)

    /// Returns one BudgetProgress per active budget, sorted descending by ratio.
    func currentProgress() async throws -> [BudgetProgress] {
        let budgets = try await budgetRepo.findAll()
        guard !budgets.isEmpty else { return [] }
        let categories = try await catRepo.findOrdered()
        let categoryMap = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })

        AppLogger.app.debug("[Budget] computing progress for \(budgets.count) budget(s)")

        var results: [BudgetProgress] = []
        for budget in budgets {
            let bounds = currentPeriod(for: budget)
            let spent = try await spent(forCategory: budget.categoryId, in: bounds)
            // ponytail: carryover looks back exactly one period against the base
            // amount — no recursive chain. Good enough for the envelope habit.
            var carryover: Double = 0
            if budget.carryoverEnabled {
                let prev = previousPeriod(for: budget, currentStart: bounds.start)
                let prevSpent = try await self.spent(forCategory: budget.categoryId, in: prev)
                carryover = budget.monthlyAmount - prevSpent
            }
            let label = budget.categoryId.flatMap { categoryMap[$0]?.name } ?? "全部支出"
            AppLogger.app.debug("[Budget] '\(label)' (cat=\(budget.categoryId ?? "nil")) period=\(bounds.start)..<\(bounds.end) → spent: \(spent), limit: \(budget.monthlyAmount), carryover: \(carryover)")
            results.append(BudgetProgress(
                budget: budget,
                category: budget.categoryId.flatMap { categoryMap[$0] },
                spent: spent,
                periodStart: bounds.start,
                periodEnd: bounds.end,
                carryover: carryover
            ))
        }

        return results.sorted { $0.ratio > $1.ratio }
    }

    /// Backwards-compat alias used by older callers.
    func currentMonthProgress() async throws -> [BudgetProgress] {
        try await currentProgress()
    }

    // MARK: - Detail view: transactions in the current period

    /// All expense transactions in the budget's current period that match its
    /// category (or all expense types if `categoryId == nil`).
    func transactionsInCurrentPeriod(for budget: Budget) async throws -> [DBTransaction] {
        let bounds = currentPeriod(for: budget)
        return try await db.read { db in
            let typesIn = "(" + Array(repeating: "?", count: Self.expenseTypes.count).joined(separator: ",") + ")"
            var args: [DatabaseValueConvertible] = Self.expenseTypes
            args.append(bounds.start)
            args.append(bounds.end)
            var sql = """
                SELECT * FROM transactions
                WHERE type IN \(typesIn)
                  AND isConfirmed = 1
                  AND transactionDate >= ?
                  AND transactionDate < ?
            """
            if let categoryId = budget.categoryId {
                sql += " AND categoryId = ?"
                args.append(categoryId)
            }
            sql += " ORDER BY transactionDate DESC"
            return try DBTransaction.fetchAll(db, sql: sql, arguments: StatementArguments(args))
        }
    }

    // MARK: - Period calculation

    /// Returns `[start, end)` for the budget's current cycle. End is the next
    /// scheduled reset; start is the most recent reset.
    func currentPeriod(for budget: Budget, now: Date = Date()) -> (start: Date, end: Date) {
        let cal = Calendar.current
        let nowComponents = cal.dateComponents([.year, .month], from: now)
        let year = nowComponents.year ?? 2000
        let month = nowComponents.month ?? 1

        let thisCycleReset = resetDate(year: year, month: month, budget: budget, calendar: cal)

        if thisCycleReset > now {
            // Haven't hit this month's reset yet — period started last month
            let prevMonth = month == 1 ? 12 : month - 1
            let prevYear = month == 1 ? year - 1 : year
            let prevReset = resetDate(year: prevYear, month: prevMonth, budget: budget, calendar: cal)
            return (prevReset, thisCycleReset)
        } else {
            let nextMonth = month == 12 ? 1 : month + 1
            let nextYear = month == 12 ? year + 1 : year
            let nextReset = resetDate(year: nextYear, month: nextMonth, budget: budget, calendar: cal)
            return (thisCycleReset, nextReset)
        }
    }

    /// `[start, end)` of the cycle immediately before the current one.
    func previousPeriod(for budget: Budget, currentStart: Date) -> (start: Date, end: Date) {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: currentStart)
        let month = comps.month ?? 1
        let year = comps.year ?? 2000
        let prevMonth = month == 1 ? 12 : month - 1
        let prevYear = month == 1 ? year - 1 : year
        let prevStart = resetDate(year: prevYear, month: prevMonth, budget: budget, calendar: cal)
        return (prevStart, currentStart)
    }

    private func resetDate(year: Int, month: Int, budget: Budget, calendar: Calendar) -> Date {
        // Clamp day to the last valid day of the target month (e.g. day 31 → 28/29/30 as needed).
        let firstOfMonth = DateComponents(year: year, month: month, day: 1)
        guard let monthStart = calendar.date(from: firstOfMonth),
              let range = calendar.range(of: .day, in: .month, for: monthStart) else {
            return Date()
        }
        let validDay = min(budget.resetDayOfMonth, range.upperBound - 1)

        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = validDay
        components.hour = budget.resetHour
        components.minute = budget.resetMinute
        components.second = 0
        return calendar.date(from: components) ?? Date()
    }

    // MARK: - Spending sum

    private func spent(forCategory categoryId: String?, in bounds: (start: Date, end: Date)) async throws -> Double {
        try await db.read { db in
            let typesIn = "(" + Array(repeating: "?", count: Self.expenseTypes.count).joined(separator: ",") + ")"
            var args: [DatabaseValueConvertible] = Self.expenseTypes
            args.append(bounds.start)
            args.append(bounds.end)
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
            return row?["total"] ?? 0
        }
    }

    // MARK: - Diagnostics (DEBUG only)

    #if DEBUG
    func debugDumpTransactions() async {
        do {
            try await db.read { db in
                let rows = try Row.fetchAll(db, sql: """
                    SELECT id, categoryId, type, amount, transactionDate, isConfirmed
                    FROM transactions
                    ORDER BY transactionDate DESC
                """)
                AppLogger.app.debug("[Budget][Dump] \(rows.count) transactions in DB:")
                for row in rows {
                    let cid: String = row["categoryId"] ?? "<nil>"
                    let type: String = row["type"] ?? "?"
                    let amount: Double = row["amount"] ?? 0
                    let date: String = row["transactionDate"] ?? "?"
                    let confirmed: Int = row["isConfirmed"] ?? 0
                    AppLogger.app.debug("  cat=\(cid) type=\(type) amt=\(amount) date=\(date) confirmed=\(confirmed)")
                }
            }
        } catch {
            AppLogger.app.error("[Budget][Dump] failed: \(error.localizedDescription)")
        }
    }
    #endif
}
