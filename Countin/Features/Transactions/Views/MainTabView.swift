import SwiftUI

struct MainTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.locale) private var locale

    @AppStorage(ShortcutLaunchRequest.menuPendingKey) private var isShortcutMenuPending = false
    @State private var activeSheet: ShortcutSheet?
    @State private var alertMessage: String?

    var body: some View {
        @Bindable var state = appState

        TabView(selection: $state.selectedTab) {
            DashboardView()
                .tabItem {
                    Label("總覽", systemImage: "chart.pie.fill")
                }
                .tag(AppState.Tab.dashboard)

            NavigationStack {
                TransactionListView()
            }
            .tabItem {
                Label("交易", systemImage: "list.bullet.rectangle")
            }
            .tag(AppState.Tab.transactions)

            AnalyticsView()
                .tabItem {
                    Label("分析", systemImage: "chart.bar.xaxis")
                }
                .tag(AppState.Tab.analytics)

            SettingsView()
                .tabItem {
                    Label("設定", systemImage: "gear")
                }
            .tag(AppState.Tab.settings)
        }
        .onAppear {
            presentPendingShortcutMenuIfNeeded()
        }
        .onChange(of: isShortcutMenuPending) { _, _ in
            presentPendingShortcutMenuIfNeeded()
        }
        .sheet(item: $activeSheet) { sheet in
            sheetView(sheet)
        }
        .alert("Countin", isPresented: alertBinding) {
            Button(LocalizedStringKey("好")) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private func presentPendingShortcutMenuIfNeeded() {
        guard isShortcutMenuPending else { return }
        isShortcutMenuPending = false
        activeSheet = .menu
    }

    @ViewBuilder
    private func sheetView(_ sheet: ShortcutSheet) -> some View {
        switch sheet {
        case .menu:
            ShortcutMenuView(
                onAddExpense: { activeSheet = .addExpense },
                onAddIncome: { activeSheet = .addIncome },
                onRepeatLast: { repeatLastTransaction() },
                onCashFlow: {
                    stateSelection(.dashboard)
                    activeSheet = nil
                },
                onBudgets: { activeSheet = .budgets },
                onSubscriptions: { activeSheet = .subscriptions },
                onFixedIncomes: { activeSheet = .fixedIncomes }
            )
        case .addExpense:
            AddTransactionView(initialType: .expense) { _ in }
        case .addIncome:
            AddTransactionView(initialType: .income) { _ in }
        case .budgets:
            NavigationStack { BudgetListView() }
        case .subscriptions:
            NavigationStack { SubscriptionListView() }
        case .fixedIncomes:
            NavigationStack { FixedIncomeListView() }
        }
    }

    private func stateSelection(_ tab: AppState.Tab) {
        appState.selectedTab = tab
    }

    private func repeatLastTransaction() {
        activeSheet = nil
        Task {
            do {
                try DatabaseManager.shared.setup()
                let repo = TransactionRepository()
                let recents = try await repo.findConfirmed(limit: 1, offset: 0)
                guard let last = recents.first else {
                    alertMessage = locale.countinUsesEnglish
                        ? "No previous transaction found. Please log one first."
                        : "找不到上一筆交易，請先記一筆。"
                    return
                }

                var copy = last
                copy.id = UUID().uuidString
                copy.contentHash = UUID().uuidString
                copy.transactionDate = Date()
                copy.createdAt = Date()
                copy.updatedAt = Date()
                copy.isManuallyEdited = false
                _ = try await repo.create(copy)

                let amountText = Int(copy.amount).formatted()
                let nameText = copy.merchantName.map { "\($0) " } ?? ""
                alertMessage = locale.countinUsesEnglish
                    ? "Repeated last transaction: \(nameText)NT$\(amountText)"
                    : "已重複上一筆：\(nameText)NT$\(amountText)"
            } catch {
                alertMessage = error.localizedDescription
            }
        }
    }

    private var alertBinding: Binding<Bool> {
        Binding(
            get: { alertMessage != nil },
            set: { newValue in if !newValue { alertMessage = nil } }
        )
    }
}

private enum ShortcutSheet: String, Identifiable {
    case menu
    case addExpense
    case addIncome
    case budgets
    case subscriptions
    case fixedIncomes

    var id: String { rawValue }
}
