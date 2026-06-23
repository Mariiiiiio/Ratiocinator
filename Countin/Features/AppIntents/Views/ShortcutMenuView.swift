import SwiftUI

struct ShortcutMenuView: View {
    let onAddExpense: () -> Void
    let onAddIncome: () -> Void
    let onRepeatLast: () -> Void
    let onCashFlow: () -> Void
    let onBudgets: () -> Void
    let onSubscriptions: () -> Void
    let onFixedIncomes: () -> Void
    let onLoans: () -> Void
    let onBalanceAdjustment: () -> Void
    let onWallet: () -> Void
    let onTransfer: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("記帳") {
                    menuButton("完整記支出", icon: "cart.fill", color: DesignTokens.Color.expense) {
                        onAddExpense()
                    }
                    menuButton("完整記收入", icon: "arrow.down.circle.fill", color: DesignTokens.Color.income) {
                        onAddIncome()
                    }
                    menuButton("重複上一筆", icon: "arrow.counterclockwise.circle.fill", color: DesignTokens.Color.accent) {
                        onRepeatLast()
                    }
                    menuButton("借還款", icon: "arrow.left.arrow.right.circle.fill", color: DesignTokens.Color.transfer) {
                        onLoans()
                    }
                    menuButton("帳務校正", icon: "equal.circle.fill", color: DesignTokens.Color.warning) {
                        onBalanceAdjustment()
                    }
                }

                Section("查詢") {
                    menuButton("查看本月現金流", icon: "chart.pie.fill", color: DesignTokens.Color.accent) {
                        onCashFlow()
                    }
                    menuButton("管理預算", icon: "target", color: DesignTokens.Color.warning) {
                        onBudgets()
                    }
                }

                Section("資產") {
                    menuButton("我的錢包", icon: "wallet.bifold.fill", color: DesignTokens.Color.accent) {
                        onWallet()
                    }
                    menuButton("內部轉帳", icon: "arrow.left.arrow.right.circle.fill", color: DesignTokens.Color.transfer) {
                        onTransfer()
                    }
                }

                Section("固定項目") {
                    menuButton("管理訂閱", icon: "repeat.circle.fill", color: DesignTokens.Color.expense) {
                        onSubscriptions()
                    }
                    menuButton("管理固定收入", icon: "building.2.fill", color: DesignTokens.Color.income) {
                        onFixedIncomes()
                    }
                }
            }
            .navigationTitle("Countin 功能選單")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("關閉") { dismiss() }
                }
            }
        }
    }

    private func menuButton(
        _ title: String,
        icon: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticFeedback.selection.play()
            action()
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(color.opacity(0.14)))
                Text(LocalizedStringKey(title))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
