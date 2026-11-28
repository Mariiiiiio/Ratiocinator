import SwiftUI

/// Compact at-a-glance budget summary on the Dashboard. Shows up to 3 budgets
/// (over-budget items first), with a tap-through to the full BudgetListView.
/// When no budgets exist, prompts the user to set one up.
struct BudgetSummaryCard: View {
    @Environment(\.locale) private var locale

    let progresses: [BudgetService.BudgetProgress]

    private var visible: [BudgetService.BudgetProgress] {
        Array(progresses.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text("預算")
                    .font(.headline)
                Spacer()
                NavigationLink {
                    BudgetListView()
                } label: {
                    HStack(spacing: 2) {
                        Text(LocalizedStringKey(progresses.isEmpty ? "新增" : "管理"))
                            .font(.subheadline)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                    }
                    .foregroundStyle(DesignTokens.Color.accent)
                }
            }

            if progresses.isEmpty {
                emptyState
            } else {
                VStack(spacing: DesignTokens.Spacing.md) {
                    ForEach(visible) { progress in
                        BudgetProgressBar(progress: progress, compact: true)
                    }
                }

                if progresses.count > 3 {
                    Text(locale.ratiocinatorUsesEnglish
                         ? "\(progresses.count - 3) more budgets"
                         : "還有 \(progresses.count - 3) 筆預算")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
            }
        }
        .cardStyle()
    }

    private var emptyState: some View {
        NavigationLink {
            BudgetListView()
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: "target")
                    .font(.title3)
                    .foregroundStyle(DesignTokens.Color.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("設定每月預算")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    Text("超支時會在這裡提醒你")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
                Spacer()
            }
            .padding(.vertical, DesignTokens.Spacing.sm)
        }
        .buttonStyle(.plain)
    }
}
