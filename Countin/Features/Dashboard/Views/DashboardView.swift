import SwiftUI
import Charts

struct DashboardView: View {
    @Environment(AppState.self) private var appState
    @State private var vm = DashboardViewModel()
    @State private var showSyncLog = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    // Sync status banner
                    SyncStatusBanner(
                        state: vm.syncState,
                        lastSyncDate: vm.lastSyncDate,
                        onSync: { Task { await triggerSync() } }
                    )
                    .padding(.horizontal)

                    // Review queue alert
                    if vm.pendingReviewCount > 0 {
                        ReviewQueueBadge(count: vm.pendingReviewCount)
                            .padding(.horizontal)
                    }

                    // Asset summary
                    AssetSummaryCard(
                        totalAssets: vm.totalAssets,
                        cashBalance: vm.cashBalance,
                        creditOutstanding: vm.creditOutstanding,
                        disposableCash: vm.disposableCash
                    )
                    .padding(.horizontal)

                    // Monthly spending
                    MonthlySpendingCard(
                        expenses: vm.monthlyExpenses,
                        dailyData: vm.dailySpending
                    )
                    .padding(.horizontal)

                    // Recent transactions
                    RecentTransactionsView(transactions: vm.recentTransactions)
                        .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .navigationTitle("資產總覽")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showSyncLog = true }) {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                }
            }
            .refreshable { await triggerSync() }
            .task {
                await vm.loadDashboard(userId: appState.currentUserEmail)
            }
        }
        .sheet(isPresented: $showSyncLog) {
            SyncLogView()
        }
    }

    private func triggerSync() async {
        do {
            _ = try await SyncCoordinator.shared.performFullSync(triggeredBy: .foreground)
            await vm.refresh(userId: appState.currentUserEmail)
        } catch {
            AppLogger.ui.error("Manual sync failed: \(error)")
        }
    }
}

// MARK: - Asset Summary Card

struct AssetSummaryCard: View {
    let totalAssets: Double
    let cashBalance: Double
    let creditOutstanding: Double
    let disposableCash: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("本月總覽")
                .font(.headline)
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 4) {
                Text("淨資產")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text((totalAssets - creditOutstanding).twdString)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
            }

            Divider()

            HStack(spacing: 0) {
                MetricCell(
                    title: "現金餘額",
                    value: cashBalance.twdString,
                    icon: "banknote",
                    color: AppConstants.Colors.income
                )
                Divider().frame(height: 50)
                MetricCell(
                    title: "信用卡應付",
                    value: creditOutstanding.twdString,
                    icon: "creditcard",
                    color: AppConstants.Colors.expense
                )
                Divider().frame(height: 50)
                MetricCell(
                    title: "可支配",
                    value: disposableCash.twdString,
                    icon: "wallet.pass",
                    color: AppConstants.Colors.accent
                )
            }
        }
        .padding(20)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

private struct MetricCell: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundColor(color)
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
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

// MARK: - Sync Status Banner

struct SyncStatusBanner: View {
    let state: SyncStatusPublisher.SyncState
    let lastSyncDate: Date?
    let onSync: () -> Void

    var body: some View {
        Button(action: onSync) {
            HStack(spacing: 10) {
                if state.isLoading {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    Image(systemName: syncIcon)
                        .foregroundColor(syncColor)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(state.displayText)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(state.isLoading ? .secondary : .primary)

                    if let date = lastSyncDate {
                        Text("最後同步 \(date.relativeString)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                if !state.isLoading {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(12)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(state.isLoading)
    }

    private var syncIcon: String {
        switch state {
        case .idle:             return "arrow.clockwise"
        case .syncing:          return "arrow.clockwise"
        case .completed:        return "checkmark.circle.fill"
        case .failed:           return "exclamationmark.triangle.fill"
        }
    }

    private var syncColor: Color {
        switch state {
        case .idle:     return .secondary
        case .syncing:  return .blue
        case .completed:return .green
        case .failed:   return .orange
        }
    }
}

// MARK: - Review Queue Badge

struct ReviewQueueBadge: View {
    let count: Int

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundColor(.orange)
            Text("\(count) 筆交易待確認")
                .font(.subheadline.weight(.medium))
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(12)
        .background(Color.orange.opacity(0.1))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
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
