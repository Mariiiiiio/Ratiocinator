import SwiftUI

/// First-run onboarding: a short intro to the two-wallet model plus an optional
/// starting-balance step. Shown once; sets `ratiocinator.onboardingCompleted`.
struct OnboardingView: View {
    @Environment(\.locale) private var locale
    @AppStorage("ratiocinator.onboardingCompleted") private var onboardingCompleted = false

    @State private var page = 0
    @State private var startingBalance: Double = 0
    @State private var isFinishing = false

    private let lastPage = 2

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if page < lastPage {
                    Button(locale.ratiocinatorUsesEnglish ? "Skip" : "略過") { Task { await finish() } }
                        .font(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .padding(DesignTokens.Spacing.lg)
                }
            }
            .frame(height: 44)

            TabView(selection: $page) {
                welcomePage.tag(0)
                walletsPage.tag(1)
                startingBalancePage.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .animation(DesignTokens.Motion.spring, value: page)

            primaryButton
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.bottom, DesignTokens.Spacing.xl)
        }
        .background(DesignTokens.Color.surfaceBackground.ignoresSafeArea())
    }

    // MARK: - Pages

    private var welcomePage: some View {
        page(
            icon: "chart.line.uptrend.xyaxis.circle.fill",
            title: "Ratiocinator",
            subtitle: locale.ratiocinatorUsesEnglish ? "Make your money speak" : "讓你的資金自己說話",
            body: locale.ratiocinatorUsesEnglish
                ? "A simple manual ledger. Log income and spending in seconds. Your data stays on your device (and your private iCloud once enabled)."
                : "簡單的手動記帳。幾秒記下收入與支出。資料只存在你的裝置（啟用 iCloud 後同步到你的私人資料庫）。"
        )
    }

    private var walletsPage: some View {
        page(
            icon: "arrow.left.arrow.right.circle.fill",
            title: locale.ratiocinatorUsesEnglish ? "Two wallets" : "兩個錢包",
            subtitle: locale.ratiocinatorUsesEnglish ? "Accounting + Finance" : "記帳 + 理財",
            body: locale.ratiocinatorUsesEnglish
                ? "記帳 tracks daily income and spending. 理財 tracks investments and assets. Move money between them with an internal transfer — it never counts as income or expense."
                : "「記帳」管理日常收支；「理財」管理投資與資產。用「內部轉帳」在兩者之間移動資金——不會被算進收入或支出。"
        )
    }

    private var startingBalancePage: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            VStack(spacing: DesignTokens.Spacing.sm) {
                Image(systemName: "wallet.bifold.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(DesignTokens.Color.accent)
                Text(locale.ratiocinatorUsesEnglish ? "Starting balance" : "設定起始餘額")
                    .font(DesignTokens.Typography.title)
                Text(locale.ratiocinatorUsesEnglish
                     ? "Enter the cash you have now so your balance starts correct. You can skip and set it later."
                     : "輸入你目前的現金餘額，記帳餘額就會從這裡開始。也可以略過，之後再設定。")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DesignTokens.Spacing.xl)
            }
            AmountField(amount: $startingBalance)
        }
        .padding(.top, DesignTokens.Spacing.xl)
        .tag(2)
    }

    private func page(icon: String, title: String, subtitle: String, body: String) -> some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 72))
                .foregroundStyle(DesignTokens.Color.accent)
            VStack(spacing: DesignTokens.Spacing.xs) {
                Text(title).font(DesignTokens.Typography.titleHero)
                Text(subtitle).font(.headline).foregroundStyle(DesignTokens.Color.accent)
            }
            Text(body)
                .font(.body)
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DesignTokens.Spacing.xl)
            Spacer()
            Spacer()
        }
    }

    private var primaryButton: some View {
        Button {
            if page < lastPage {
                withAnimation { page += 1 }
            } else {
                Task { await finish() }
            }
        } label: {
            Text(page < lastPage ? (locale.ratiocinatorUsesEnglish ? "Next" : "下一步")
                                 : (locale.ratiocinatorUsesEnglish ? "Get Started" : "開始使用"))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(DesignTokens.Color.accent)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable)
        .disabled(isFinishing)
    }

    private func finish() async {
        guard !isFinishing else { return }
        isFinishing = true
        if startingBalance > 0 {
            try? await BalanceAdjustmentService.shared.adjust(
                toActual: startingBalance,
                label: locale.ratiocinatorUsesEnglish ? "Starting balance" : "起始餘額"
            )
        }
        onboardingCompleted = true
    }
}
