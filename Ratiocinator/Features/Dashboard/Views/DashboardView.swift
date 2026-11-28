import SwiftUI

struct DashboardView: View {
    @Environment(\.locale) private var locale

    @State private var vm = DashboardViewModel()
    @AppStorage("ratiocinator.hideSensitiveAmounts") private var hideSensitiveAmounts = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: DesignTokens.Spacing.lg) {
                    CashFlowSummaryCard(
                        income: vm.monthlyIncome,
                        expenses: vm.monthlyExpenses,
                        remaining: vm.remainingThisMonth,
                        cumulativeSurplus: vm.cumulativeSurplus,
                        hideAmounts: hideSensitiveAmounts,
                        onTogglePrivacy: { hideSensitiveAmounts.toggle() }
                    )
                    .padding(.horizontal, DesignTokens.Spacing.lg)

                    LoanSummaryCard(
                        receivable: vm.loanReceivable,
                        payable: vm.loanPayable,
                        outstandingLoans: vm.outstandingLoans
                    )
                    .padding(.horizontal, DesignTokens.Spacing.lg)

                    BudgetSummaryCard(progresses: vm.budgetProgresses)
                        .padding(.horizontal, DesignTokens.Spacing.lg)

                    FixedIncomeSummaryCard(
                        incomes: vm.fixedIncomes,
                        monthlyTotal: vm.fixedIncomeMonthlyTotal,
                        hideAmounts: hideSensitiveAmounts,
                        onTogglePrivacy: { hideSensitiveAmounts.toggle() }
                    )
                    .padding(.horizontal, DesignTokens.Spacing.lg)

                    SubscriptionSummaryCard(
                        subscriptions: vm.subscriptions,
                        monthlyTotal: vm.subscriptionMonthlyTotal
                    )
                    .padding(.horizontal, DesignTokens.Spacing.lg)

                    RecentTransactionsView(
                        transactions: vm.recentTransactions,
                        categoryMap: vm.categoriesById
                    )
                    .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.vertical, DesignTokens.Spacing.lg)
            }
            .navigationTitle("總覽")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await vm.load() }
            .task { await vm.load() }
            .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorTransactionsChanged)) { _ in
                Task { await vm.load() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorBudgetsChanged)) { _ in
                Task { await vm.load() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorSubscriptionsChanged)) { _ in
                Task { await vm.load() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorFixedIncomesChanged)) { _ in
                Task { await vm.load() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorLoansChanged)) { _ in
                Task { await vm.load() }
            }
        }
    }
}

// MARK: - Cash Flow Summary

private struct CashFlowSummaryCard: View {
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let income: Double
    let expenses: Double
    let remaining: Double
    let cumulativeSurplus: Double
    let hideAmounts: Bool
    let onTogglePrivacy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text(locale.ratiocinatorUsesEnglish ? "Current Balance" : "目前餘額")
                    .font(.headline)
                Spacer()
                Button(action: onTogglePrivacy) {
                    Image(systemName: hideAmounts ? "eye.slash" : "eye")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(DesignTokens.Color.surfaceElevated))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(LocalizedStringKey(hideAmounts ? "顯示金額" : "隱藏金額")))
            }

            // Headline = running balance (reconciled by 帳務校正), not this month's flow.
            Text(String.privateAmount(cumulativeSurplus.twdString(locale: locale), hidden: hideAmounts))
                .font(DesignTokens.Typography.amountHero(size: 34))
                .foregroundStyle(cumulativeSurplus >= 0 ? DesignTokens.Color.textPrimary : DesignTokens.Color.expense)
                .contentTransition(.numericText())

            metricsRow

            Divider()

            HStack {
                Label(locale.ratiocinatorUsesEnglish ? "This month's net" : "本月結餘", systemImage: "calendar")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Spacer()
                Text(String.privateAmount(remaining.twdString(locale: locale), hidden: hideAmounts))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(remaining >= 0 ? DesignTokens.Color.income : DesignTokens.Color.expense)
            }
        }
        .cardStyle()
    }

    // Side-by-side normally; stacked at accessibility text sizes so the amounts
    // aren't truncated in two narrow columns.
    @ViewBuilder private var metricsRow: some View {
        if dynamicTypeSize >= .accessibility1 {
            VStack(spacing: DesignTokens.Spacing.sm) { incomeExpenseChips }
        } else {
            HStack(spacing: DesignTokens.Spacing.sm) { incomeExpenseChips }
        }
    }

    @ViewBuilder private var incomeExpenseChips: some View {
        metric(title: locale.ratiocinatorUsesEnglish ? "Income" : "本月收入", value: income, color: DesignTokens.Color.income, icon: "arrow.down.circle")
        metric(title: locale.ratiocinatorUsesEnglish ? "Expenses" : "本月支出", value: expenses, color: DesignTokens.Color.expense, icon: "arrow.up.circle")
    }

    private func metric(title: String, value: Double, color: Color, icon: String) -> some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(Circle().fill(color.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(String.privateAmount(value.twdString(locale: locale), hidden: hideAmounts))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            Spacer(minLength: 0)
        }
        .padding(DesignTokens.Spacing.sm)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input, style: .continuous))
    }
}

// MARK: - Recent Transactions

struct RecentTransactionsView: View {
    let transactions: [DBTransaction]
    let categoryMap: [String: Category]

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text("最近交易")
                    .font(.headline)
                Spacer()
                NavigationLink("查看全部") {
                    TransactionListView()
                }
                .font(.subheadline)
            }

            if transactions.isEmpty {
                Text("尚無交易記錄")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .padding(.vertical, DesignTokens.Spacing.lg)
                    .frame(maxWidth: .infinity)
            } else {
                ForEach(transactions) { transaction in
                    NavigationLink(destination: TransactionDetailView(transaction: transaction)) {
                        TransactionRowView(
                            transaction: transaction,
                            category: transaction.categoryId.flatMap { categoryMap[$0] },
                            showsDate: true,
                            showsTime: true
                        )
                    }
                    .buttonStyle(.plain)

                    if transaction.id != transactions.last?.id {
                        Divider()
                    }
                }
            }
        }
        .cardStyle()
    }
}
