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
                        filterMenu
                    }
                }
                .safeAreaInset(edge: .top) {
                    if vm.hasActiveFilter {
                        activeFilterBar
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

    private var filterMenu: some View {
        Menu {
            Section("月份") {
                ForEach(TransactionListViewModel.MonthFilter.allCases) { filter in
                    Button {
                        vm.filterMonth = filter
                    } label: {
                        HStack {
                            Text(filter.displayName)
                            if vm.filterMonth == filter {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
            Section("分類") {
                Button {
                    vm.filterCategoryId = nil
                } label: {
                    HStack {
                        Text("全部分類")
                        if vm.filterCategoryId == nil {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                ForEach(vm.categories) { category in
                    Button {
                        vm.filterCategoryId = category.id
                    } label: {
                        Label(category.name, systemImage: category.sfSymbol)
                    }
                }
            }
            if vm.hasActiveFilter {
                Section {
                    Button(role: .destructive) {
                        vm.clearFilters()
                    } label: {
                        Label("清除篩選", systemImage: "xmark.circle")
                    }
                }
            }
        } label: {
            Image(systemName: vm.hasActiveFilter
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease.circle")
                .foregroundStyle(vm.hasActiveFilter ? DesignTokens.Color.accent : DesignTokens.Color.textPrimary)
        }
    }

    private var activeFilterBar: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.accent)
            Text(vm.filterDescription)
                .font(.caption.weight(.medium))
                .foregroundStyle(DesignTokens.Color.textPrimary)
            Spacer()
            Button {
                withAnimation(DesignTokens.Motion.microSpring) { vm.clearFilters() }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.sm)
        .background(DesignTokens.Color.accent.opacity(0.08))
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
                                TransactionRowView(
                                    transaction: tx,
                                    category: vm.category(for: tx),
                                    showsTime: true
                                )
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
    let category: Category?
    let showsDate: Bool
    let showsTime: Bool

    init(
        transaction: DBTransaction,
        category: Category? = nil,
        showsDate: Bool = false,
        showsTime: Bool = false
    ) {
        self.transaction = transaction
        self.category = category
        self.showsDate = showsDate
        self.showsTime = showsTime
    }

    /// Convenience for "detailed" mode (both date + time + note shown).
    var detailed: Bool { showsDate || showsTime }

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            ZStack {
                Circle()
                    .fill(iconTint.opacity(0.15))
                    .frame(width: 42, height: 42)
                Image(systemName: iconName)
                    .font(.body)
                    .foregroundColor(iconTint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(rowTitle)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                if let subtitle = rowSubtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if detailed, let note = transaction.description, !note.isEmpty {
                    Text(note)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .italic()
                        .lineLimit(2)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(transaction.displayAmount)
                    .font(DesignTokens.Typography.amountInline())
                    .foregroundColor(amountColor)
                if showsTime {
                    Text(timeOfDayString)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Row content

    /// Title prefers merchantName, falls back to category name, then type name.
    /// This makes rows distinguishable when many entries share the same type but
    /// different categories (e.g. "餐飲" vs "購物" vs "消費").
    private var rowTitle: String {
        if let m = transaction.merchantName, !m.isEmpty { return m }
        if let cat = category { return cat.name }
        return transaction.type.displayName
    }

    private var rowSubtitle: String? {
        var parts: [String] = []
        if showsDate {
            parts.append(dateString)
        }
        // Only show category as subtitle when we used merchant for the title;
        // otherwise the title already is the category.
        if let m = transaction.merchantName, !m.isEmpty, let cat = category {
            parts.append(cat.name)
        }
        if let last4 = transaction.cardLast4 {
            parts.append("末碼\(last4)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var dateString: String {
        let f = DateFormatter()
        f.dateFormat = "M/d (E)"
        f.locale = Locale(identifier: "zh_Hant_TW")
        return f.string(from: transaction.transactionDate)
    }

    private var timeOfDayString: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: transaction.transactionDate)
    }

    private var iconName: String {
        category?.sfSymbol ?? typeIcon
    }

    private var iconTint: Color {
        category.map { Color(hex: $0.color) } ?? amountColor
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
