import SwiftUI

/// 借還款詳情：金額進度、借貸/到期日期、備註，以及完整還款歷史（何時、還多少）。
struct LoanDetailView: View {
    @Environment(\.locale) private var locale

    let loanId: String
    var onChanged: (() -> Void)?

    @State private var loan: Loan?
    @State private var repayments: [LoanRepayment] = []
    @State private var showRepay = false
    @State private var showEdit = false

    private let service = LoanService.shared

    var body: some View {
        List {
            if let loan {
                headerSection(loan)
                infoSection(loan)
                historySection
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(loan?.counterparty ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(locale.ratiocinatorUsesEnglish ? "Edit" : "編輯") { showEdit = true }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let loan, loan.status == .outstanding {
                repayButton(loan)
                    .background(DesignTokens.Color.surfaceBackground.opacity(0.95))
            }
        }
        .task { await load() }
        .sheet(isPresented: $showRepay) {
            if let loan {
                LoanRepaymentSheet(loan: loan) {
                    Task { await load() }
                    onChanged?()
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            if let loan {
                LoanEditView(editing: loan) {
                    Task { await load() }
                    onChanged?()
                }
            }
        }
    }

    private func load() async {
        loan = try? await LoanRepository().findById(loanId)
        repayments = (try? await service.repayments(loanId: loanId)) ?? []
    }

    // MARK: - Sections

    private func headerSection(_ loan: Loan) -> some View {
        let tint = loan.kind == .lend ? DesignTokens.Color.income : DesignTokens.Color.expense
        let repaid = loan.principal - loan.outstandingAmount
        return Section {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                HStack {
                    Text(loan.kind.displayName(locale: locale))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, DesignTokens.Spacing.sm)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(tint.opacity(0.15)))
                        .foregroundStyle(tint)
                    Spacer()
                    if loan.status == .settled {
                        Text(locale.ratiocinatorUsesEnglish ? "Settled" : "已結清")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textTertiary)
                    }
                }
                Text(loan.outstandingAmount.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountHero(size: 32))
                    .foregroundStyle(loan.status == .settled ? DesignTokens.Color.textTertiary : tint)
                ProgressView(value: loan.principal > 0 ? repaid / loan.principal : 0)
                    .tint(tint)
                Text(locale.ratiocinatorUsesEnglish
                     ? "Repaid \(repaid.twdString(locale: locale)) of \(loan.principal.twdString(locale: locale))"
                     : "已還 \(repaid.twdString(locale: locale))／原 \(loan.principal.twdString(locale: locale))")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
            .padding(.vertical, DesignTokens.Spacing.xs)
        }
    }

    private func infoSection(_ loan: Loan) -> some View {
        Section {
            LabeledContent(locale.ratiocinatorUsesEnglish ? "Loan Date" : "借貸日期") {
                Text(loan.loanDate.formatted(date: .abbreviated, time: .omitted))
            }
            if let due = loan.dueDate {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Due Date" : "預計還款日") {
                    Text(due.formatted(date: .abbreviated, time: .omitted))
                        .foregroundStyle(loan.isOverdue ? DesignTokens.Color.expense : DesignTokens.Color.textPrimary)
                }
                if let days = loan.daysUntilDue() {
                    LabeledContent(locale.ratiocinatorUsesEnglish ? "Countdown" : "倒數") {
                        Text(countdownText(days))
                            .foregroundStyle(days < 0 ? DesignTokens.Color.expense : DesignTokens.Color.textSecondary)
                    }
                }
            }
            if let note = loan.note, !note.isEmpty {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Note" : "備註") {
                    Text(note)
                }
            }
        }
    }

    @ViewBuilder
    private var historySection: some View {
        Section(locale.ratiocinatorUsesEnglish ? "Repayment History" : "還款紀錄") {
            if repayments.isEmpty {
                Text(locale.ratiocinatorUsesEnglish ? "No repayments yet." : "尚無還款紀錄。")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            } else {
                ForEach(repayments) { repayment in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(repayment.repaymentDate.formatted(date: .abbreviated, time: .shortened))
                                .font(.subheadline)
                            if let note = repayment.note, !note.isEmpty {
                                Text(note)
                                    .font(.caption)
                                    .foregroundStyle(DesignTokens.Color.textSecondary)
                            }
                        }
                        Spacer()
                        Text(repayment.amount.twdString(locale: locale))
                            .font(DesignTokens.Typography.amountInline())
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func repayButton(_ loan: Loan) -> some View {
        Button {
            showRepay = true
        } label: {
            Text(locale.ratiocinatorUsesEnglish ? "Record Repayment" : "記錄還款")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(DesignTokens.Color.accent)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
    }

    private func countdownText(_ days: Int) -> String {
        if locale.ratiocinatorUsesEnglish {
            if days == 0 { return "Due today" }
            if days < 0 { return "Overdue by \(-days) days" }
            return "\(days) days left"
        }
        if days == 0 { return "今天到期" }
        if days < 0 { return "已逾期 \(-days) 天" }
        return "剩 \(days) 天"
    }
}
