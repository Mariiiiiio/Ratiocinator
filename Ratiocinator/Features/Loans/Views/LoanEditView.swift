import SwiftUI

/// Add or edit a single loan: direction (lend/borrow), counterparty, amount,
/// dates, and an optional note.
struct LoanEditView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    let editing: Loan?
    var onComplete: (() -> Void)?

    @State private var kind: Loan.Kind = .lend
    @State private var counterparty: String = ""
    @State private var amount: Double = 0
    @State private var loanDate: Date = Date()
    @State private var hasDueDate: Bool = false
    @State private var dueDate: Date = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
    @State private var note: String = ""
    @State private var isSaving = false
    @State private var error: String?

    private let repo = LoanRepository()

    private var isEditing: Bool { editing != nil }
    private var canSave: Bool {
        !counterparty.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        amount > 0 &&
        !isSaving
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    kindPicker

                    AmountField(amount: $amount)

                    formSection
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                saveBar
                    .background(DesignTokens.Color.surfaceBackground.opacity(0.95))
            }
            .navigationTitle(isEditing
                             ? (locale.ratiocinatorUsesEnglish ? "Edit Loan" : "編輯借還款")
                             : (locale.ratiocinatorUsesEnglish ? "Add Loan" : "新增借還款"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.ratiocinatorUsesEnglish ? "Cancel" : "取消") { dismiss() }
                }
            }
            .task { bootstrap() }
            .alert(locale.ratiocinatorUsesEnglish ? "Save Failed" : "儲存失敗", isPresented: errorBinding) {
                Button(locale.ratiocinatorUsesEnglish ? "OK" : "好") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    // MARK: - Kind picker

    private var kindPicker: some View {
        Picker("", selection: $kind) {
            ForEach(Loan.Kind.allCases) { k in
                Text(k.displayName(locale: locale)).tag(k)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.top, DesignTokens.Spacing.sm)
    }

    // MARK: - Form

    private var formSection: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            field(label: locale.ratiocinatorUsesEnglish ? "Counterparty" : "借貸對象", icon: "person") {
                TextField(locale.ratiocinatorUsesEnglish ? "e.g. Alex" : "如：小明", text: $counterparty)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }

            field(label: locale.ratiocinatorUsesEnglish ? "Date" : "借貸日期", icon: "calendar") {
                DatePicker("", selection: $loanDate, displayedComponents: .date)
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }

            field(label: locale.ratiocinatorUsesEnglish ? "Expected Repayment (optional)" : "預計還款日（選填）", icon: "calendar.badge.clock") {
                VStack(spacing: 0) {
                    Toggle(locale.ratiocinatorUsesEnglish ? "Set a due date" : "設定預計還款日", isOn: $hasDueDate)
                        .padding(.horizontal, DesignTokens.Spacing.md)
                        .padding(.vertical, DesignTokens.Spacing.sm)
                    if hasDueDate {
                        Divider()
                        DatePicker("", selection: $dueDate, displayedComponents: .date)
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, DesignTokens.Spacing.md)
                            .padding(.vertical, DesignTokens.Spacing.sm)
                    }
                }
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
            }

            field(label: locale.ratiocinatorUsesEnglish ? "Note (optional)" : "備註（選填）", icon: "note.text") {
                TextField(locale.ratiocinatorUsesEnglish ? "e.g. for dinner" : "如：聚餐先墊", text: $note, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }
        }
    }

    private func field<Content: View>(
        label: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption)
                Text(label)
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(DesignTokens.Color.textSecondary)
            content()
        }
    }

    // MARK: - Save bar

    private var saveBar: some View {
        Button {
            Task { await save() }
        } label: {
            Text(isEditing
                 ? (locale.ratiocinatorUsesEnglish ? "Update" : "更新")
                 : (locale.ratiocinatorUsesEnglish ? "Save" : "儲存"))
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

    // MARK: - Actions

    private func bootstrap() {
        guard let editing else { return }
        kind = editing.kind
        counterparty = editing.counterparty
        amount = editing.principal
        loanDate = editing.loanDate
        note = editing.note ?? ""
        if let due = editing.dueDate {
            hasDueDate = true
            dueDate = due
        }
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }

        let trimmedName = counterparty.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let due: Date? = hasDueDate ? dueDate : nil

        do {
            if let editing {
                var updated = editing
                updated.kind = kind
                updated.counterparty = trimmedName
                // Adjust outstanding by the same delta so a partially-repaid loan
                // keeps the repaid portion; settle/un-settle accordingly.
                let delta = amount - editing.principal
                updated.principal = amount
                updated.outstandingAmount = max(0, editing.outstandingAmount + delta)
                updated.status = updated.outstandingAmount <= 0.005 ? .settled : .outstanding
                updated.loanDate = loanDate
                updated.dueDate = due
                updated.note = trimmedNote.isEmpty ? nil : trimmedNote
                _ = try await repo.update(updated)
            } else {
                let new = Loan(
                    kind: kind,
                    counterparty: trimmedName,
                    principal: amount,
                    loanDate: loanDate,
                    dueDate: due,
                    note: trimmedNote.isEmpty ? nil : trimmedNote
                )
                _ = try await repo.create(new)
            }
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
