import SwiftUI

/// Add/edit a single budget. Picks an expense category (or "全部支出" total)
/// and sets a monthly amount.
struct BudgetEditView: View {
    @Environment(\.locale) private var locale

    let editing: Budget?
    var onComplete: ((Budget?) -> Void)?

    @State private var amount: Double = 0
    @State private var selectedCategoryId: String?
    @State private var availableCategories: [Category] = []
    @State private var existingByCategory: [String?: Budget] = [:]
    @State private var resetDay: Int = 1
    @State private var resetTime: Date = Calendar.current.date(from: DateComponents(hour: 0, minute: 0)) ?? Date()
    @State private var carryoverEnabled = false
    @State private var isSaving = false
    @State private var error: String?

    @Environment(\.dismiss) private var dismiss

    private let repo = BudgetRepository()
    private let catRepo = CategoryRepository()

    private var isEditing: Bool { editing != nil }

    private var canSave: Bool {
        amount > 0 && !isSaving
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    AmountField(amount: $amount)

                    categorySection
                        .padding(.horizontal, DesignTokens.Spacing.lg)

                    resetScheduleSection
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                saveBar
                    .background(DesignTokens.Color.surfaceBackground.opacity(0.95))
            }
            .navigationTitle(isEditing ? "編輯預算" : "新增預算")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
            .task { await bootstrap() }
            .alert("儲存失敗", isPresented: errorBinding) {
                Button("好") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text("分類")
                .font(.headline)

            categoryGrid
        }
    }

    private var categoryGrid: some View {
        let columns = [GridItem(.adaptive(minimum: 110), spacing: DesignTokens.Spacing.sm)]
        return LazyVGrid(columns: columns, spacing: DesignTokens.Spacing.sm) {
            // "All" budget option
            CategoryButton(
                label: "全部支出".localizedCategoryName(locale: locale),
                icon: "circle.grid.2x2",
                colorHex: "#888888",
                isSelected: selectedCategoryId == nil,
                isDisabled: existingByCategory[String?.none] != nil && (editing?.categoryId != nil || editing == nil),
                action: { selectedCategoryId = nil }
            )

            ForEach(expenseCategories) { category in
                let alreadyTaken = existingByCategory[category.id] != nil && editing?.categoryId != category.id
                CategoryButton(
                    label: category.displayName(locale: locale),
                    icon: category.sfSymbol,
                    colorHex: category.color,
                    isSelected: selectedCategoryId == category.id,
                    isDisabled: alreadyTaken,
                    action: { selectedCategoryId = category.id }
                )
            }
        }
    }

    private var expenseCategories: [Category] {
        availableCategories.filter {
            $0.transactionType == "expense" || $0.transactionType == nil
        }
    }

    // MARK: - Reset schedule

    private var resetScheduleSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text("每月重置時間")
                .font(.headline)

            VStack(spacing: 0) {
                Picker("重置日", selection: $resetDay) {
                    ForEach(1...31, id: \.self) { day in
                        Text(locale.ratiocinatorUsesEnglish ? "Day \(day)" : "\(day) 日").tag(day)
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.md)
                .padding(.vertical, DesignTokens.Spacing.sm)

                Divider()

                DatePicker(
                    "重置時間",
                    selection: $resetTime,
                    displayedComponents: .hourAndMinute
                )
                .padding(.horizontal, DesignTokens.Spacing.md)
                .padding(.vertical, DesignTokens.Spacing.sm)
            }
            .background(DesignTokens.Color.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))

            Text(resetPreview)
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.textSecondary)

            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Toggle(locale.ratiocinatorUsesEnglish ? "Carry over last period" : "結轉上期剩餘", isOn: $carryoverEnabled)
                    .padding(.horizontal, DesignTokens.Spacing.md)
                    .padding(.vertical, DesignTokens.Spacing.sm)
                    .background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
                Text(locale.ratiocinatorUsesEnglish
                     ? "Last period's unspent amount adds to this period's limit; overruns subtract."
                     : "上期沒花完的額度會加到本期，超支則會扣掉。")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
        }
    }

    private var resetPreview: String {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: resetTime)
        let f = NumberFormatter()
        f.minimumIntegerDigits = 2
        let hh = f.string(from: NSNumber(value: comps.hour ?? 0)) ?? "00"
        let mm = f.string(from: NSNumber(value: comps.minute ?? 0)) ?? "00"
        return locale.ratiocinatorUsesEnglish
            ? "Resets monthly on day \(resetDay) at \(hh):\(mm)"
            : "每月 \(resetDay) 日 \(hh):\(mm) 重置"
    }

    private var saveBar: some View {
        Button {
            Task { await save() }
        } label: {
            Text(LocalizedStringKey(isEditing ? "更新" : "儲存"))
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

    private func bootstrap() async {
        do {
            availableCategories = try await catRepo.findOrdered()
            let allBudgets = try await repo.findAll()
            existingByCategory = Dictionary(uniqueKeysWithValues: allBudgets.map { ($0.categoryId, $0) })
            if let editing {
                amount = editing.monthlyAmount
                selectedCategoryId = editing.categoryId
                resetDay = editing.resetDayOfMonth
                carryoverEnabled = editing.carryoverEnabled
                if let date = Calendar.current.date(from: DateComponents(
                    hour: editing.resetHour, minute: editing.resetMinute
                )) {
                    resetTime = date
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }

        let comps = Calendar.current.dateComponents([.hour, .minute], from: resetTime)
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0

        do {
            if let editing {
                var updated = editing
                updated.monthlyAmount = amount
                updated.categoryId = selectedCategoryId
                updated.resetDayOfMonth = resetDay
                updated.resetHour = hour
                updated.resetMinute = minute
                updated.carryoverEnabled = carryoverEnabled
                let saved = try await repo.update(updated)
                HapticFeedback.success.play()
                onComplete?(saved)
            } else {
                let new = Budget(
                    categoryId: selectedCategoryId,
                    monthlyAmount: amount,
                    resetDayOfMonth: resetDay,
                    resetHour: hour,
                    resetMinute: minute,
                    carryoverEnabled: carryoverEnabled
                )
                let saved = try await repo.create(new)
                HapticFeedback.success.play()
                // First-budget moment is the natural time to ask for notification permission
                Task { _ = await BudgetNotificationService.shared.requestPermissionIfNeeded() }
                onComplete?(saved)
            }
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

private struct CategoryButton: View {
    let label: String
    let icon: String
    let colorHex: String
    let isSelected: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button {
            HapticFeedback.selection.play()
            action()
        } label: {
            VStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(Color(hex: colorHex))
                Text(LocalizedStringKey(label))
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DesignTokens.Spacing.md)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card)
                    .fill(isSelected
                          ? Color(hex: colorHex).opacity(0.15)
                          : DesignTokens.Color.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card)
                    .strokeBorder(
                        isSelected ? Color(hex: colorHex) : Color.clear,
                        lineWidth: 1.5
                    )
            )
            .opacity(isDisabled ? 0.35 : 1)
        }
        .buttonStyle(.pressable)
        .disabled(isDisabled)
    }
}
