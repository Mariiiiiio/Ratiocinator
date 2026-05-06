import SwiftUI

struct SubscriptionListView: View {
    @State private var vm = SubscriptionListViewModel()
    @State private var showAdd = false
    @State private var editTarget: Subscription?

    var body: some View {
        Group {
            if vm.subscriptions.isEmpty && !vm.isLoading {
                ContentUnavailableView {
                    Label("尚無訂閱", systemImage: "repeat.circle")
                } description: {
                    Text("記下你目前在使用的訂閱服務（如 ChatGPT、Netflix）以掌握每月固定支出。")
                } actions: {
                    Button("新增訂閱") { showAdd = true }
                        .buttonStyle(.borderedProminent)
                        .tint(DesignTokens.Color.accent)
                }
            } else {
                List {
                    summarySection
                    if !vm.activeOnly.isEmpty {
                        Section("使用中") {
                            ForEach(vm.activeOnly) { sub in
                                row(sub)
                            }
                        }
                    }
                    if !vm.inactiveOnly.isEmpty {
                        Section("已暫停 / 已取消") {
                            ForEach(vm.inactiveOnly) { sub in
                                row(sub)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("訂閱")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .task { await vm.load() }
        .onAppear { Task { await vm.load() } }
        .refreshable { await vm.load() }
        .sheet(isPresented: $showAdd) {
            SubscriptionEditView(editing: nil) { _ in
                Task { await vm.load() }
            }
        }
        .sheet(item: $editTarget) { target in
            SubscriptionEditView(editing: target) { _ in
                Task { await vm.load() }
            }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        Section {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text("本月訂閱合計")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(vm.monthlyTotal.twdString)
                    .font(DesignTokens.Typography.amountHero(size: 32))
                    .foregroundStyle(DesignTokens.Color.expense)
                Text("\(vm.activeOnly.count) 個使用中的訂閱")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, DesignTokens.Spacing.sm)
        }
    }

    @ViewBuilder
    private func row(_ active: SubscriptionService.ActiveSubscription) -> some View {
        Button {
            editTarget = active.subscription
        } label: {
            SubscriptionRowView(active: active)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                Task { await vm.delete(id: active.id) }
                HapticFeedback.warning.play()
            } label: {
                Label("刪除", systemImage: "trash")
            }
        }
    }
}

private struct SubscriptionRowView: View {
    let active: SubscriptionService.ActiveSubscription

    private var sub: Subscription { active.subscription }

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
                HStack(spacing: DesignTokens.Spacing.xs) {
                    Text(sub.name)
                        .font(.subheadline.weight(.medium))
                    if sub.isInTrial {
                        Text("試用")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(DesignTokens.Color.warning.opacity(0.15)))
                            .foregroundStyle(DesignTokens.Color.warning)
                    }
                    if sub.status != .active {
                        Text(sub.status.displayName)
                            .font(.caption2)
                            .foregroundStyle(DesignTokens.Color.textTertiary)
                    }
                }
                if let line = subtitleLine {
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(sub.amount.twdString)
                    .font(DesignTokens.Typography.amountInline())
                    .foregroundColor(DesignTokens.Color.expense)
                Text(sub.cycle.displayName)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var iconName: String {
        active.category?.sfSymbol ?? "repeat"
    }

    private var iconTint: Color {
        active.category.map { Color(hex: $0.color) } ?? DesignTokens.Color.accent
    }

    private var subtitleLine: String? {
        guard sub.status == .active else { return nil }
        guard let days = active.daysUntilBilling else { return nil }
        if sub.isInTrial, let trialEnd = sub.trialEndsAt {
            let cal = Calendar.current
            let trialDays = cal.dateComponents([.day],
                                                from: cal.startOfDay(for: Date()),
                                                to: cal.startOfDay(for: trialEnd)).day ?? 0
            return "試用結束剩 \(trialDays) 天"
        }
        if days == 0 { return "今天扣款" }
        if days == 1 { return "明天扣款" }
        if days < 0 { return "已扣款（待重新計算）" }
        return "還有 \(days) 天扣款"
    }
}
