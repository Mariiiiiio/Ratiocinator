import SwiftUI

/// The flagship manual-entry sheet. Optimised for <3-second add:
///   1. Amount field auto-focused on the calculator keypad
///   2. Category chips immediately below
///   3. Optional merchant / date / note tucked in a collapsed details section
///   4. Save buttons in thumb-reach at the bottom
///
/// Use as a `.sheet` from any host. Pass an existing transaction to edit;
/// omit it (or pass nil) for add mode.
struct AddTransactionView: View {

    let editing: DBTransaction?
    var onComplete: ((DBTransaction?) -> Void)?

    @State private var vm = AddTransactionViewModel()
    @State private var showDetails: Bool = false
    @Environment(\.dismiss) private var dismiss

    init(editing: DBTransaction? = nil, onComplete: ((DBTransaction?) -> Void)? = nil) {
        self.editing = editing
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
                    await vm.bootstrap(mode: .add)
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
            typeButton(.expense, label: "消費", icon: "cart")
            typeButton(.income, label: "收入", icon: "arrow.down.circle")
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

    // MARK: - Details (collapsed by default)

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Button {
                withAnimation(DesignTokens.Motion.spring) { showDetails.toggle() }
            } label: {
                HStack {
                    Text(showDetails ? "收合詳情" : "新增備註 / 商家 / 日期")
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
                    itemsField
                    DatePicker(
                        "時間",
                        selection: $vm.date,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .font(.subheadline)
                    TextField("備註（選填）", text: $vm.note, axis: .vertical)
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

    private var merchantField: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: "storefront")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text("商家")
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

            // Quick-pick chips: matches when typing, recent merchants otherwise
            let chipSource = vm.merchantSuggestions.isEmpty
                ? vm.recentMerchants
                : vm.merchantSuggestions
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

            TextField("輸入新店家或從上方選擇", text: $vm.merchantName)
                .font(.subheadline)
                .padding(DesignTokens.Spacing.md)
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                .onChange(of: vm.merchantName) { _, _ in
                    Task { await vm.refreshMerchantSuggestions() }
                }
        }
    }

    private func merchantChip(_ suggestion: MerchantSuggestion) -> some View {
        let isSelected = vm.merchantName == suggestion.name
        return Button {
            vm.applyMerchantSuggestion(suggestion)
            HapticFeedback.selection.play()
        } label: {
            HStack(spacing: 4) {
                Text(suggestion.name)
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
                "如：牛奶, 麵包, 蘋果（選填）",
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
                Text(vm.isEditing ? "更新" : "儲存")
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
