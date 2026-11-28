import SwiftUI

struct LoanListView: View {
    @Environment(\.locale) private var locale

    @State private var vm = LoanListViewModel()
    @State private var showAdd = false
    @State private var editTarget: Loan?
    @State private var repayTarget: Loan?

    var body: some View {
        Group {
            if vm.loans.isEmpty && !vm.isLoading {
                ContentUnavailableView {
                    Label(locale.ratiocinatorUsesEnglish ? "No Loans" : "尚無借還款", systemImage: "arrow.left.arrow.right.circle")
                } description: {
                    Text(locale.ratiocinatorUsesEnglish
                         ? "Track money you've lent out or borrowed, and see what's still owed."
                         : "記錄你借出或借入的款項，隨時掌握待收與待付金額。")
                } actions: {
                    Button(locale.ratiocinatorUsesEnglish ? "Add Loan" : "新增借還款") { showAdd = true }
                        .buttonStyle(.borderedProminent)
                        .tint(DesignTokens.Color.accent)
                }
            } else {
                List {
                    summarySection
                    section(title: locale.ratiocinatorUsesEnglish ? "Receivable" : "待收款", loans: vm.lendOutstanding)
                    section(title: locale.ratiocinatorUsesEnglish ? "Payable" : "待付款", loans: vm.borrowOutstanding)
                    if !vm.settled.isEmpty {
                        section(title: locale.ratiocinatorUsesEnglish ? "Settled" : "已結清", loans: vm.settled)
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle(locale.ratiocinatorUsesEnglish ? "Loans" : "借還款")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel(Text(locale.ratiocinatorUsesEnglish ? "Add loan" : "新增借還款"))
            }
        }
        .task { await vm.load() }
        .refreshable { await vm.load() }
        .sheet(isPresented: $showAdd) {
            LoanEditView(editing: nil) { Task { await vm.load() } }
        }
        .sheet(item: $editTarget) { target in
            LoanEditView(editing: target) { Task { await vm.load() } }
        }
        .sheet(item: $repayTarget) { target in
            LoanRepaymentSheet(loan: target) { Task { await vm.load() } }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        Section {
            HStack(spacing: DesignTokens.Spacing.md) {
                summaryMetric(
                    title: locale.ratiocinatorUsesEnglish ? "Receivable" : "待收款",
                    amount: vm.receivable,
                    color: DesignTokens.Color.income
                )
                Divider()
                summaryMetric(
                    title: locale.ratiocinatorUsesEnglish ? "Payable" : "待付款",
                    amount: vm.payable,
                    color: DesignTokens.Color.expense
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DesignTokens.Spacing.sm)
        }
    }

    private func summaryMetric(title: String, amount: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Text(amount.twdString(locale: locale))
                .font(DesignTokens.Typography.amountHero(size: 26))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func section(title: String, loans: [Loan]) -> some View {
        if !loans.isEmpty {
            Section(title) {
                ForEach(loans) { loan in
                    row(loan)
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ loan: Loan) -> some View {
        NavigationLink {
            LoanDetailView(loanId: loan.id) { Task { await vm.load() } }
        } label: {
            LoanRowView(loan: loan)
        }
        .swipeActions(edge: .leading) {
            if loan.status == .outstanding {
                Button {
                    repayTarget = loan
                } label: {
                    Label(locale.ratiocinatorUsesEnglish ? "Repay" : "還款", systemImage: "checkmark.circle")
                }
                .tint(DesignTokens.Color.income)
            }
            Button {
                editTarget = loan
            } label: {
                Label(locale.ratiocinatorUsesEnglish ? "Edit" : "編輯", systemImage: "pencil")
            }
            .tint(DesignTokens.Color.accent)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                Task { await vm.delete(id: loan.id) }
                HapticFeedback.warning.play()
            } label: {
                Label(locale.ratiocinatorUsesEnglish ? "Delete" : "刪除", systemImage: "trash")
            }
        }
    }
}

private struct LoanRowView: View {
    @Environment(\.locale) private var locale
    let loan: Loan

    private var tint: Color {
        loan.kind == .lend ? DesignTokens.Color.income : DesignTokens.Color.expense
    }

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.15))
                    .frame(width: 42, height: 42)
                Image(systemName: loan.kind == .lend ? "arrow.up.forward" : "arrow.down.backward")
                    .font(.body)
                    .foregroundColor(tint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(loan.counterparty)
                    .font(.subheadline.weight(.medium))
                if let line = subtitle {
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(loan.isOverdue ? DesignTokens.Color.expense : DesignTokens.Color.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(loan.outstandingAmount.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountInline())
                    .foregroundColor(loan.status == .settled ? DesignTokens.Color.textTertiary : tint)
                if loan.status == .settled {
                    Text(loan.status.displayName(locale: locale))
                        .font(.caption2)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                } else if loan.outstandingAmount != loan.principal {
                    Text((locale.ratiocinatorUsesEnglish ? "of " : "原 ") + loan.principal.twdString(locale: locale))
                        .font(.caption2)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String? {
        guard loan.status == .outstanding else { return nil }
        guard let days = loan.daysUntilDue() else { return nil }
        if locale.ratiocinatorUsesEnglish {
            if days == 0 { return "Due today" }
            if days == 1 { return "Due tomorrow" }
            if days < 0 { return "Overdue by \(-days) days" }
            return "Due in \(days) days"
        }
        if days == 0 { return "今天到期" }
        if days == 1 { return "明天到期" }
        if days < 0 { return "已逾期 \(-days) 天" }
        return "\(days) 天後到期"
    }
}
