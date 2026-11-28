import SwiftUI

/// At-a-glance subscription summary on the Dashboard. Tap-through to the full
/// SubscriptionListView. When no subscriptions exist, prompts the user to add
/// the first one.
struct SubscriptionSummaryCard: View {
    @Environment(\.locale) private var locale

    let subscriptions: [SubscriptionService.ActiveSubscription]
    let monthlyTotal: Double

    private var upcomingPreview: [SubscriptionService.ActiveSubscription] {
        Array(subscriptions.filter { $0.subscription.status == .active }.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text("訂閱")
                    .font(.headline)
                Spacer()
                NavigationLink {
                    SubscriptionListView()
                } label: {
                    HStack(spacing: 2) {
                        Text(LocalizedStringKey(subscriptions.isEmpty ? "新增" : "管理"))
                            .font(.subheadline)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                    }
                    .foregroundStyle(DesignTokens.Color.accent)
                }
            }

            if subscriptions.isEmpty {
                emptyState
            } else {
                hero
                if !upcomingPreview.isEmpty {
                    Divider()
                    VStack(spacing: DesignTokens.Spacing.sm) {
                        ForEach(upcomingPreview) { sub in
                            previewRow(sub)
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("本月固定支出")
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Text(monthlyTotal.twdString(locale: locale))
                .font(DesignTokens.Typography.amountHero(size: 26))
                .foregroundStyle(DesignTokens.Color.expense)
            Text(RatiocinatorL10n.itemCount(activeCount, singular: "active subscription", plural: "active subscriptions", zhUnit: "個使用中", locale: locale))
                .font(.caption2)
                .foregroundStyle(DesignTokens.Color.textTertiary)
        }
    }

    private var activeCount: Int {
        subscriptions.filter { $0.subscription.status == .active }.count
    }

    private func previewRow(_ active: SubscriptionService.ActiveSubscription) -> some View {
        let sub = active.subscription
        return HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: active.category?.sfSymbol ?? "repeat")
                .font(.caption)
                .foregroundStyle(active.category.map { Color(hex: $0.color) } ?? DesignTokens.Color.accent)
            Text(sub.name)
                .font(.subheadline.weight(.medium))
            Spacer()
            if let days = active.daysUntilBilling {
                Text(RatiocinatorL10n.daysLabel(days, locale: locale))
                    .font(.caption2)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Text(sub.amount.twdString(locale: locale))
                .font(DesignTokens.Typography.amountInline(size: 13))
                .foregroundStyle(DesignTokens.Color.expense)
        }
    }

    private var emptyState: some View {
        NavigationLink {
            SubscriptionListView()
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: "repeat.circle")
                    .font(.title3)
                    .foregroundStyle(DesignTokens.Color.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("記下你的訂閱服務")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    Text("ChatGPT、Netflix、iCloud+ 等")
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
