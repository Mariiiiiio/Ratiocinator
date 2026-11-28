import Foundation

enum MonthlyReportInsightEngine {
    static func makeInsights(
        report: MonthlyReportRecord,
        snapshot: MonthlyReportSnapshot
    ) -> [MonthlyReportInsight] {
        if AppLanguage.currentLocale.ratiocinatorUsesEnglish {
            return makeEnglishInsights(report: report, snapshot: snapshot)
        }

        var insights: [MonthlyReportInsight] = []

        let savingsPercent = Int((report.savingsRate * 100).rounded())
        if report.surplus >= 0 {
            insights.append(MonthlyReportInsight(
                kind: .positive,
                title: "本月保有正現金流",
                message: "本月結餘 \(report.surplus.twdString)，儲蓄率 \(savingsPercent)%。",
                evidence: "收入 \(report.incomeTotal.twdString) − 支出 \(report.expenseTotal.twdString) = \(report.surplus.twdString)"
            ))
        } else {
            insights.append(MonthlyReportInsight(
                kind: .warning,
                title: "本月現金流為負",
                message: "本月超支 \(abs(report.surplus).twdString)，建議檢查前三大支出分類。",
                evidence: "收入 \(report.incomeTotal.twdString)，支出 \(report.expenseTotal.twdString)"
            ))
        }

        let expenseChange = report.expenseTotal - report.previousExpenseTotal
        if report.previousExpenseTotal > 0 {
            let pct = expenseChange / report.previousExpenseTotal
            if pct >= 0.2 {
                insights.append(MonthlyReportInsight(
                    kind: .warning,
                    title: "支出較上月明顯增加",
                    message: "本月支出比上月增加 \(expenseChange.twdString)，增加幅度 \(Int(pct * 100))%。",
                    evidence: "本月 \(report.expenseTotal.twdString)，上月 \(report.previousExpenseTotal.twdString)"
                ))
            } else if pct <= -0.1 {
                insights.append(MonthlyReportInsight(
                    kind: .positive,
                    title: "支出較上月下降",
                    message: "本月支出比上月減少 \(abs(expenseChange).twdString)，下降幅度 \(Int(abs(pct) * 100))%。",
                    evidence: "本月 \(report.expenseTotal.twdString)，上月 \(report.previousExpenseTotal.twdString)"
                ))
            }
        }

        if let top = snapshot.categoryBreakdowns.first, report.expenseTotal > 0 {
            let pct = Int((top.percentageOfExpenses * 100).rounded())
            let kind: MonthlyReportInsight.Kind = top.percentageOfExpenses >= 0.4 ? .warning : .neutral
            insights.append(MonthlyReportInsight(
                kind: kind,
                title: "最大支出分類：\(top.name)",
                message: "\(top.name) 本月支出 \(top.amount.twdString)，佔總支出 \(pct)%。",
                evidence: "\(top.transactionCount) 筆交易，總支出基準 \(report.expenseTotal.twdString)"
            ))
        }

        if report.expenseTotal > 0, snapshot.subscriptionExpenseTotal > 0 {
            let ratio = snapshot.subscriptionExpenseTotal / report.expenseTotal
            if ratio >= 0.15 {
                insights.append(MonthlyReportInsight(
                    kind: .warning,
                    title: "訂閱支出占比較高",
                    message: "訂閱支出佔本月支出 \(Int(ratio * 100))%，可檢查是否仍都在使用。",
                    evidence: "訂閱 \(snapshot.subscriptionExpenseTotal.twdString) / 總支出 \(report.expenseTotal.twdString)"
                ))
            } else {
                insights.append(MonthlyReportInsight(
                    kind: .neutral,
                    title: "訂閱支出占比",
                    message: "訂閱支出佔本月支出 \(Int(ratio * 100))%。",
                    evidence: "訂閱 \(snapshot.subscriptionExpenseTotal.twdString) / 總支出 \(report.expenseTotal.twdString)"
                ))
            }
        }

        let overBudgets = snapshot.budgetStatuses.filter(\.isOverBudget)
        if !overBudgets.isEmpty {
            let worst = overBudgets.max { $0.ratio < $1.ratio }
            insights.append(MonthlyReportInsight(
                kind: .warning,
                title: "有 \(overBudgets.count) 個預算超支",
                message: worst.map { "\($0.categoryName) 超支 \(($0.spent - $0.limit).twdString)，使用率 \(Int($0.ratio * 100))%。" }
                    ?? "本月有預算超支。",
                evidence: overBudgets.map { "\($0.categoryName): \($0.spent.twdString) / \($0.limit.twdString)" }
                    .joined(separator: "；")
            ))
        }

        if snapshot.fixedIncomeExpectedTotal > 0 {
            let postedRatio = snapshot.fixedIncomePostedTotal / snapshot.fixedIncomeExpectedTotal
            if postedRatio < 0.95 {
                insights.append(MonthlyReportInsight(
                    kind: .warning,
                    title: "固定收入入帳未完整",
                    message: "固定收入已入帳 \(Int(postedRatio * 100))%，建議確認是否漏記。",
                    evidence: "已入帳 \(snapshot.fixedIncomePostedTotal.twdString) / 預計 \(snapshot.fixedIncomeExpectedTotal.twdString)"
                ))
            }
        }

        return Array(insights.prefix(6))
    }

