import SwiftUI

struct TransactionListView: View {
    @Environment(\.locale) private var locale

    /// Optional initial filters for drill-in navigation (analytics → list).
    var initialCategoryId: String? = nil
    var initialSearch: String? = nil
    var initialMonth: TransactionListViewModel.MonthFilter? = nil

    @State private var vm = TransactionListViewModel()
    @State private var pendingDelete: DBTransaction?
    @State private var duplicateSeed: DBTransaction?
    @State private var editTarget: DBTransaction?
    @State private var showAddSheet = false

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
                .searchable(
                    text: $vm.searchText,
                    placement: .navigationBarDrawer(displayMode: .automatic),
                    prompt: locale.ratiocinatorUsesEnglish ? "Search merchant, note, items" : "搜尋商家、備註、品項"
                )
                .task {
                    vm.applyInitialFilters(categoryId: initialCategoryId, search: initialSearch, month: initialMonth)
                    await vm.load()
                }
                .refreshable { await vm.refresh() }

            if let pending = pendingDelete {
                UndoToast(
                    message: locale.ratiocinatorUsesEnglish
                        ? "Deleted \"\(pending.merchantName ?? pending.type.displayName(locale: locale))\""
                        : "已刪除「\(pending.merchantName ?? pending.type.displayName(locale: locale))」",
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
        .overlay(alignment: .bottomTrailing) {
            addButton
                .padding(.trailing, DesignTokens.Spacing.xl)
                .padding(.bottom, DesignTokens.Spacing.xl)
        }
        .animation(DesignTokens.Motion.spring, value: pendingDelete?.id)
        .sheet(isPresented: $showAddSheet) {
            AddTransactionView { saved in
                if saved != nil { Task { await vm.refresh() } }
            }
        }
        .sheet(item: $duplicateSeed) { seed in
            AddTransactionView(seed: seed) { saved in
                if saved != nil { Task { await vm.refresh() } }
            }
        }
        .sheet(item: $editTarget) { target in
            AddTransactionView(editing: target) { saved in
                if saved != nil { Task { await vm.refresh() } }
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

    private var filterMenu: some View {
        Menu {
            Section("月份") {
                ForEach(TransactionListViewModel.MonthFilter.basicCases) { filter in
                    Button {
                        vm.filterMonth = filter
                    } label: {
                        HStack {
                            Text(filter.displayName(locale: locale))
                            if vm.filterMonth == filter {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                Menu(locale.ratiocinatorUsesEnglish ? "Choose Month…" : "選擇月份…") {
                    ForEach(vm.recentMonthFilters) { filter in
                        Button {
                            vm.filterMonth = filter
                        } label: {
                            HStack {
                                Text(filter.displayName(locale: locale))
                                if vm.filterMonth == filter {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            }
            Section("類型") {
                ForEach(TransactionListViewModel.KindFilter.allCases) { kind in
                    Button {
                        vm.filterKind = kind
                    } label: {
                        HStack {
                            Text(kind.displayName(locale: locale))
                            if vm.filterKind == kind {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
            if !vm.availableTags.isEmpty {
                Section("標籤") {
                    Button {
                        vm.filterTag = nil
                    } label: {
                        HStack {
                            Text(locale.ratiocinatorUsesEnglish ? "All Tags" : "全部標籤")
                            if vm.filterTag == nil { Image(systemName: "checkmark") }
                        }
                    }
                    ForEach(vm.availableTags, id: \.self) { tag in
                        Button {
                            vm.filterTag = tag
                        } label: {
                            HStack {
                                Text(tag)
                                if vm.filterTag == tag { Image(systemName: "checkmark") }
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
                        Label(category.displayName(locale: locale), systemImage: category.sfSymbol)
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
            Text(filterDescription)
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
                description: Text("點右下角 + 新增第一筆交易")
            )
        } else {
            List {
                ForEach(groupedDates, id: \.self) { date in
                    Section(header: Text(date.monthDayString(locale: locale)).font(.subheadline)) {
                        ForEach(groupedTransactions[date] ?? []) { tx in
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
                                Button {
                                    TransactionTemplateStore.pin(tx)
                                    HapticFeedback.success.play()
                                } label: {
                                    Label(locale.ratiocinatorUsesEnglish ? "Pin" : "釘選範本", systemImage: "pin")
                                }
                                .tint(DesignTokens.Color.transfer)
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
            .scrollContentBackground(.hidden)
        }
    }

    private var groupedTransactions: [Date: [DBTransaction]] {
        Dictionary(grouping: vm.transactions) { tx in
            Calendar.current.startOfDay(for: tx.transactionDate)
        }
    }

    private var groupedDates: [Date] {
        groupedTransactions.keys.sorted(by: >)
    }

    private var filterDescription: String {
        var parts: [String] = []
        if let id = vm.filterCategoryId, let cat = vm.categories.first(where: { $0.id == id }) {
            parts.append(cat.displayName(locale: locale))
        }
        if vm.filterMonth != .current {
            parts.append(vm.filterMonth.displayName(locale: locale))
        }
        if vm.filterKind != .all {
            parts.append(vm.filterKind.displayName(locale: locale))
        }
        if let tag = vm.filterTag {
            parts.append("#\(tag)")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Transaction Row

struct TransactionRowView: View {
    @Environment(\.locale) private var locale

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
                Text(transaction.displayAmount(locale: locale))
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
        if let m = transaction.merchantName, !m.isEmpty { return m.localizedCategoryName(locale: locale) }
        if let cat = category { return cat.displayName(locale: locale) }
        return transaction.type.displayName(locale: locale)
    }

    private var rowSubtitle: String? {
        var parts: [String] = []
        if showsDate {
            parts.append(dateString)
        }
        // Only show category as subtitle when we used merchant for the title;
        // otherwise the title already is the category.
        if let m = transaction.merchantName, !m.isEmpty, let cat = category {
            parts.append(cat.displayName(locale: locale))
        }
        if let last4 = transaction.cardLast4 {
            parts.append(locale.ratiocinatorUsesEnglish ? "ending \(last4)" : "末碼\(last4)")
        }
        if let original = transaction.originalAmountLabel {
            parts.append(original)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var dateString: String {
        let f = DateFormatter()
        f.dateFormat = "M/d (E)"
        f.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_Hant_TW")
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
        // 帳務校正 is a balance correction, not income/expense — show it neutrally
        // so it doesn't read as spending/earning in the list (it's excluded from
        // the income/expense totals).
        if transaction.type == .balanceAdjustment { return DesignTokens.Color.textSecondary }
        // 內部轉帳（記帳↔理財）moves money between wallets — neutral blue, not income/expense.
        if transaction.type == .internalTransfer
            || transaction.type == .investmentDeposit
            || transaction.type == .investmentWithdraw {
            return DesignTokens.Color.transfer
        }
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
