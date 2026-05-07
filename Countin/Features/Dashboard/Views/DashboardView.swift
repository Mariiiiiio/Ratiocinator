import SwiftUI

struct DashboardView: View {
    @Environment(\.locale) private var locale

    @State private var vm = DashboardViewModel()
    @State private var showAddSheet = false
    @AppStorage("countin.hideSensitiveAmounts") private var hideSensitiveAmounts = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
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
                    .padding(.bottom, 88) // FAB clearance
                }
                .navigationTitle("總覽")
                .navigationBarTitleDisplayMode(.large)
                .refreshable { await vm.load() }
                .task { await vm.load() }
                .onAppear { Task { await vm.load() } }
                .onReceive(NotificationCenter.default.publisher(for: .countinTransactionsChanged)) { _ in
                    Task { await vm.load() }
                }
                .onReceive(NotificationCenter.default.publisher(for: .countinBudgetsChanged)) { _ in
                    Task { await vm.load() }
                }
                .onReceive(NotificationCenter.default.publisher(for: .countinSubscriptionsChanged)) { _ in
                    Task { await vm.load() }
                }
                .onReceive(NotificationCenter.default.publisher(for: .countinFixedIncomesChanged)) { _ in
                    Task { await vm.load() }
                }

                addButton
                    .padding(.trailing, DesignTokens.Spacing.xl)
                    .padding(.bottom, DesignTokens.Spacing.xl)
            }
            .sheet(isPresented: $showAddSheet) {
                AddTransactionView { saved in
                    if saved != nil { Task { await vm.load() } }
                }
            }
        }
    }

    private var addButton: some View {
        Button {
            HapticFeedback.soft.play()
            showAddSheet = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(
                    Circle()
                        .fill(DesignTokens.Color.accent)
                        .shadow(
                            color: DesignTokens.Shadow.elevated.color,
                            radius: DesignTokens.Shadow.elevated.radius,
                            y: DesignTokens.Shadow.elevated.y
                        )
                )
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(Text("新增交易"))
    }
}

// MARK: - Cash Flow Summary

private struct CashFlowSummaryCard: View {
    @Environment(\.locale) private var locale

    let income: Double
    let expenses: Double
    let remaining: Double
    let cumulativeSurplus: Double
    let hideAmounts: Bool
    let onTogglePrivacy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text("本月現金流")
                    .font(.headline)
                Spacer()
                Text(remaining >= 0 ? "可用餘額" : "本月超支")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(remaining >= 0 ? DesignTokens.Color.income : DesignTokens.Color.expense)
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

            Text(String.privateAmount(remaining.twdString(locale: locale), hidden: hideAmounts))
                .font(DesignTokens.Typography.amountHero(size: 34))
                .foregroundStyle(remaining >= 0 ? DesignTokens.Color.textPrimary : DesignTokens.Color.expense)
                .contentTransition(.numericText())

            HStack(spacing: DesignTokens.Spacing.sm) {
                metric(title: "收入", value: income, color: DesignTokens.Color.income, icon: "arrow.down.circle")
                metric(title: "支出", value: expenses, color: DesignTokens.Color.expense, icon: "arrow.up.circle")
            }

            Divider()

            HStack {
                Label("累積盈餘", systemImage: "sum")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Spacer()
                Text(String.privateAmount(cumulativeSurplus.twdString(locale: locale), hidden: hideAmounts))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(cumulativeSurplus >= 0 ? DesignTokens.Color.income : DesignTokens.Color.expense)
            }
        }
        .cardStyle()
    }

    private func metric(title: String, value: Double, color: Color, icon: String) -> some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(Circle().fill(color.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title))
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(String.privateAmount(value.twdString(locale: locale), hidden: hideAmounts))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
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
