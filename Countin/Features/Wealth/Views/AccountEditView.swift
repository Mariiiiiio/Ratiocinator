import SwiftUI

/// Add or edit a single asset account: type, name, balance, optional note.
struct AccountEditView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moduleAccent) private var accent

    let editing: Account?
    var onComplete: (() -> Void)?

    @State private var accountType: AccountType = .cash
    @State private var name: String = ""
    @State private var balance: Double = 0
    @State private var notes: String = ""
    @State private var isSaving = false
    @State private var error: String?

    private let repo = AccountRepository()

    private var isEditing: Bool { editing != nil }
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    typePicker

                    AmountField(amount: $balance)

                    formSection
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                saveBar.background(DesignTokens.Color.surfaceBackground.opacity(0.95))
            }
            .navigationTitle(isEditing
                             ? (locale.countinUsesEnglish ? "Edit Account" : "編輯帳戶")
                             : (locale.countinUsesEnglish ? "Add Account" : "新增帳戶"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.countinUsesEnglish ? "Cancel" : "取消") { dismiss() }
                }
            }
            .task { bootstrap() }
            .alert(locale.countinUsesEnglish ? "Save Failed" : "儲存失敗", isPresented: errorBinding) {
                Button(locale.countinUsesEnglish ? "OK" : "好") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var typePicker: some View {
        Picker("", selection: $accountType) {
            ForEach(AccountType.allCases, id: \.self) { type in
                Label(type.displayName(locale: locale), systemImage: type.sfSymbol).tag(type)
            }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.md)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.top, DesignTokens.Spacing.sm)
    }

    private var formSection: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            field(label: locale.countinUsesEnglish ? "Account Name" : "帳戶名稱", icon: "wallet.bifold") {
                TextField(locale.countinUsesEnglish ? "e.g. Cash, E.Sun Bank" : "如：現金、玉山銀行", text: $name)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }

            field(label: locale.countinUsesEnglish ? "Note (optional)" : "備註（選填）", icon: "note.text") {
                TextField(locale.countinUsesEnglish ? "e.g. account ****1234" : "如：帳號 ****1234", text: $notes, axis: .vertical)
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
                Image(systemName: icon).font(.caption)
                Text(label).font(.caption.weight(.medium))
            }
            .foregroundStyle(DesignTokens.Color.textSecondary)
            content()
        }
    }

    private var saveBar: some View {
        Button {
            Task { await save() }
        } label: {
            Text(isEditing
                 ? (locale.countinUsesEnglish ? "Update" : "更新")
                 : (locale.countinUsesEnglish ? "Save" : "儲存"))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(canSave ? accent : DesignTokens.Color.surfaceElevated)
                .foregroundStyle(canSave ? .white : DesignTokens.Color.textTertiary)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable)
        .disabled(!canSave)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
    }

    private func bootstrap() {
        guard let editing else { return }
        accountType = editing.accountType
        name = editing.bankName
        balance = editing.currentBalance
        notes = editing.notes ?? ""
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            if let editing {
                var updated = editing
                updated.accountType = accountType
                updated.bankName = trimmedName
                updated.currentBalance = balance
                updated.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
                _ = try await repo.update(updated)
            } else {
                var new = Account(bankName: trimmedName, accountType: accountType, currentBalance: balance)
                new.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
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
