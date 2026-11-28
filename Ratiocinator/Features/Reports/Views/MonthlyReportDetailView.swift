import SwiftUI

struct MonthlyReportDetailView: View {
    @Environment(\.locale) private var locale

    let report: MonthlyReportRecord
    var title: String?

    private var snapshot: MonthlyReportSnapshot? {
        report.snapshot
    }

    var body: some View {
        List {
            Section("摘要") {
                LabeledContent("收入", value: report.incomeTotal.twdString(locale: locale))
                LabeledContent("支出", value: report.expenseTotal.twdString(locale: locale))
                LabeledContent("結餘", value: report.surplus.twdString(locale: locale))
                LabeledContent("儲蓄率", value: "\(Int((report.savingsRate * 100).rounded()))%")
                LabeledContent("交易筆數", value: RatiocinatorL10n.itemCount(snapshot?.transactionCount ?? 0, singular: "transaction", plural: "transactions", zhUnit: "筆", locale: locale))
            }

            Section("數據化分析") {
                ForEach(displayInsights) { insight in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: icon(for: insight.kind))
                                .foregroundStyle(color(for: insight.kind))
                            Text(insight.title)
                                .font(.subheadline.weight(.semibold))
                        }
                        Text(insight.message)
                            .font(.subheadline)
                        (Text("依據：") + Text(insight.evidence))
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            if let snapshot {
                Section("分類支出排行") {
                    ForEach(snapshot.categoryBreakdowns.prefix(8)) { item in
                        LabeledContent {
                                Text("\(item.amount.twdString(locale: locale)) · \(Int(item.percentageOfExpenses * 100))%")
                        } label: {
                            VStack(alignment: .leading) {
                                Text(item.name.localizedCategoryName(locale: locale))
                                Text(RatiocinatorL10n.itemCount(item.transactionCount, singular: "transaction", plural: "transactions", zhUnit: "筆", locale: locale))
                                    .font(.caption)
                                    .foregroundStyle(DesignTokens.Color.textSecondary)
                            }
                        }
                    }
                }

                Section("商家排行") {
                    ForEach(snapshot.topMerchants.prefix(8)) { item in
                        LabeledContent {
                            Text(item.amount.twdString(locale: locale))
                        } label: {
                            VStack(alignment: .leading) {
                                Text(item.name)
                                Text(RatiocinatorL10n.itemCount(item.transactionCount, singular: "transaction", plural: "transactions", zhUnit: "筆", locale: locale))
                                    .font(.caption)
                                    .foregroundStyle(DesignTokens.Color.textSecondary)
                            }
                        }
                    }
                }

                Section("預算依據") {
                    if snapshot.budgetStatuses.isEmpty {
                        Text("本月尚未設定預算。")
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    } else {
                        ForEach(snapshot.budgetStatuses.prefix(8)) { item in
                            LabeledContent {
                                Text("\(Int(item.ratio * 100))%")
                                    .foregroundStyle(item.isOverBudget ? DesignTokens.Color.expense : DesignTokens.Color.textPrimary)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(item.categoryName.localizedCategoryName(locale: locale))
                                    Text("\(item.spent.twdString(locale: locale)) / \(item.limit.twdString(locale: locale))")
                                        .font(.caption)
                                        .foregroundStyle(DesignTokens.Color.textSecondary)
                                }
                            }
                        }
                    }
                }

                Section("固定項目") {
                    LabeledContent("訂閱支出", value: snapshot.subscriptionExpenseTotal.twdString(locale: locale))
                    LabeledContent("固定收入預計", value: snapshot.fixedIncomeExpectedTotal.twdString(locale: locale))
                    LabeledContent("固定收入已入帳", value: snapshot.fixedIncomePostedTotal.twdString(locale: locale))
                }
            }
        }
        .navigationTitle(title ?? report.displayTitle(locale: locale))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func icon(for kind: MonthlyReportInsight.Kind) -> String {
        switch kind {
        case .positive: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .neutral: return "info.circle.fill"
        }
    }

    private func color(for kind: MonthlyReportInsight.Kind) -> Color {
        switch kind {
        case .positive: return DesignTokens.Color.income
        case .warning: return DesignTokens.Color.warning
        case .neutral: return DesignTokens.Color.accent
        }
    }

    private var displayInsights: [MonthlyReportInsight] {
        guard locale.ratiocinatorUsesEnglish, let snapshot else {
            return report.insights
        }
        return MonthlyReportInsightEngine.makeInsights(report: report, snapshot: snapshot)
    }
}
