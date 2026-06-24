import SwiftUI

/// 內部轉帳 — move cash between the 記帳 wallet and the 理財 wallet. Not counted
/// as income/expense; it just shifts each wallet's balance.
struct InternalTransferView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moduleAccent) private var accent

    var onComplete: (() -> Void)?

    @State private var direction: InternalTransferService.Direction = .toFinance
    @State private var amount: Double = 0
    @State private var note: String = ""
    @State private var accountingBalance: Double = 0
    @State private var financeCash: Double = 0
    @State private var isSaving = false
    @State private var error: String?

    private let service = InternalTransferService.shared
    private let txRepo = TransactionRepository()
    private let walletService = FinanceWalletService.shared

    private var canSave: Bool { amount > 0 && !isSaving }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    directionPicker
                    balances
                    AmountField(amount: $amount)
                    noteField
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { saveBar }
            .navigationTitle(locale.countinUsesEnglish ? "Transfer" : "內部轉帳")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.countinUsesEnglish ? "Cancel" : "取消") { dismiss() }
                }
            }
            .task { await loadBalances() }
            .alert(locale.countinUsesEnglish ? "Transfer Failed" : "轉帳失敗", isPresented: errorBinding) {
                Button(locale.countinUsesEnglish ? "OK" : "好") { error = nil }
            } message: { Text(error ?? "") }
        }
    }

    private var directionPicker: some View {
        Picker("", selection: $direction) {
            Text(locale.countinUsesEnglish ? "記帳 → 理財" : "記帳 → 理財").tag(InternalTransferService.Direction.toFinance)
            Text(locale.countinUsesEnglish ? "理財 → 記帳" : "理財 → 記帳").tag(InternalTransferService.Direction.toAccounting)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.top, DesignTokens.Spacing.sm)
    }

    private var balances: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            walletChip(title: locale.countinUsesEnglish ? "記帳 wallet" : "記帳錢包", value: accountingBalance,
                       highlighted: direction == .toFinance)
            Image(systemName: direction == .toFinance ? "arrow.right" : "arrow.left")
                .foregroundStyle(accent)
            walletChip(title: locale.countinUsesEnglish ? "理財 wallet" : "理財錢包", value: financeCash,
                       highlighted: direction == .toAccounting)
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
    }

    private func walletChip(title: String, value: Double, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(DesignTokens.Color.textSecondary)
            Text(value.twdString(locale: locale))
                .font(DesignTokens.Typography.amountInline(size: 14))
                .foregroundStyle(DesignTokens.Color.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.sm)
        .background(highlighted ? accent.opacity(0.12) : DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: 4) {
                Image(systemName: "note.text").font(.caption)
                Text(locale.countinUsesEnglish ? "Note (optional)" : "備註（選填）").font(.caption.weight(.medium))
            }
            .foregroundStyle(DesignTokens.Color.textSecondary)
            TextField(locale.countinUsesEnglish ? "e.g. monthly investing" : "如：每月定期定額", text: $note)
                .padding(DesignTokens.Spacing.md)
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
    }

    private var saveBar: some View {
        Button { Task { await save() } } label: {
            Text(locale.countinUsesEnglish ? "Confirm Transfer" : "確認轉帳")
                .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).frame(height: 50)
                .background(canSave ? accent : DesignTokens.Color.surfaceElevated)
                .foregroundStyle(canSave ? .white : DesignTokens.Color.textTertiary)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable).disabled(!canSave)
        .padding(.horizontal, DesignTokens.Spacing.lg).padding(.vertical, DesignTokens.Spacing.md)
    }

    private func loadBalances() async {
        accountingBalance = (try? await txRepo.cumulativeSurplus()) ?? 0
        financeCash = (try? await walletService.cashBalance()) ?? 0
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await service.transfer(direction: direction, amount: amount,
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
