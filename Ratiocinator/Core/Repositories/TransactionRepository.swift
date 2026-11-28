import Foundation
import GRDB
import WidgetKit

final class TransactionRepository: Repository, @unchecked Sendable {
    typealias Model = DBTransaction

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    // MARK: - Sync hooks (override Repository defaults to enqueue CloudKit pushes)

    func create(_ model: DBTransaction) async throws -> DBTransaction {
        try await db.write { db in
            try model.insert(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .transaction,
            rowId: model.id,
            table: "transactions"
        )
        await BudgetNotificationService.shared.checkBudgetsAfterTransaction(categoryId: model.categoryId)
        Self.postTransactionsChanged(object: model.id)
        return model
    }

    func update(_ model: DBTransaction) async throws -> DBTransaction {
        try await db.write { db in
            try model.update(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .transaction,
            rowId: model.id,
            table: "transactions"
        )
        await BudgetNotificationService.shared.checkBudgetsAfterTransaction(categoryId: model.categoryId)
        Self.postTransactionsChanged(object: model.id)
        return model
    }

    func delete(_ id: String) async throws {
        try await db.write { db in
            _ = try DBTransaction.deleteOne(db, key: id)
        }
        await CloudKitSyncEngine.shared.enqueueDelete(
            recordType: .transaction,
            rowId: id
        )
        Self.postTransactionsChanged(object: id)
    }

    /// SwiftUI views observe `.ratiocinatorTransactionsChanged` via `.onReceive`; if we
    /// post from the background pool, their state updates fire off-main and
    /// SwiftUI warns. Always deliver the notification from the main queue.
    private static func postTransactionsChanged(object: String) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async {
                postTransactionsChanged(object: object)
            }
            return
        }

        NotificationCenter.default.post(name: .ratiocinatorTransactionsChanged, object: object)
        WidgetCenter.shared.reloadTimelines(ofKind: "RatiocinatorWidget")
    }

    // MARK: - Filtered query (TransactionListView)

