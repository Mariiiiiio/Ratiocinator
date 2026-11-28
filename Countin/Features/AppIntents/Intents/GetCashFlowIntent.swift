import AppIntents
import Foundation

struct GetCashFlowIntent: AppIntent {
    static let title: LocalizedStringResource = "查詢現金流"

    static let description = IntentDescription(
        "查詢本月收入、支出、剩餘與累積盈餘。",
        categoryName: "查詢"
    )

    static let openAppWhenRun: Bool = false

    @Parameter(title: "隱藏金額", default: false)
    var hideAmounts: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("查詢本月現金流") {
            \.$hideAmounts
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        try DatabaseManager.shared.setup()

        let repo = TransactionRepository()
        async let income = repo.currentMonthIncome()
        async let expenses = repo.currentMonthExpenses()
        async let surplus = repo.cumulativeSurplus()

        let incomeValue = try await income
        let expenseValue = try await expenses
        let remainingValue = incomeValue - expenseValue
        let surplusValue = try await surplus

        let summary = """
        本月收入 \(format(incomeValue))
        本月支出 \(format(expenseValue))
        本月剩餘 \(format(remainingValue))
        累積盈餘 \(format(surplusValue))
        """

        return .result(
            value: summary,
            dialog: IntentDialog(LocalizedStringResource(stringLiteral: summary))
        )
    }

    private func format(_ amount: Double) -> String {
        hideAmounts ? "NT$****" : amount.twdString
    }
}
