import SwiftUI

/// 我的錢包 — manage asset accounts (cash / bank / e-payment / investment) with
/// manually-maintained balances. Feeds the future 資產總覽 and 內部轉帳 features.
struct WalletListView: View {
    @Environment(\.locale) private var locale
    @Environment(\.moduleAccent) private var accent

    @State private var vm = WalletListViewModel()
    @State private var showAdd = false
    @State private var showTransfer = false
    @State private var editTarget: Account?

    var body: some View {
        Group {
            if vm.accounts.isEmpty && !vm.isLoading {
                ContentUnavailableView {
                    Label(locale.countinUsesEnglish ? "No Accounts" : "尚無帳戶", systemImage: "wallet.bifold")
                } description: {
                    Text(locale.countinUsesEnglish
                         ? "Add your cash, bank, e-payment and investment accounts to see your total assets."
                         : "新增現金、銀行、電子支付與投資帳戶，掌握你的總資產。")
                } actions: {
                    Button(locale.countinUsesEnglish ? "Add Account" : "新增帳戶") { showAdd = true }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                }
            } else {
                List {
                    summarySection
                    ForEach(vm.byType, id: \.type) { group in
                        Section(group.type.displayName(locale: locale)) {
                            ForEach(group.accounts) { account in
                                row(account)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle(locale.countinUsesEnglish ? "My Wallet" : "我的錢包")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { showTransfer = true } label: { Image(systemName: "arrow.left.arrow.right") }
                    .disabled(vm.accounts.count < 2)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .task { await vm.load() }
        .onAppear { Task { await vm.load() } }
        .refreshable { await vm.load() }
        .sheet(isPresented: $showAdd) {
            AccountEditView(editing: nil) { Task { await vm.load() } }
        }
        .sheet(item: $editTarget) { target in
            AccountEditView(editing: target) { Task { await vm.load() } }
        }
        .sheet(isPresented: $showTransfer) {
            InternalTransferView { Task { await vm.load() } }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        Section {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text(locale.countinUsesEnglish ? "Total Assets" : "總資產")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(vm.totalAssets.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountHero(size: 32))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, DesignTokens.Spacing.sm)
        }
    }

    @ViewBuilder
    private func row(_ account: Account) -> some View {
        Button {
            editTarget = account
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.15))
                        .frame(width: 38, height: 38)
                    Image(systemName: account.accountType.sfSymbol)
                        .font(.body)
                        .foregroundColor(accent)
                }
                Text(account.bankName)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(account.currentBalance.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountInline())
                    .foregroundStyle(DesignTokens.Color.textPrimary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                Task { await vm.delete(id: account.id) }
                HapticFeedback.warning.play()
            } label: {
                Label(locale.countinUsesEnglish ? "Delete" : "刪除", systemImage: "trash")
            }
        }
    }
}

extension AccountType {
    /// SF Symbol for the account row icon.
    var sfSymbol: String {
        switch self {
        case .checking:   return "building.columns"
        case .savings:    return "banknote"
        case .investment: return "chart.line.uptrend.xyaxis"
        case .cash:       return "dollarsign.circle"
        case .eWallet:    return "creditcard"
        }
    }
}
