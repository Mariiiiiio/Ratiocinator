import Charts
import SwiftUI

/// Daily-spending bar chart for the selected range. Uses Swift Charts BarMark.
/// Empty days are not back-filled — the chart simply skips them.
struct SpendingTrendChart: View {
    let daily: [AnalyticsService.DailyTotal]
    let timeRangeName: String

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text("\(timeRangeName)趨勢")
                    .font(.headline)
                Spacer()
                if !daily.isEmpty {
                    Text("\(daily.count) 天有支出")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
            }

            if daily.isEmpty {
                Text("此區間尚無支出")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart(daily) { entry in
                    BarMark(
                        x: .value("日期", entry.day, unit: .day),
                        y: .value("金額", entry.total)
                    )
                    .foregroundStyle(DesignTokens.Color.expense.gradient)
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
