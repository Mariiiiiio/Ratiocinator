import AppIntents
import Foundation
@preconcurrency import GRDB

/// "本月在餐飲花了多少？" — Siri reads back the total spend for a time range,
/// optionally filtered by a category.
struct QuerySpendingIntent: AppIntent {
    static let title: LocalizedStringResource = "查詢支出"

    static let description = IntentDescription(
        "詢問特定時間或分類的支出總額。",
        categoryName: "記帳"
    )

    static let openAppWhenRun: Bool = false

    @Parameter(title: "時間", default: .thisMonth)
    var timeRange: SiriTimeRange

    @Parameter(title: "分類")
    var category: TransactionCategoryEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("查詢 \(\.$timeRange) 的支出") {
            \.$category
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Double> {
        try DatabaseManager.shared.setup()

        let bounds = timeRange.dateRange
        let total = try await fetchTotal(start: bounds.start, end: bounds.end, categoryId: category?.id)

        let amountText = Int(total).formatted()
        let categoryText = category.map { "在「\($0.name)」" } ?? ""
        let timeText = timeRange.displayName
        let dialog = "\(timeText)\(categoryText)總支出為 NT$\(amountText)"
        return .result(value: total, dialog: IntentDialog(LocalizedStringResource(stringLiteral: dialog)))
    }

    private func fetchTotal(start: Date, end: Date, categoryId: String?) async throws -> Double {
        try await DatabaseManager.shared.read { db in
            let types = ["expense", "creditCardCharge", "fee"]
            let typesIn = "(" + Array(repeating: "?", count: types.count).joined(separator: ",") + ")"
            var args: [DatabaseValueConvertible] = types
            args.append(start)
            args.append(end)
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
}
