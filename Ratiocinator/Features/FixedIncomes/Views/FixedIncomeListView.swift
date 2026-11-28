import SwiftUI

struct FixedIncomeListView: View {
    @Environment(\.locale) private var locale

    @State private var incomes: [FixedIncomeService.ActiveFixedIncome] = []
    @State private var monthlyTotal: Double = 0
    @State private var isLoading = false
    @State private var error: String?
    @State private var showAdd = false
    @State private var editTarget: FixedIncome?

    private let service = FixedIncomeService.shared
    private let repo = FixedIncomeRepository()

    var body: some View {
        Group {
            if incomes.isEmpty && !isLoading {
                ContentUnavailableView {
                    Label("尚無固定收入", systemImage: "arrow.down.circle")
                } description: {
                    Text("設定薪資、接案或其他每月固定入帳，系統會在入帳日自動建立收入交易。")
                } actions: {
                    Button("新增固定收入") { showAdd = true }
                        .buttonStyle(.borderedProminent)
                        .tint(DesignTokens.Color.accent)
                }
            } else {
                List {
                    summarySection
                    Section("收入來源") {
                        ForEach(incomes) { income in
                            row(income)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("固定收入")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $showAdd) {
            FixedIncomeEditView(editing: nil) { _ in
                Task { await load() }
            }
        }
        .sheet(item: $editTarget) { target in
            FixedIncomeEditView(editing: target) { _ in
                Task { await load() }
            }
        }
        .alert("固定收入錯誤", isPresented: errorBinding) {
            Button("好") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private var summarySection: some View {
        Section {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text("本月預計固定收入")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(monthlyTotal.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountHero(size: 32))
                    .foregroundStyle(DesignTokens.Color.income)
                Text(RatiocinatorL10n.itemCount(incomes.count, singular: "active income source", plural: "active income sources", zhUnit: "個使用中的收入來源", locale: locale))
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, DesignTokens.Spacing.sm)
        }
    }

    private func row(_ active: FixedIncomeService.ActiveFixedIncome) -> some View {
        Button {
            editTarget = active.income
        } label: {
            FixedIncomeRowView(active: active)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                Task { await delete(id: active.id) }
                HapticFeedback.warning.play()
            } label: {
                Label("刪除", systemImage: "trash")
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let active = service.activeIncomes()
            async let total = service.currentMonthlyTotal()
            incomes = try await active
            monthlyTotal = try await total
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func delete(id: String) async {
        do {
            try await repo.delete(id)
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { error != nil },
            set: { newValue in if !newValue { error = nil } }
        )
    }
}

private struct FixedIncomeRowView: View {
    @Environment(\.locale) private var locale

    let active: FixedIncomeService.ActiveFixedIncome

    private var income: FixedIncome { active.income }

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
                Text(income.name.localizedCategoryName(locale: locale))
                    .font(.subheadline.weight(.medium))
                if let line = subtitleLine {
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(income.amount.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountInline())
                    .foregroundColor(DesignTokens.Color.income)
                Text("每月")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var iconName: String {
        active.category?.sfSymbol ?? "arrow.down.circle"
    }

    private var iconTint: Color {
        active.category.map { Color(hex: $0.color) } ?? DesignTokens.Color.income
    }

    private var subtitleLine: String? {
        guard let days = active.daysUntilPosting else { return nil }
        if locale.ratiocinatorUsesEnglish {
            if days == 0 { return "Posts today" }
            if days == 1 { return "Posts tomorrow" }
            if days < 0 { return "Posted, pending refresh" }
            return "Posts in \(days) days"
        }
        if days == 0 { return "今天入帳" }
        if days == 1 { return "明天入帳" }
        if days < 0 { return "已入帳（待重新計算）" }
        return "還有 \(days) 天入帳"
    }
}
