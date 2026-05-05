import SwiftUI

struct TransactionListView: View {
    @State private var vm = TransactionListViewModel()
    @State private var pendingDelete: DBTransaction?
    @State private var duplicateSeed: DBTransaction?
    @State private var editTarget: DBTransaction?

    var body: some View {
        ZStack(alignment: .bottom) {
            content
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

            if let pending = pendingDelete {
                UndoToast(
                    message: "已刪除「\(pending.merchantName ?? pending.type.displayName)」",
                    onUndo: {
                        vm.restore(pending)
                        pendingDelete = nil
                    },
                    onCommit: {
                        let id = pending.id
                        pendingDelete = nil
                        Task { await vm.commitDelete(id) }
                    }
                )
                .padding(.bottom, DesignTokens.Spacing.md)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(DesignTokens.Motion.spring, value: pendingDelete?.id)
        .sheet(item: $duplicateSeed) { seed in
            AddTransactionView(editing: nil) { saved in
                if saved != nil { Task { await vm.refresh() } }
            }
            .onAppear {
                // Pre-fill the duplicate by stashing seed values in a transient VM.
                // Simpler approach: present an edit-shaped flow that creates a new tx
                // off the seed. We just open the add sheet; user re-enters amount.
                // Phase 4 polish can pre-populate.
                _ = seed
            }
        }
        .sheet(item: $editTarget) { target in
            AddTransactionView(editing: target) { saved in
                if saved != nil { Task { await vm.refresh() } }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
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
                            Button {
                                editTarget = tx
                            } label: {
                                TransactionRowView(transaction: tx)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    withAnimation(DesignTokens.Motion.spring) {
                                        if let removed = vm.removeOptimistic(tx.id) {
                                            pendingDelete = removed
                                            HapticFeedback.warning.play()
                                        }
                                    }
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    duplicateSeed = tx
                                } label: {
                                    Label("複製", systemImage: "plus.square.on.square")
                                }
                                .tint(DesignTokens.Color.accent)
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
}

// MARK: - Transaction Row

struct TransactionRowView: View {
    let transaction: DBTransaction

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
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
                .font(DesignTokens.Typography.amountInline())
                .foregroundColor(amountColor)
        }
        .padding(.vertical, 4)
    }

    private var amountColor: Color {
        switch transaction.direction {
        case .credit: return DesignTokens.Color.income
        case .debit:  return DesignTokens.Color.expense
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
