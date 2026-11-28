import AppIntents
import Foundation

struct GetMonthlyReportIntent: AppIntent {
    static let title: LocalizedStringResource = "查詢月報"

    static let description = IntentDescription(
        "讀取最新月報摘要與數據化分析重點。",
        categoryName: "查詢"
    )

    static let openAppWhenRun: Bool = false

    static var parameterSummary: some ParameterSummary {
        Summary("查詢最新月報")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        try DatabaseManager.shared.setup()

        let repo = MonthlyReportRepository()
        let service = MonthlyReportService.shared
        let report: MonthlyReportRecord
        if let latest = try await repo.latest() {
            report = latest
        } else if let generated = try await service.generateIfMissingForPreviousMonth() {
            report = generated
        } else {
            let target = MonthlyReportService.previousMonthComponents()
            report = try await service.generate(year: target.year, month: target.month)
        }

        let insightText = report.insights.prefix(3)
            .map { "・\($0.title)：\($0.message)（依據：\($0.evidence)）" }
            .joined(separator: "\n")

        let summary = """
        \(report.displayTitle)
        收入 \(report.incomeTotal.twdString)，支出 \(report.expenseTotal.twdString)，結餘 \(report.surplus.twdString)，儲蓄率 \(Int(report.savingsRate * 100))%。
        \(insightText)
        """

        return .result(
            value: summary,
            dialog: IntentDialog(LocalizedStringResource(stringLiteral: summary))
        )
    }
}
