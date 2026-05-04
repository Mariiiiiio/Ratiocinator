import SwiftUI

struct TransactionListView: View {
    @State private var vm = TransactionListViewModel()
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            if vm.transactions.isEmpty && !vm.isLoading {
                ContentUnavailableView(
                    "尚無交易記錄",
                    systemImage: "tray",
                    description: Text("連結 Gmail 後，系統將自動建立交易記錄")
                )
            } else {
                List {
                    ForEach(vm.groupedTransactions.keys.sorted().reversed(), id: \.self) { dateKey in
                        Section(header: Text(dateKey).font(.subheadline)) {
                            ForEach(vm.groupedTransactions[dateKey] ?? []) { tx in
                                NavigationLink(destination: TransactionDetailView(transaction: tx)) {
                                    TransactionRowView(transaction: tx)
                                }
                            }
                        }
                    }

                    if vm.hasMore {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .onAppear { Task { await vm.loadMore() } }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("交易記錄")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button("本月") { vm.filterMonth = .current }
                    Button("上個月") { vm.filterMonth = .last }
                    Button("全部") { vm.filterMonth = .all }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
            }
        }
        .task { await vm.load() }
        .refreshable { await vm.refresh() }
    }
}

// MARK: - Transaction Row

struct TransactionRowView: View {
    let transaction: DBTransaction

    var body: some View {
        HStack(spacing: 12) {
            // Category icon
            ZStack {
                Circle()
                    .fill(amountColor.opacity(0.15))
                    .frame(width: 42, height: 42)
                Image(systemName: typeIcon)
                    .font(.body)
                    .foregroundColor(amountColor)
            }

            // Info
            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.merchantName ?? transaction.type.displayName)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let bankCode = transaction.bankCode,
                       let name = BankConstants.displayNames[bankCode] {
                        Text(name)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    if let last4 = transaction.cardLast4 {
                        Text("末碼\(last4)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    if !transaction.isConfirmed {
                        Text("待確認")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.12))
                            .clipShape(Capsule())
                    }
                }
            }

            Spacer()

            // Amount
            Text(transaction.displayAmount)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(amountColor)
        }
        .padding(.vertical, 4)
    }

    private var amountColor: Color {
        switch transaction.direction {
        case .credit: return AppConstants.Colors.income
        case .debit:  return AppConstants.Colors.expense
        }
    }

    private var typeIcon: String {
        switch transaction.type {
        case .expense, .creditCardCharge: return "cart"
        case .income:                     return "arrow.down.circle"
        case .internalTransfer:           return "arrow.left.arrow.right"
        case .investmentDeposit:          return "chart.xyaxis.line"
        case .creditCardPayment:          return "creditcard"
        case .refund:                     return "arrow.uturn.left"
        case .fee:                        return "percent"
        case .withdrawal:                 return "banknote"
        default:                          return "questionmark.circle"
        }
    }
}

// MARK: - Sync Log Placeholder

struct SyncLogView: View {
    @State private var jobs: [SyncJob] = []
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationView {
            List(jobs, id: \.id) { job in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(job.triggeredBy.rawValue)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        StatusBadge(status: job.status)
                    }
                    Text("\(job.messagesParsed) 筆已解析 / \(job.messagesFound) 筆找到")
                        .font(.subheadline)
                    Text(job.createdAt.shortDateString)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
            .listStyle(.insetGrouped)
            .navigationTitle("同步記錄")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("關閉") { dismiss() }
                }
            }
            .task {
                jobs = (try? await SyncJobRepository().findRecent(limit: 20)) ?? []
            }
        }
    }
}

private struct StatusBadge: View {
    let status: SyncJobStatus

    var body: some View {
        Text(status.rawValue)
            .font(.caption2.weight(.bold))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.1))
            .clipShape(Capsule())
    }

    private var color: Color {
        switch status {
        case .completed: return .green
        case .failed:    return .red
        case .running:   return .blue
        default:         return .secondary
        }
    }
}