    /// Confirmed transactions with optional date, category, type and keyword
    /// filters. Pass nil to skip a filter dimension. `search` matches
    /// merchantName / description / items case-insensitively.
    func findFiltered(
        from start: Date?,
        to end: Date?,
        categoryId: String?,
        types: [String]? = nil,
        search: String? = nil,
        tag: String? = nil,
        limit: Int = 50,
        offset: Int = 0
    ) async throws -> [DBTransaction] {
        try await db.read { db in
            var sql = "SELECT * FROM transactions WHERE isConfirmed = 1"
            var args: [DatabaseValueConvertible] = []
            if let start {
                sql += " AND transactionDate >= ?"
                args.append(start)
            }
            if let end {
                sql += " AND transactionDate < ?"
                args.append(end)
            }
            if let categoryId {
                sql += " AND categoryId = ?"
                args.append(categoryId)
            }
            if let types, !types.isEmpty {
                let placeholders = types.map { _ in "?" }.joined(separator: ",")
                sql += " AND type IN (\(placeholders))"
                args.append(contentsOf: types)
            }
            if let search, !search.isEmpty {
                let escaped = search
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "%", with: "\\%")
                    .replacingOccurrences(of: "_", with: "\\_")
                let pattern = "%\(escaped)%"
                sql += #" AND (merchantName LIKE ? ESCAPE '\' OR description LIKE ? ESCAPE '\' OR items LIKE ? ESCAPE '\')"#
                args.append(contentsOf: [pattern, pattern, pattern])
            }
            if let tag, !tag.isEmpty {
                // tagsJson is a JSON string array — match the quoted element.
                let escaped = tag
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "%", with: "\\%")
                    .replacingOccurrences(of: "_", with: "\\_")
                sql += #" AND tagsJson LIKE ? ESCAPE '\'"#
                args.append("%\"\(escaped)\"%")
            }
            sql += " ORDER BY transactionDate DESC LIMIT ? OFFSET ?"
            args.append(limit)
            args.append(offset)
            return try DBTransaction.fetchAll(db, sql: sql, arguments: StatementArguments(args))
        }
    }

    // MARK: - Queries

    func findByDateRange(from start: Date, to end: Date, accountId: String? = nil) async throws -> [DBTransaction] {
        try await db.read { db in
            var request = DBTransaction
                .filter(Column("transactionDate") >= start)
                .filter(Column("transactionDate") <= end)
                .order(Column("transactionDate").desc)
            if let accountId {
                request = request.filter(Column("accountId") == accountId)
            }
            return try request.fetchAll(db)
        }
    }

    func findConfirmed(limit: Int = 50, offset: Int = 0) async throws -> [DBTransaction] {
        try await db.read { db in
            try DBTransaction
                .filter(Column("isConfirmed") == true)
                .order(Column("transactionDate").desc)
                .limit(limit, offset: offset)
                .fetchAll(db)
        }
    }

    func findByContentHash(_ hash: String) async throws -> DBTransaction? {
        try await db.read { db in
            try DBTransaction
                .filter(Column("contentHash") == hash)
                .fetchOne(db)
        }
    }

    func monthlyTotal(year: Int, month: Int, types: [TransactionType]) async throws -> Double {
        try await db.read { db in
            let calendar = Calendar.current
            var components = DateComponents()
            components.year = year
            components.month = month
            components.day = 1
            guard let start = calendar.date(from: components),
                  let end = calendar.date(byAdding: .month, value: 1, to: start)
            else { return 0 }

            let typeValues = types.map(\.rawValue)
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT COALESCE(SUM(amount), 0) as total
                    FROM transactions
                    WHERE transactionDate >= ?
                      AND transactionDate < ?
                      AND type IN (\(typeValues.map { "'\($0)'" }.joined(separator: ",")))
                      AND isConfirmed = 1
                """,
                arguments: [start, end]
            )
            return rows.first?["total"] ?? 0
        }
    }

    func currentMonthExpenses() async throws -> Double {
        let now = Date()
        let cal = Calendar.current
        return try await monthlyTotal(
            year: cal.component(.year, from: now),
            month: cal.component(.month, from: now),
            types: [.expense, .creditCardCharge]
        )
    }

    func currentMonthIncome() async throws -> Double {
        let now = Date()
        let cal = Calendar.current
        return try await monthlyTotal(
            year: cal.component(.year, from: now),
            month: cal.component(.month, from: now),
            types: [.income, .refund]
        )
    }

    func cumulativeSurplus() async throws -> Double {
        try await db.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT
                      COALESCE(SUM(CASE
                        WHEN type IN ('income','refund') THEN amount
                        ELSE 0
                      END), 0) as incomeTotal,
                      COALESCE(SUM(CASE
                        WHEN type IN ('expense','creditCardCharge','fee') THEN amount
                        ELSE 0
                      END), 0) as expenseTotal,
                      COALESCE(SUM(CASE
                        WHEN type = 'balanceAdjustment' AND direction = 'credit' THEN amount
                        WHEN type = 'balanceAdjustment' AND direction = 'debit'  THEN -amount
                        ELSE 0
                      END), 0) as adjustmentNet,
                      COALESCE(SUM(CASE
                        WHEN type = 'investmentWithdraw' THEN amount
                        WHEN type = 'investmentDeposit'  THEN -amount
                        ELSE 0
                      END), 0) as transferNet
                    FROM transactions
                    WHERE isConfirmed = 1
                """
            )
            let incomeTotal = rows.first?["incomeTotal"] as? Double ?? 0
            let expenseTotal = rows.first?["expenseTotal"] as? Double ?? 0
            let adjustmentNet = rows.first?["adjustmentNet"] as? Double ?? 0
            // 內部轉帳：轉入理財(investmentDeposit) 減少記帳餘額；轉回記帳(investmentWithdraw) 增加。
            let transferNet = rows.first?["transferNet"] as? Double ?? 0
            return incomeTotal - expenseTotal + adjustmentNet + transferNet
        }
    }

    /// Average daily spend over the trailing `days` calendar window (expense
    /// types only), with the top 5% largest single transactions trimmed so a
    /// one-off big purchase doesn't inflate the "daily living" burn rate for
    /// two months. Rows whose description is in `excluding` are skipped —
    /// used to leave out subscription auto-billed charges that the cash-flow
    /// projection already models as scheduled events.
    func averageDailyExpense(days: Int = 60, excluding descriptions: [String] = [], now: Date = Date()) async throws -> Double {
        guard days > 0 else { return 0 }
        let amounts: [Double] = try await db.read { db in
            let start = Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now
            var sql = """
                SELECT amount
                FROM transactions
                WHERE isConfirmed = 1
                  AND type IN ('expense','creditCardCharge','fee')
                  AND transactionDate >= ? AND transactionDate < ?
            """
            var args: [DatabaseValueConvertible] = [start, now]
            if !descriptions.isEmpty {
                let placeholders = descriptions.map { _ in "?" }.joined(separator: ",")
                sql += " AND (description IS NULL OR description NOT IN (\(placeholders)))"
                args.append(contentsOf: descriptions)
            }
            return try Double.fetchAll(db, sql: sql, arguments: StatementArguments(args))
        }
        return Self.trimmedDailyAverage(amounts: amounts, days: days)
    }

    /// Distinct tags across recent transactions, most recently used first.
    func recentTags(limit: Int = 20) async throws -> [String] {
        let jsons: [String] = try await db.read { db in
            try String.fetchAll(
                db,
                sql: """
                    SELECT tagsJson FROM transactions
                    WHERE tagsJson IS NOT NULL AND tagsJson <> ''
                    ORDER BY transactionDate DESC
                    LIMIT 100
                """
            )
        }
        var seen = Set<String>()
        var result: [String] = []
        for json in jsons {
            guard let data = json.data(using: .utf8),
                  let tags = try? JSONDecoder().decode([String].self, from: data) else { continue }
            for tag in tags where !seen.contains(tag) {
                seen.insert(tag)
                result.append(tag)
                if result.count >= limit { return result }
            }
        }
        return result
    }

    /// Pure: sum of amounts with the ceil(5%) largest dropped, divided by days.
    /// Fewer than 20 samples → no trimming (dropping "the largest" of a handful
    /// of entries would erase real spending, not outliers).
    static func trimmedDailyAverage(amounts: [Double], days: Int) -> Double {
        guard days > 0, !amounts.isEmpty else { return 0 }
        let dropCount = amounts.count >= 20
            ? Int((Double(amounts.count) * 0.05).rounded(.up))
            : 0
        let kept = amounts.sorted().dropLast(dropCount)
        return kept.reduce(0, +) / Double(days)
    }

    func findPotentialDuplicates(
        amount: Double,
        date: Date,
        windowSeconds: TimeInterval = 300,
        bankCode: String? = nil
    ) async throws -> [DBTransaction] {
        try await db.read { db in
            let start = date.addingTimeInterval(-windowSeconds)
            let end = date.addingTimeInterval(windowSeconds)
            var request = DBTransaction
                .filter(Column("amount") == amount)
                .filter(Column("transactionDate") >= start)
                .filter(Column("transactionDate") <= end)
            if let bankCode {
                request = request.filter(Column("bankCode") == bankCode)
            }
            return try request.fetchAll(db)
        }
    }

    func dailySpendingThisMonth() async throws -> [(date: String, total: Double)] {
        try await db.read { db in
            let now = Date()
            let cal = Calendar.current
            var comps = DateComponents()
            comps.year = cal.component(.year, from: now)
            comps.month = cal.component(.month, from: now)
            comps.day = 1
            guard let start = cal.date(from: comps),
                  let end = cal.date(byAdding: .month, value: 1, to: start)
            else { return [] }

            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT strftime('%Y-%m-%d', transactionDate) as day,
                           SUM(amount) as total
                    FROM transactions
                    WHERE transactionDate >= ?
                      AND transactionDate < ?
                      AND type IN ('expense','creditCardCharge')
                      AND isConfirmed = 1
                    GROUP BY day
                    ORDER BY day
                """,
                arguments: [start, end]
            )
            return rows.map { ($0["day"] as? String ?? "", $0["total"] as? Double ?? 0) }
        }
    }
}
