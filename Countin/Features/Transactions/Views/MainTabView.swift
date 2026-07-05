import SwiftUI

struct MainTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.locale) private var locale

    @AppStorage(ShortcutLaunchRequest.menuPendingKey) private var isShortcutMenuPending = false
    @State private var activeSheet: ShortcutSheet?
    @State private var repeatSeed: DBTransaction?
    @State private var alertMessage: String?

    var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            ModuleSwitcher(selection: $state.selectedModule)
                .padding(.top, DesignTokens.Spacing.xs)
                .padding(.bottom, DesignTokens.Spacing.xs)

            ZStack {
                switch state.selectedModule {
                case .accounting:
                    AccountingTabView()
                        .tint(DesignTokens.Color.accent)
                        .environment(\.moduleAccent, DesignTokens.Color.accent)
                        .transition(.opacity)
                case .finance:
                    FinanceTabView()
                        .tint(DesignTokens.Color.financeAccent)
                        .environment(\.moduleAccent, DesignTokens.Color.financeAccent)
                        .transition(.opacity)
                }
            }
        }
        .onAppear {
            presentPendingShortcutMenuIfNeeded()
            presentPendingQuickAddIfNeeded()
        }
        .onChange(of: isShortcutMenuPending) { _, _ in
            presentPendingShortcutMenuIfNeeded()
        }
        .onChange(of: appState.pendingQuickAdd) { _, _ in
            presentPendingQuickAddIfNeeded()
        }
        .sheet(item: $activeSheet) { sheet in
            sheetView(sheet)
        }
        .sheet(item: $repeatSeed) { seed in
            AddTransactionView(seed: seed) { _ in }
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

    /// Widget deep link (countin://add) → open the add-expense sheet.
    private func presentPendingQuickAddIfNeeded() {
        guard appState.pendingQuickAdd else { return }
        appState.pendingQuickAdd = false
        activeSheet = .addExpense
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
                onFixedIncomes: { activeSheet = .fixedIncomes },
                onLoans: { activeSheet = .loans },
                onBalanceAdjustment: { activeSheet = .balanceAdjustment }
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
        case .loans:
            NavigationStack { LoanListView() }
        case .balanceAdjustment:
            BalanceAdjustmentView()
        }
    }

    private func stateSelection(_ tab: AppState.Tab) {
        appState.selectedTab = tab
    }

    /// Opens the add sheet pre-filled from the most recent transaction so the
    /// user can tweak the amount before saving (instead of blind-cloning to DB).
    private func repeatLastTransaction() {
        activeSheet = nil
        Task {
            do {
                try DatabaseManager.shared.setup()
                let recents = try await TransactionRepository().findConfirmed(limit: 1, offset: 0)
                guard let last = recents.first else {
                    alertMessage = locale.countinUsesEnglish
                        ? "No previous transaction found. Please log one first."
                        : "找不到上一筆交易，請先記一筆。"
                    return
                }
                repeatSeed = last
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
    case loans
    case balanceAdjustment

    var id: String { rawValue }
}

// MARK: - 記帳 module tabs

private struct AccountingTabView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState
        TabView(selection: $state.selectedTab) {
            DashboardView()
                .tabItem { Label("總覽", systemImage: "chart.pie.fill") }
                .tag(AppState.Tab.dashboard)

            NavigationStack { TransactionListView() }
                .tabItem { Label("交易", systemImage: "list.bullet.rectangle") }
                .tag(AppState.Tab.transactions)

            StressTestView()
                .tabItem { Label("壓力測試", systemImage: "gauge.with.dots.needle.bottom.50percent") }
                .tag(AppState.Tab.stressTest)

            AnalyticsView()
                .tabItem { Label("分析", systemImage: "chart.bar.xaxis") }
                .tag(AppState.Tab.analytics)

            SettingsView()
                .tabItem { Label("設定", systemImage: "gear") }
                .tag(AppState.Tab.settings)
        }
        .moduleBackground(DesignTokens.Color.accent)
    }
}

// MARK: - 理財 module tabs

private struct FinanceTabView: View {
    private enum FinanceTab { case overview, investments }
    @State private var tab: FinanceTab = .overview

    var body: some View {
        TabView(selection: $tab) {
            WealthOverviewView()
                .tabItem { Label("資產總覽", systemImage: "chart.pie") }
                .tag(FinanceTab.overview)

            InvestmentsView()
                .tabItem { Label("投資", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(FinanceTab.investments)
        }
        .moduleBackground(DesignTokens.Color.financeAccent)
    }
}
