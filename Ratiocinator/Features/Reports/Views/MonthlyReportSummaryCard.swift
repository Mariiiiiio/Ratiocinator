import SwiftUI

struct MonthlyReportSummaryCard: View {
    @Environment(\.locale) private var locale

    let report: MonthlyReportRecord
    var title: String = "最新月報"
    var subtitle: String?
    var detailTitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(title))
                        .font(.headline)
                    if let subtitle {
                        Text(LocalizedStringKey(subtitle))
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    } else {
                        Text(report.displayTitle(locale: locale))
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                }
                Spacer()
                NavigationLink {
                    MonthlyReportDetailView(report: report, title: detailTitle)
                } label: {
                    HStack(spacing: 2) {
                        Text("查看")
                            .font(.subheadline)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                    }
                    .foregroundStyle(DesignTokens.Color.accent)
                }
            }

            HStack(spacing: DesignTokens.Spacing.sm) {
                metric("收入", value: report.incomeTotal, color: DesignTokens.Color.income)
                metric("支出", value: report.expenseTotal, color: DesignTokens.Color.expense)
                metric("結餘", value: report.surplus, color: report.surplus >= 0 ? DesignTokens.Color.income : DesignTokens.Color.expense)
            }

            if let first = displayInsights.first {
                VStack(alignment: .leading, spacing: 4) {
                    Text(first.title)
                        .font(.subheadline.weight(.semibold))
                    Text(first.message)
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    (Text("依據：") + Text(first.evidence))
                        .font(.caption2)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
                .padding(DesignTokens.Spacing.sm)
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input, style: .continuous))
            }
        }
        .cardStyle()
    }

    private func metric(_ title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(LocalizedStringKey(title))
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Text(value.compactTWD(locale: locale))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.sm)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input, style: .continuous))
    }

    private var displayInsights: [MonthlyReportInsight] {
        guard locale.ratiocinatorUsesEnglish, let snapshot = report.snapshot else {
            return report.insights
        }
        return MonthlyReportInsightEngine.makeInsights(report: report, snapshot: snapshot)
    }
}