    private static func makeEnglishInsights(
        report: MonthlyReportRecord,
        snapshot: MonthlyReportSnapshot
    ) -> [MonthlyReportInsight] {
        var insights: [MonthlyReportInsight] = []

        let savingsPercent = Int((report.savingsRate * 100).rounded())
        if report.surplus >= 0 {
            insights.append(MonthlyReportInsight(
                kind: .positive,
                title: "Positive cash flow this month",
                message: "You kept \(report.surplus.twdString) after expenses, with a \(savingsPercent)% savings rate.",
                evidence: "Income \(report.incomeTotal.twdString) - expenses \(report.expenseTotal.twdString) = \(report.surplus.twdString)"
            ))
        } else {
            insights.append(MonthlyReportInsight(
                kind: .warning,
                title: "Negative cash flow this month",
                message: "You overspent by \(abs(report.surplus).twdString). Review the top spending categories first.",
                evidence: "Income \(report.incomeTotal.twdString), expenses \(report.expenseTotal.twdString)"
            ))
        }

        let expenseChange = report.expenseTotal - report.previousExpenseTotal
        if report.previousExpenseTotal > 0 {
            let pct = expenseChange / report.previousExpenseTotal
            if pct >= 0.2 {
                insights.append(MonthlyReportInsight(
                    kind: .warning,
                    title: "Expenses increased significantly",
                    message: "Expenses rose by \(expenseChange.twdString), up \(Int(pct * 100))% from the previous month.",
                    evidence: "This month \(report.expenseTotal.twdString), previous month \(report.previousExpenseTotal.twdString)"
                ))
            } else if pct <= -0.1 {
                insights.append(MonthlyReportInsight(
                    kind: .positive,
                    title: "Expenses decreased",
                    message: "Expenses fell by \(abs(expenseChange).twdString), down \(Int(abs(pct) * 100))% from the previous month.",
                    evidence: "This month \(report.expenseTotal.twdString), previous month \(report.previousExpenseTotal.twdString)"
                ))
            }
        }

        if let top = snapshot.categoryBreakdowns.first, report.expenseTotal > 0 {
            let pct = Int((top.percentageOfExpenses * 100).rounded())
            let kind: MonthlyReportInsight.Kind = top.percentageOfExpenses >= 0.4 ? .warning : .neutral
            let name = top.name.localizedCategoryName(locale: AppLanguage.currentLocale)
            insights.append(MonthlyReportInsight(
                kind: kind,
                title: "Largest category: \(name)",
                message: "\(name) totaled \(top.amount.twdString), or \(pct)% of all expenses.",
                evidence: "\(top.transactionCount) transactions, based on total expenses of \(report.expenseTotal.twdString)"
            ))
        }

        if report.expenseTotal > 0, snapshot.subscriptionExpenseTotal > 0 {
            let ratio = snapshot.subscriptionExpenseTotal / report.expenseTotal
            insights.append(MonthlyReportInsight(
                kind: ratio >= 0.15 ? .warning : .neutral,
                title: ratio >= 0.15 ? "Subscription share is high" : "Subscription share",
                message: "Subscriptions made up \(Int(ratio * 100))% of this month's expenses.",
                evidence: "Subscriptions \(snapshot.subscriptionExpenseTotal.twdString) / total expenses \(report.expenseTotal.twdString)"
            ))
        }

        let overBudgets = snapshot.budgetStatuses.filter(\.isOverBudget)
        if !overBudgets.isEmpty {
            let worst = overBudgets.max { $0.ratio < $1.ratio }
            insights.append(MonthlyReportInsight(
                kind: .warning,
                title: "\(overBudgets.count) budgets are over limit",
                message: worst.map {
                    let name = $0.categoryName.localizedCategoryName(locale: AppLanguage.currentLocale)
                    return "\(name) is over by \(($0.spent - $0.limit).twdString), usage \(Int($0.ratio * 100))%."
                } ?? "Some budgets are over limit this month.",
                evidence: overBudgets.map {
                    "\($0.categoryName.localizedCategoryName(locale: AppLanguage.currentLocale)): \($0.spent.twdString) / \($0.limit.twdString)"
                }.joined(separator: "; ")
            ))
        }

        if snapshot.fixedIncomeExpectedTotal > 0 {
            let postedRatio = snapshot.fixedIncomePostedTotal / snapshot.fixedIncomeExpectedTotal
            if postedRatio < 0.95 {
                insights.append(MonthlyReportInsight(
                    kind: .warning,
                    title: "Fixed income is not fully posted",
                    message: "Only \(Int(postedRatio * 100))% of expected fixed income has been posted. Check for missing income entries.",
                    evidence: "Posted \(snapshot.fixedIncomePostedTotal.twdString) / expected \(snapshot.fixedIncomeExpectedTotal.twdString)"
                ))
            }
        }

        return Array(insights.prefix(6))
    }
}
