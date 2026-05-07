import SwiftUI

/// The flagship manual-entry sheet. Optimised for <3-second add:
///   1. Amount field auto-focused on the calculator keypad
///   2. Category chips immediately below
///   3. Merchant / item / date / note available immediately without extra taps
///   4. Save buttons in thumb-reach at the bottom
///
/// Use as a `.sheet` from any host. Pass an existing transaction to edit;
/// omit it (or pass nil) for add mode.
struct AddTransactionView: View {
    @Environment(\.locale) private var locale

    let editing: DBTransaction?
    let initialType: TransactionType
    var onComplete: ((DBTransaction?) -> Void)?

    @State private var vm = AddTransactionViewModel()
    @State private var showDetails: Bool = true
    @Environment(\.dismiss) private var dismiss

    init(
        editing: DBTransaction? = nil,
        initialType: TransactionType = .expense,
        onComplete: ((DBTransaction?) -> Void)? = nil
    ) {
        self.editing = editing
        self.initialType = initialType
        self.onComplete = onComplete
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    typeSelector
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                        .padding(.top, DesignTokens.Spacing.sm)

                    AmountField(amount: $vm.amount)

                    if !vm.visibleCategories.isEmpty {
                        CategoryPicker(
                            categories: vm.visibleCategories,
                            selectedId: $vm.selectedCategoryId
                        )
                    } else {
                        Text("尚無分類")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }

                    detailsSection
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.bottom, 120) // leave room for sticky save bar
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                saveBar
                    .background(DesignTokens.Color.surfaceBackground.opacity(0.95))
            }
            .navigationTitle(vm.isEditing ? "編輯交易" : "記一筆")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
            .task {
                if let editing {
                    await vm.bootstrap(mode: .edit(editing))
                } else {
                    await vm.bootstrap(mode: .add, initialType: initialType)
                }
            }
            .alert("儲存失敗", isPresented: errorBinding) {
                Button("好") { vm.error = nil }
            } message: {
                Text(vm.error ?? "")
            }
        }
    }

    // MARK: - Type selector

    private var typeSelector: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            typeButton(.expense, label: locale.countinUsesEnglish ? "Expense" : "消費", icon: "cart")
            typeButton(.income, label: locale.countinUsesEnglish ? "Income" : "收入", icon: "arrow.down.circle")
        }
    }

    private func typeButton(_ type: TransactionType, label: String, icon: String) -> some View {
        let selected = vm.transactionType == type
        return Button {
            vm.selectType(type)
            HapticFeedback.selection.play()
        } label: {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: icon)
                Text(label)
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(selected ? DesignTokens.Color.accent : DesignTokens.Color.surfaceElevated)
            .foregroundStyle(selected ? .white : DesignTokens.Color.textPrimary)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable)
    }

    // MARK: - Details

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Button {
                withAnimation(DesignTokens.Motion.spring) { showDetails.toggle() }
            } label: {
                HStack {
                    Text(showDetails ? expandedDetailsTitle : collapsedDetailsTitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DesignTokens.Color.accent)
                    Spacer()
                    Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                        .font(.footnote)
                        .foregroundStyle(DesignTokens.Color.accent)
                }
            }
            .buttonStyle(.pressable)

            if showDetails {
                VStack(spacing: DesignTokens.Spacing.md) {
                    merchantField
                    if vm.transactionType != .income {
                        itemsField
                    }
                    DatePicker(
                        "時間",
                        selection: $vm.date,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .font(.subheadline)
                    TextField(notePlaceholder, text: $vm.note, axis: .vertical)
                        .font(.subheadline)
                        .lineLimit(2...4)
                        .padding(DesignTokens.Spacing.md)
                        .background(DesignTokens.Color.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var expandedDetailsTitle: String {
        if locale.countinUsesEnglish {
            return vm.transactionType == .income ? "Hide source / note / date" : "Hide note / merchant / date"
        }
        return vm.transactionType == .income ? "收合收入來源 / 說明 / 日期" : "收合備註 / 商家 / 日期"
    }

    private var collapsedDetailsTitle: String {
        if locale.countinUsesEnglish {
            return vm.transactionType == .income ? "Show source / note / date" : "Show note / merchant / date"
        }
        return vm.transactionType == .income ? "顯示收入來源 / 說明 / 日期" : "顯示備註 / 商家 / 日期"
    }

    private var notePlaceholder: String {
        if locale.countinUsesEnglish {
            return vm.transactionType == .income ? "Income note (optional)" : "Note (optional)"
        }
        return vm.transactionType == .income ? "收入說明（選填）" : "備註（選填）"
    }

    private var merchantField: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: vm.transactionType == .income ? "text.badge.plus" : "storefront")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(vm.transactionType == .income
                     ? (locale.countinUsesEnglish ? "Income Source" : "收入來源")
                     : (locale.countinUsesEnglish ? "Merchant" : "商家"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                if !vm.merchantName.isEmpty {
                    Spacer()
                    Button {
                        vm.merchantName = ""
                        HapticFeedback.selection.play()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textTertiary)
                    }
                }
            }

            let chipSource = vm.sourceSuggestions
            if !chipSource.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        ForEach(chipSource) { suggestion in
                            merchantChip(suggestion)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }

            TextField(sourcePlaceholder, text: $vm.merchantName)
                .font(.subheadline)
                .padding(DesignTokens.Spacing.md)
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                .onChange(of: vm.merchantName) { _, _ in
                    Task { await vm.refreshMerchantSuggestions() }
                }
        }
    }

    private var sourcePlaceholder: String {
        if locale.countinUsesEnglish {
            return vm.transactionType == .income
                ? "Salary, freelance, dividends"
                : "Enter a merchant or choose above"
        }
        return vm.transactionType == .income ? "如：薪資、接案、配息" : "輸入新店家或從上方選擇"
    }

    private func merchantChip(_ suggestion: MerchantSuggestion) -> some View {
        let isSelected = vm.merchantName == suggestion.name
        return Button {
            vm.applyMerchantSuggestion(suggestion)
            HapticFeedback.selection.play()
        } label: {
            HStack(spacing: 4) {
                Text(suggestion.name.localizedCategoryName(locale: locale))
                    .font(.caption.weight(.medium))
                if suggestion.frequency > 1 {
                    Text("\(suggestion.frequency)")
                        .font(.caption2)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.md)
            .padding(.vertical, DesignTokens.Spacing.xs)
            .background(
                Capsule().fill(
                    isSelected
                    ? DesignTokens.Color.accent.opacity(0.15)
                    : DesignTokens.Color.surfaceElevated
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? DesignTokens.Color.accent : .clear,
                    lineWidth: 1
                )
            )
            .foregroundStyle(isSelected ? DesignTokens.Color.accent : DesignTokens.Color.textPrimary)
        }
        .buttonStyle(.pressable)
    }

    private var itemsField: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: "bag")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text("商品")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
            TextField(
                locale.countinUsesEnglish ? "Milk, bread, apples (optional)" : "如：牛奶, 麵包, 蘋果（選填）",
                text: $vm.items,
                axis: .vertical
            )
            .font(.subheadline)
            .lineLimit(1...4)
            .padding(DesignTokens.Spacing.md)
            .background(DesignTokens.Color.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
    }

    // MARK: - Save bar

    private var saveBar: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            if !vm.isEditing {
                Button {
                    Task { await saveAndChain() }
                } label: {
                    Text("儲存並再記")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(DesignTokens.Color.surfaceElevated)
                        .foregroundStyle(vm.canSave ? DesignTokens.Color.accent : DesignTokens.Color.textTertiary)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                }
                .buttonStyle(.pressable)
                .disabled(!vm.canSave)
            }

            Button {
                Task { await saveAndDismiss() }
            } label: {
                Text(LocalizedStringKey(vm.isEditing ? "更新" : "儲存"))
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(vm.canSave ? DesignTokens.Color.accent : DesignTokens.Color.surfaceElevated)
                    .foregroundStyle(vm.canSave ? .white : DesignTokens.Color.textTertiary)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }
            .buttonStyle(.pressable)
            .disabled(!vm.canSave)
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
    }

    // MARK: - Actions

    private func saveAndDismiss() async {
        let saved = await vm.save()
        if saved != nil {
            onComplete?(saved)
            dismiss()
        }
    }

    private func saveAndChain() async {
        let saved = await vm.save()
        if saved != nil {
            onComplete?(saved)
            vm.resetForChainEntry()
        }
    }

    // MARK: - Bindings

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { vm.error != nil },
            set: { newValue in if !newValue { vm.error = nil } }
        )
    }
}
