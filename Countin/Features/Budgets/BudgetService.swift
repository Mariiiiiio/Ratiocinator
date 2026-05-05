import Foundation
@preconcurrency import GRDB

/// Read-side aggregation for budgets. Composes Budget + Category + this-month
/// spending into a `BudgetProgress` snapshot the UI can render directly.
final class BudgetService: @unchecked Sendable {

    static let shared = BudgetService()

    private let db: DatabaseManager
    private let budgetRepo: BudgetRepository
    private let catRepo: CategoryRepository
    private static let expenseTypes = ["expense", "creditCardCharge", "fee"]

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

        var id: String { budget.id }
        var ratio: Double {
            guard budget.monthlyAmount > 0 else { return 0 }
            return min(2.0, spent / budget.monthlyAmount)
        }
        var isOverBudget: Bool { spent > budget.monthlyAmount }
        var isWarning: Bool {
            spent / budget.monthlyAmount >= 0.8 && !isOverBudget
        }
    }

    /// Returns one BudgetProgress per active budget, sorted descending by ratio
    /// (over-budget items appear first so the user notices them).
    func currentMonthProgress() async throws -> [BudgetProgress] {
        let budgets = try await budgetRepo.findAll()
        guard !budgets.isEmpty else { return [] }
        let categories = try await catRepo.findOrdered()
        let categoryMap = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })

        let monthBounds = currentMonthBounds()

        var results: [BudgetProgress] = []
        for budget in budgets {
            let spent = try await spent(forCategory: budget.categoryId, in: monthBounds)
            results.append(BudgetProgress(
                budget: budget,
                category: budget.categoryId.flatMap { categoryMap[$0] },
                spent: spent
            ))
        }

        return results.sorted { $0.ratio > $1.ratio }
    }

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

    private func currentMonthBounds() -> (start: Date, end: Date) {
        let cal = Calendar.current
        let now = Date()
        let interval = cal.dateInterval(of: .month, for: now)!
        return (interval.start, interval.end)
    }
}
