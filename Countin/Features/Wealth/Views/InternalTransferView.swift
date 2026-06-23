import SwiftUI

/// 內部轉帳 — move money between two of the user's accounts. Records a paired
/// transfer and shifts both balances; not counted as income/expense.
struct InternalTransferView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moduleAccent) private var accent

    var onComplete: (() -> Void)?

    @State private var accounts: [Account] = []
    @State private var sourceId: String?
    @State private var destId: String?
    @State private var amount: Double = 0
    @State private var note: String = ""
    @State private var isSaving = false
    @State private var error: String?

    private let accountRepo = AccountRepository()
    private let service = InternalTransferService.shared

    private var source: Account? { accounts.first { $0.id == sourceId } }
    private var dest: Account? { accounts.first { $0.id == destId } }
    private var canSave: Bool {
        source != nil && dest != nil && sourceId != destId && amount > 0 && !isSaving
    }

    var body: some View {
        NavigationStack {
            Group {
                if accounts.count < 2 {
                    ContentUnavailableView {
                        Label(locale.countinUsesEnglish ? "Need Two Accounts" : "需要兩個帳戶", systemImage: "arrow.left.arrow.right")
                    } description: {
                        Text(locale.countinUsesEnglish
                             ? "Add at least two accounts in My Wallet to move money between them."
                             : "請先在「我的錢包」建立至少兩個帳戶，才能在帳戶間轉帳。")
                    }
                } else {
                    form
                }
            }
            .navigationTitle(locale.countinUsesEnglish ? "Transfer" : "內部轉帳")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.countinUsesEnglish ? "Cancel" : "取消") { dismiss() }
                }
            }
            .task { await bootstrap() }
            .alert(locale.countinUsesEnglish ? "Transfer Failed" : "轉帳失敗", isPresented: errorBinding) {
                Button(locale.countinUsesEnglish ? "OK" : "好") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var form: some View {
        ScrollView {
            VStack(spacing: DesignTokens.Spacing.lg) {
                AmountField(amount: $amount)

                VStack(spacing: DesignTokens.Spacing.md) {
                    accountRow(label: locale.countinUsesEnglish ? "From" : "從", icon: "arrow.up.circle", selection: $sourceId, exclude: destId)
                    accountRow(label: locale.countinUsesEnglish ? "To" : "到", icon: "arrow.down.circle", selection: $destId, exclude: sourceId)

                    field(label: locale.countinUsesEnglish ? "Note (optional)" : "備註（選填）", icon: "note.text") {
                        TextField(locale.countinUsesEnglish ? "e.g. monthly investing" : "如：每月定期定額", text: $note)
                            .padding(DesignTokens.Spacing.md)
                            .background(DesignTokens.Color.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
            }
            .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { saveBar }
    }

    private func accountRow(label: String, icon: String, selection: Binding<String?>, exclude: String?) -> some View {
        field(label: label, icon: icon) {
            Menu {
                ForEach(accounts.filter { $0.id != exclude }) { account in
                    Button {
                        selection.wrappedValue = account.id
                    } label: {
                        Text("\(account.bankName)  ·  \(account.currentBalance.twdString(locale: locale))")
                    }
                }
            } label: {
                HStack {
                    Text(accounts.first { $0.id == selection.wrappedValue }?.bankName
                         ?? (locale.countinUsesEnglish ? "Select" : "選擇帳戶"))
                        .foregroundStyle(selection.wrappedValue == nil ? DesignTokens.Color.textTertiary : DesignTokens.Color.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(DesignTokens.Color.textTertiary)
                }
                .padding(DesignTokens.Spacing.md)
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }
        }
    }

    private func field<Content: View>(label: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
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
            Text(locale.countinUsesEnglish ? "Confirm Transfer" : "確認轉帳")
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

    private func bootstrap() async {
        do {
            accounts = try await accountRepo.findActive()
            if sourceId == nil { sourceId = accounts.first?.id }
            if destId == nil { destId = accounts.dropFirst().first?.id }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save() async {
        guard canSave, let source, let dest else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await service.transfer(from: source, to: dest, amount: amount,
                                           note: note.trimmingCharacters(in: .whitespacesAndNewlines))
            HapticFeedback.success.play()
            onComplete?()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            HapticFeedback.error.play()
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { error != nil }, set: { if !$0 { error = nil } })
    }
}
