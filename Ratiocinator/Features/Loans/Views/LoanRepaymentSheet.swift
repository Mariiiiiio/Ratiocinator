import SwiftUI

/// Record a partial or full repayment against an outstanding loan.
struct LoanRepaymentSheet: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    let loan: Loan
    var onComplete: (() -> Void)?

    @State private var amount: Double
    @State private var repaymentDate = Date()
    @State private var note = ""
    @State private var isSaving = false
    @State private var error: String?

    private let service = LoanService.shared

    init(loan: Loan, onComplete: (() -> Void)? = nil) {
        self.loan = loan
        self.onComplete = onComplete
        _amount = State(initialValue: loan.outstandingAmount)
    }

    private var canSave: Bool { amount > 0 && !isSaving }

    private var settlesLoan: Bool { amount >= loan.outstandingAmount - 0.005 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    header
                    AmountField(amount: $amount)
                    quickFill
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                    detailFields
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { saveBar }
            .navigationTitle(locale.ratiocinatorUsesEnglish ? "Record Repayment" : "記錄還款")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.ratiocinatorUsesEnglish ? "Cancel" : "取消") { dismiss() }
                }
            }
            .alert(locale.ratiocinatorUsesEnglish ? "Save Failed" : "儲存失敗", isPresented: errorBinding) {
                Button(locale.ratiocinatorUsesEnglish ? "OK" : "好") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var header: some View {
        VStack(spacing: DesignTokens.Spacing.xs) {
            Text(loan.counterparty)
                .font(.headline)
            Text((locale.ratiocinatorUsesEnglish ? "Outstanding " : "尚餘 ") + loan.outstandingAmount.twdString(locale: locale))
                .font(.subheadline)
                .foregroundStyle(loan.kind == .lend ? DesignTokens.Color.income : DesignTokens.Color.expense)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, DesignTokens.Spacing.md)
    }

    private var quickFill: some View {
        Button {
            HapticFeedback.selection.play()
            amount = loan.outstandingAmount
        } label: {
            Text(locale.ratiocinatorUsesEnglish ? "Pay in full" : "全額還清")
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(DesignTokens.Color.surfaceElevated)
                .foregroundStyle(DesignTokens.Color.accent)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable)
    }

    /// 還款時間（可補記過去的還款）+ 備註。
    private var detailFields: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            DatePicker(
                locale.ratiocinatorUsesEnglish ? "Repayment Date" : "還款時間",
                selection: $repaymentDate,
                in: ...Date(),
                displayedComponents: [.date, .hourAndMinute]
            )
            .font(.subheadline)

            TextField(
                locale.ratiocinatorUsesEnglish ? "Note (optional)" : "備註（選填）",
                text: $note
            )
            .font(.subheadline)
            .padding(DesignTokens.Spacing.md)
            .background(DesignTokens.Color.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
    }

    private var saveBar: some View {
        Button {
            Task { await save() }
        } label: {
            Text(settlesLoan
                 ? (locale.ratiocinatorUsesEnglish ? "Settle Loan" : "結清")
                 : (locale.ratiocinatorUsesEnglish ? "Record Repayment" : "記錄還款"))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(canSave ? DesignTokens.Color.accent : DesignTokens.Color.surfaceElevated)
                .foregroundStyle(canSave ? .white : DesignTokens.Color.textTertiary)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable)
        .disabled(!canSave)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
            _ = try await service.recordRepayment(
                loanId: loan.id,
                amount: amount,
                date: repaymentDate,
                note: trimmedNote.isEmpty ? nil : trimmedNote
            )
            HapticFeedback.success.play()
            onComplete?()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            HapticFeedback.error.play()
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { error != nil },
            set: { newValue in if !newValue { error = nil } }
        )
    }
}
