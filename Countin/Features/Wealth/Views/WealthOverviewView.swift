import SwiftUI

/// 資產總覽 — the 理財 wallet: cash transferred in from 記帳 plus the market
/// value of investment holdings. Internal transfers are the only way cash enters.
struct WealthOverviewView: View {
    @Environment(\.locale) private var locale
    @Environment(\.moduleAccent) private var accent

    @State private var cash: Double = 0
    @State private var marketValue: Double = 0
    @State private var showTransfer = false

    private let walletService = FinanceWalletService.shared
    private let investmentService = InvestmentService.shared

    private var total: Double { cash + marketValue }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    totalCard
                    transferButton
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .navigationTitle("資產總覽")
            .navigationBarTitleDisplayMode(.inline)
            .task { await reload() }
            .refreshable { await reload() }
            .onReceive(NotificationCenter.default.publisher(for: .countinTransactionsChanged)) { _ in Task { await reload() } }
            .onReceive(NotificationCenter.default.publisher(for: .countinInvestmentsChanged)) { _ in Task { await reload() } }
            .sheet(isPresented: $showTransfer) {
                InternalTransferView { Task { await reload() } }
            }
        }
    }

    private var totalCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text(locale.countinUsesEnglish ? "Finance Wallet" : "理財總資產")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(total.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountHero(size: 36))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .contentTransition(.numericText())
            }

            Divider()

            breakdownRow(label: locale.countinUsesEnglish ? "Cash" : "現金",
                         icon: "banknote", value: cash)
            breakdownRow(label: locale.countinUsesEnglish ? "Holdings" : "投資持倉",
                         icon: "chart.line.uptrend.xyaxis", value: marketValue)

            if total == 0 {
                Text(locale.countinUsesEnglish
                     ? "Transfer cash in from 記帳, then record investments."
                     : "從記帳內部轉帳轉入資金，再記錄投資。")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func breakdownRow(label: String, icon: String, value: Double) -> some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Image(systemName: icon).font(.body).foregroundStyle(accent).frame(width: 30)
            Text(label).font(.subheadline)
            Spacer()
            Text(value.twdString(locale: locale))
                .font(DesignTokens.Typography.amountInline())
                .foregroundStyle(DesignTokens.Color.textPrimary)
        }
    }

    private var transferButton: some View {
        Button {
            showTransfer = true
        } label: {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Image(systemName: "arrow.left.arrow.right")
                Text(locale.countinUsesEnglish ? "Internal Transfer" : "內部轉帳")
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(accent)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable)
    }

    private func reload() async {
        do {
            async let c = walletService.cashBalance()
            async let m = investmentService.totalMarketValue()
            (cash, marketValue) = try await (c, m)
        } catch {
            cash = 0; marketValue = 0
        }
    }
}
