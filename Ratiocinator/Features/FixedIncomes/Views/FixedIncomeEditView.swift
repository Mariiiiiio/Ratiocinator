import SwiftUI

struct FixedIncomeEditView: View {
    @Environment(\.locale) private var locale

    let editing: FixedIncome?
    var onComplete: ((FixedIncome?) -> Void)?

    @State private var name = ""
    @State private var amount: Double = 0
    @State private var payday = 1
    @State private var selectedCategoryId: String? = "cat_salary"
    @State private var status: FixedIncome.Status = .active
    @State private var notes = ""
    @State private var availableCategories: [Category] = []
    @State private var isSaving = false
    @State private var error: String?

    @Environment(\.dismiss) private var dismiss

    private let repo = FixedIncomeRepository()
    private let catRepo = CategoryRepository()

    private var isEditing: Bool { editing != nil }
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        amount > 0 &&
        !isSaving
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    if !isEditing {
                        presetPicker
                    }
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
            .navigationTitle(isEditing ? "編輯固定收入" : "新增固定收入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
            }
            .task { await bootstrap() }
            .alert("儲存失敗", isPresented: errorBinding) {
                Button("好") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var presetPicker: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.caption)
                Text("常用收入（點選快速填入）")
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(DesignTokens.Color.textSecondary)
            .padding(.horizontal, DesignTokens.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    presetChip(name: "薪資", icon: "building.2.fill", categoryId: "cat_salary")
                    presetChip(name: "接案收入", icon: "laptopcomputer", categoryId: "cat_income")
                    presetChip(name: "投資配息", icon: "chart.line.uptrend.xyaxis", categoryId: "cat_investment_income")
                    presetChip(name: "家人轉帳", icon: "person.2.fill", categoryId: "cat_income")
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func presetChip(name presetName: String, icon: String, categoryId: String?) -> some View {
        Button {
            HapticFeedback.selection.play()
            name = presetName
            selectedCategoryId = categoryId
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(DesignTokens.Color.income)
                Text(presetName.localizedCategoryName(locale: locale))
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
            }
            .frame(width: 92)
            .padding(.vertical, DesignTokens.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .fill(DesignTokens.Color.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .strokeBorder(name == presetName ? DesignTokens.Color.income : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.pressable)
    }

    private var formSection: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            field(label: "收入名稱", icon: "arrow.down.circle") {
                TextField("如：薪資、接案收入", text: $name)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }

            field(label: "每月入帳日", icon: "calendar") {
                Picker("入帳日", selection: $payday) {
                    ForEach(1...31, id: \.self) { day in
                        Text(locale.ratiocinatorUsesEnglish ? "Day \(day)" : "\(day) 日").tag(day)
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.md)
                .padding(.vertical, DesignTokens.Spacing.sm)
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
            }

            field(label: "分類", icon: "tag") {
                categoryGrid
            }

            if isEditing {
                field(label: "狀態", icon: "circle.dotted") {
                    Picker("狀態", selection: $status) {
                        ForEach(FixedIncome.Status.allCases) { s in
                            Text(s.displayName(locale: locale)).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }

            field(label: "備註（選填）", icon: "note.text") {
                TextField("如：每月 5 日發薪", text: $notes, axis: .vertical)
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
                Text(LocalizedStringKey(label))
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(DesignTokens.Color.textSecondary)
            content()
        }
    }

    private var categoryGrid: some View {
        let columns = [GridItem(.adaptive(minimum: 100), spacing: DesignTokens.Spacing.sm)]
        let candidates = availableCategories.filter { $0.transactionType == "income" }
        return LazyVGrid(columns: columns, spacing: DesignTokens.Spacing.sm) {
            ForEach(candidates) { c in
                categoryButton(label: c.displayName(locale: locale), icon: c.sfSymbol, colorHex: c.color, id: c.id)
            }
        }
    }

    private func categoryButton(label: String, icon: String, colorHex: String, id: String?) -> some View {
        let isSelected = selectedCategoryId == id
        return Button {
            HapticFeedback.selection.play()
            selectedCategoryId = id
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.callout)
                    .foregroundStyle(Color(hex: colorHex))
                Text(LocalizedStringKey(label))
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DesignTokens.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.input)
                    .fill(isSelected ? Color(hex: colorHex).opacity(0.15) : DesignTokens.Color.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.input)
                    .strokeBorder(isSelected ? Color(hex: colorHex) : .clear, lineWidth: 1)
            )
        }
        .buttonStyle(.pressable)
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

    private func bootstrap() async {
        do {
            availableCategories = try await catRepo.findOrdered()
        } catch {
            self.error = error.localizedDescription
        }

        if let editing {
            name = editing.name
            amount = editing.amount
            payday = editing.payday
            selectedCategoryId = editing.categoryId
            status = editing.status
            notes = editing.notes ?? ""
        }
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
                updated.name = trimmedName
                updated.amount = amount
                updated.payday = payday
                updated.categoryId = selectedCategoryId
                updated.status = status
                updated.endedAt = status == .ended ? (updated.endedAt ?? Date()) : nil
                updated.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
                let saved = try await repo.update(updated)
                HapticFeedback.success.play()
                onComplete?(saved)
            } else {
                let new = FixedIncome(
                    name: trimmedName,
                    amount: amount,
                    payday: payday,
                    categoryId: selectedCategoryId,
                    notes: trimmedNotes.isEmpty ? nil : trimmedNotes
                )
                let saved = try await repo.create(new)
                HapticFeedback.success.play()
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
