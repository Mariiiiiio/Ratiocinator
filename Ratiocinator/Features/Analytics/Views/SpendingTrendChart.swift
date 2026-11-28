import Charts
import SwiftUI

/// Daily-spending bar chart for the selected range. Uses Swift Charts BarMark.
/// Empty days are not back-filled — the chart simply skips them.
struct SpendingTrendChart: View {
    @Environment(\.locale) private var locale

    let daily: [AnalyticsService.DailyTotal]
    let timeRangeName: String
    var tint: Color = DesignTokens.Color.expense
    var isIncome: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text(locale.ratiocinatorUsesEnglish ? "\(timeRangeName) Trend" : "\(timeRangeName)趨勢")
                    .font(.headline)
                Spacer()
                if !daily.isEmpty {
                    Text(locale.ratiocinatorUsesEnglish
                         ? "\(daily.count) \(isIncome ? "income" : "spending") days"
                         : "\(daily.count) 天有\(isIncome ? "收入" : "支出")")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
            }

            if daily.isEmpty {
                Text(isIncome ? "此區間尚無收入" : "此區間尚無支出")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart(daily) { entry in
                    BarMark(
                        x: .value("Date", entry.day, unit: .day),
                        y: .value("Amount", entry.total)
                    )
                    .foregroundStyle(tint.gradient)
                    .cornerRadius(3)
                }
                .frame(height: 140)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { value in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                            .font(.caption2)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisValueLabel()
                            .font(.caption2)
                    }
                }
            }
        }
        .cardStyle()
    }
}
