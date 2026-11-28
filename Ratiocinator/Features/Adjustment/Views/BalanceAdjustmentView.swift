import SwiftUI

/// 帳務校正 — the user enters their real current balance; the app posts a single
/// income/expense correction so the book balance matches reality.
struct BalanceAdjustmentView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var onComplete: (() -> Void)?

    @State private var book: Double = 0
    @State private var actual: Double = 0
    @State private var loaded = false
    @State private var isSaving = false
    @State private var error: String?

    private let service = BalanceAdjustmentService.shared

    private var diff: Double { actual - book }
    private var canSave: Bool { loaded && abs(diff) >= 0.01 && !isSaving }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    explanation
                        .padding(.horizontal, DesignTokens.Spacing.lg)

                    bookBalanceRow
                        .padding(.horizontal, DesignTokens.Spacing.lg)

                    Text(locale.ratiocinatorUsesEnglish ? "Actual balance you hold" : "你實際持有的餘額")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .frame(maxWidth: .infinity)

                    AmountField(amount: $actual)

                    resultPreview
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { saveBar }
            .navigationTitle(locale.ratiocinatorUsesEnglish ? "Balance Adjustment" : "帳務校正")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.ratiocinatorUsesEnglish ? "Cancel" : "取消") { dismiss() }
                }
            }
            .task { await bootstrap() }
            .alert(locale.ratiocinatorUsesEnglish ? "Save Failed" : "儲存失敗", isPresented: errorBinding) {
                Button(locale.ratiocinatorUsesEnglish ? "OK" : "好") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var explanation: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.sm) {
            Image(systemName: "info.circle")
                .foregroundStyle(DesignTokens.Color.accent)
            Text(locale.ratiocinatorUsesEnglish
                 ? "Enter the balance you actually hold. We'll add one adjustment record so your books match reality."
                 : "輸入你目前實際持有的金額，系統會自動建立一筆「帳務校正」紀錄，讓帳面與實際一致。")
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
    }

    private var bookBalanceRow: some View {
        HStack {
            Text(locale.ratiocinatorUsesEnglish ? "Book balance" : "目前帳面餘額")
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Spacer()
            Text(loaded ? book.twdString(locale: locale) : "—")
                .font(DesignTokens.Typography.amountInline())
                .foregroundStyle(DesignTokens.Color.textPrimary)
        }
        .padding(DesignTokens.Spacing.md)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
    }

    @ViewBuilder
    private var resultPreview: some View {
        if loaded {
            VStack(spacing: DesignTokens.Spacing.sm) {
                // The resulting balance always equals what the user entered.
                HStack {
                    Text(locale.ratiocinatorUsesEnglish ? "Balance after adjustment" : "校正後帳面餘額")
                        .font(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    Spacer()
                    Text(actual.twdString(locale: locale))
                        .font(DesignTokens.Typography.amountInline())
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                }

                if abs(diff) < 0.01 {
                    Label(locale.ratiocinatorUsesEnglish ? "Book already matches actual — no record needed"
                                                    : "帳面已等於實際餘額，無需校正",
                          systemImage: "checkmark.circle")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    let isIncome = diff > 0
                    let color = isIncome ? DesignTokens.Color.income : DesignTokens.Color.expense
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        Image(systemName: isIncome ? "plus.circle.fill" : "minus.circle.fill")
                            .foregroundStyle(color)
                        Text(adjustmentDescription(isIncome: isIncome))
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                        Spacer()
                        Text((isIncome ? "+" : "−") + abs(diff).twdString(locale: locale))
                            .font(DesignTokens.Typography.amountInline(size: 14))
                            .foregroundStyle(color)
                    }
                }
            }
            .padding(DesignTokens.Spacing.md)
            .background(DesignTokens.Color.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
    }

    private func adjustmentDescription(isIncome: Bool) -> String {
        if locale.ratiocinatorUsesEnglish {
            return isIncome ? "Adds an income adjustment" : "Adds an expense adjustment"
        }
        return isIncome ? "將新增一筆收入校正" : "將新增一筆支出校正"
    }

    private var saveBar: some View {
        Button {
            Task { await save() }
        } label: {
            Text(locale.ratiocinatorUsesEnglish ? "Create Adjustment" : "建立校正紀錄")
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

    private func bootstrap() async {
        do {
            book = try await service.currentBookBalance()
            actual = book
            loaded = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await service.adjust(toActual: actual)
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
