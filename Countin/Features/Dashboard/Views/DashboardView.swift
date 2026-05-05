import SwiftUI
import Charts

struct DashboardView: View {
    @State private var vm = DashboardViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    MonthlySpendingCard(
                        expenses: vm.monthlyExpenses,
                        dailyData: vm.dailySpending
                    )
                    .padding(.horizontal)

                    RecentTransactionsView(transactions: vm.recentTransactions)
                        .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .navigationTitle("總覽")
            .navigationBarTitleDisplayMode(.large)
            .refreshable { await vm.load() }
            .task { await vm.load() }
        }
    }
}

// MARK: - Monthly Spending Card

struct MonthlySpendingCard: View {
    let expenses: Double
    let dailyData: [(date: String, total: Double)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Date().yearMonthString + " 支出")
                        .font(.headline)
                    Text(expenses.twdString)
                        .font(.title2.weight(.bold))
                        .foregroundColor(AppConstants.Colors.expense)
                }
                Spacer()
            }

            if !dailyData.isEmpty {
                Chart {
                    ForEach(dailyData, id: \.date) { entry in
                        BarMark(
                            x: .value("日期", entry.date),
                            y: .value("金額", entry.total)
                        )
                        .foregroundStyle(AppConstants.Colors.expense.opacity(0.7))
                        .cornerRadius(4)
                    }
                }
                .frame(height: 100)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
            } else {
                Text("本月尚無消費記錄")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(height: 80)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(20)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Recent Transactions

struct RecentTransactionsView: View {
    let transactions: [DBTransaction]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                    .foregroundColor(.secondary)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity)
            } else {
                ForEach(transactions) { transaction in
                    NavigationLink(destination: TransactionDetailView(transaction: transaction)) {
                        TransactionRowView(transaction: transaction)
                    }
                    .buttonStyle(.plain)

                    if transaction.id != transactions.last?.id {
                        Divider()
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
