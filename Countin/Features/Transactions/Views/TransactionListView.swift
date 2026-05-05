import SwiftUI

struct TransactionListView: View {
    @State private var vm = TransactionListViewModel()

    var body: some View {
        Group {
            if vm.transactions.isEmpty && !vm.isLoading {
                ContentUnavailableView(
                    "尚無交易記錄",
                    systemImage: "tray",
                    description: Text("從總覽頁的 + 按鈕新增第一筆交易")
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
            ZStack {
                Circle()
                    .fill(amountColor.opacity(0.15))
                    .frame(width: 42, height: 42)
                Image(systemName: typeIcon)
                    .font(.body)
                    .foregroundColor(amountColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.merchantName ?? transaction.type.displayName)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                if let last4 = transaction.cardLast4 {
                    Text("末碼\(last4)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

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
