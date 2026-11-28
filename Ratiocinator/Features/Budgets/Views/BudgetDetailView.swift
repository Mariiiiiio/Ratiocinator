import SwiftUI
import Observation

@Observable
@MainActor
final class BudgetDetailViewModel {
    var progress: BudgetService.BudgetProgress?
    var transactions: [DBTransaction] = []
    var categories: [Category] = []
    var isLoading = false
    var error: String?

    let budget: Budget
    private let svc = BudgetService.shared
    private let catRepo = CategoryRepository()

    init(budget: Budget) {
        self.budget = budget
    }

    var categoryMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    func category(for tx: DBTransaction) -> Category? {
        guard let id = tx.categoryId else { return nil }
        return categoryMap[id]
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            categories = try await catRepo.findOrdered()
            let allProgresses = try await svc.currentProgress()
            progress = allProgresses.first { $0.budget.id == budget.id }
            transactions = try await svc.transactionsInCurrentPeriod(for: budget)
        } catch {
            self.error = error.localizedDescription
        }
    }

    func deleteTransaction(_ id: String) async {
        do {
            try await TransactionRepository().delete(id)
            transactions.removeAll { $0.id == id }
            // Refresh aggregate so progress reflects deletion
            if let updated = try await svc.currentProgress().first(where: { $0.budget.id == budget.id }) {
                progress = updated
            }
        } catch {
            AppLogger.ui.error("BudgetDetail delete failed: \(error.localizedDescription)")
        }
    }
}

/// Detail view for one budget: large progress display, schedule info, and the
/// list of transactions within the current period that drove the spending.
struct BudgetDetailView: View {
    @Environment(\.locale) private var locale

    @State private var vm: BudgetDetailViewModel
    @State private var showEditBudget = false
    @State private var editTarget: DBTransaction?
    @State private var pendingDelete: DBTransaction?

    init(budget: Budget) {
        self._vm = State(initialValue: BudgetDetailViewModel(budget: budget))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    headerCard
                    transactionsSection
                }
                .padding(DesignTokens.Spacing.lg)
            }

            if let pending = pendingDelete {
                UndoToast(
                    message: locale.ratiocinatorUsesEnglish
                        ? "Deleted \"\(pending.merchantName ?? vm.category(for: pending)?.displayName(locale: locale) ?? pending.type.displayName(locale: locale))\""
                        : "已刪除「\(pending.merchantName ?? vm.category(for: pending)?.displayName(locale: locale) ?? pending.type.displayName(locale: locale))」",
                    onUndo: {
                        // Restore — re-add to local list. Actual DB delete hadn't run yet.
                        vm.transactions.append(pending)
                        vm.transactions.sort { $0.transactionDate > $1.transactionDate }
                        pendingDelete = nil
                    },
                    onCommit: {
                        let id = pending.id
                        pendingDelete = nil
                        Task { await vm.deleteTransaction(id) }
                    }
                )
                .padding(.bottom, DesignTokens.Spacing.md)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(DesignTokens.Motion.spring, value: pendingDelete?.id)
        .navigationTitle(progressTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("編輯") { showEditBudget = true }
            }
        }
        .task { await vm.load() }
        .refreshable { await vm.load() }
        .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorTransactionsChanged)) { _ in
            Task { await vm.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorBudgetsChanged)) { _ in
            Task { await vm.load() }
        }
        .sheet(isPresented: $showEditBudget) {
            BudgetEditView(editing: vm.budget) { _ in
                Task { await vm.load() }
            }
        }
        .sheet(item: $editTarget) { target in
            AddTransactionView(editing: target) { _ in
                Task { await vm.load() }
            }
        }
    }

    private var progressTitle: String {
        vm.progress?.category?.displayName(locale: locale)
            ?? vm.budget.categoryId.flatMap { vm.categoryMap[$0]?.displayName(locale: locale) }
            ?? "全部支出".localizedCategoryName(locale: locale)
    }

    // MARK: - Header

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            if let p = vm.progress {
                HStack(spacing: DesignTokens.Spacing.md) {
                    Image(systemName: p.category?.sfSymbol ?? "circle.grid.2x2")
                        .font(.title2)
                        .foregroundStyle(p.category.map { Color(hex: $0.color) } ?? DesignTokens.Color.accent)
                        .frame(width: 44, height: 44)
                        .background(
                            Circle()
                                .fill((p.category.map { Color(hex: $0.color) } ?? DesignTokens.Color.accent).opacity(0.15))
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.category?.displayName(locale: locale) ?? "全部支出".localizedCategoryName(locale: locale))
                            .font(.title3.weight(.semibold))
                        Text(periodLabel(start: p.periodStart, end: p.periodEnd))
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                    Spacer()
                }

                BudgetProgressBar(progress: p)
                    .padding(.top, DesignTokens.Spacing.xs)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 100)
            }

            Divider()

            Label(resetDescription(vm.budget), systemImage: "arrow.counterclockwise.circle")
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
        .cardStyle()
    }

    private func periodLabel(start: Date, end: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy/M/d HH:mm"
        f.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_TW")
        let endDisplay = end.addingTimeInterval(-1)
        return "\(f.string(from: start)) – \(f.string(from: endDisplay))"
    }

    // MARK: - Transactions

    private var transactionsSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text("本期消費")
                    .font(.headline)
                Spacer()
                Text(RatiocinatorL10n.itemCount(vm.transactions.count, singular: "transaction", plural: "transactions", zhUnit: "筆", locale: locale))
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }

            if vm.transactions.isEmpty {
                Text(LocalizedStringKey(vm.isLoading ? "載入中…" : "本期間尚無消費"))
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, DesignTokens.Spacing.lg)
            } else {
                VStack(spacing: 0) {
                    ForEach(vm.transactions) { tx in
                        Button {
                            editTarget = tx
                        } label: {
                            TransactionRowView(
                                transaction: tx,
                                category: vm.category(for: tx),
                                showsDate: true,
                                showsTime: true
                            )
                            .padding(.vertical, DesignTokens.Spacing.xs)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                withAnimation(DesignTokens.Motion.spring) {
                                    if let idx = vm.transactions.firstIndex(where: { $0.id == tx.id }) {
                                        let removed = vm.transactions.remove(at: idx)
                                        pendingDelete = removed
                                        HapticFeedback.warning.play()
                                    }
                                }
                            } label: {
                                Label("刪除", systemImage: "trash")
                            }
                        }
                        if tx.id != vm.transactions.last?.id {
                            Divider()
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    private func resetDescription(_ budget: Budget) -> String {
        let f = NumberFormatter()
        f.minimumIntegerDigits = 2
        let hh = f.string(from: NSNumber(value: budget.resetHour)) ?? "00"
        let mm = f.string(from: NSNumber(value: budget.resetMinute)) ?? "00"
        return locale.ratiocinatorUsesEnglish
            ? "Resets monthly on day \(budget.resetDayOfMonth) at \(hh):\(mm)"
            : budget.resetDescription
    }
}
