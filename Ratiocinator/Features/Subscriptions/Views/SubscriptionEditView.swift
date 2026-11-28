import SwiftUI

/// Add or edit a single subscription. Captures name, amount, cycle, billing
/// day (and month for yearly), category, optional trial-end date, status.
struct SubscriptionEditView: View {
    @Environment(\.locale) private var locale

    let editing: Subscription?
    var onComplete: ((Subscription?) -> Void)?

    @State private var name: String = ""
    @State private var amount: Double = 0
    @State private var cycle: Subscription.Cycle = .monthly
    @State private var billingDay: Int = 1
    @State private var billingMonth: Int = 1
    @State private var hasTrial: Bool = false
    @State private var trialEndsAt: Date = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var status: Subscription.Status = .active
    @State private var notes: String = ""
    @State private var websiteUrl: String = ""
    @State private var selectedCategoryId: String?
    @State private var availableCategories: [Category] = []
    @State private var isSaving = false
    @State private var error: String?

    @Environment(\.dismiss) private var dismiss
    private let repo = SubscriptionRepository()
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
            .navigationTitle(isEditing ? "編輯訂閱" : "新增訂閱")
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

    // MARK: - Preset picker

    private var presetPicker: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.caption)
                Text("常用訂閱（點選快速填入）")
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(DesignTokens.Color.textSecondary)
            .padding(.horizontal, DesignTokens.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    ForEach(SubscriptionPresets.all) { preset in
                        presetChip(preset)
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func presetChip(_ preset: SubscriptionPreset) -> some View {
        Button {
            HapticFeedback.selection.play()
            apply(preset)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: preset.icon)
                    .font(.title3)
                    .foregroundStyle(DesignTokens.Color.accent)
                Text(preset.name)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                Text("NT$\(Int(preset.defaultAmount))")
                    .font(.caption2)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            }
            .frame(width: 92)
            .padding(.vertical, DesignTokens.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .fill(DesignTokens.Color.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .strokeBorder(
                        name == preset.name ? DesignTokens.Color.accent : .clear,
                        lineWidth: 1.5
                    )
            )
        }
        .buttonStyle(.pressable)
    }

    private func apply(_ preset: SubscriptionPreset) {
        name = preset.name
        amount = preset.defaultAmount
        cycle = preset.cycle
        if let url = preset.url, websiteUrl.isEmpty {
            websiteUrl = url
        }
    }

    // MARK: - Form

    private var formSection: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            field(label: "服務名稱", icon: "repeat.circle") {
                TextField("如：ChatGPT、Netflix", text: $name)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }

            field(label: "週期", icon: "calendar") {
                VStack(spacing: 0) {
                    Picker("週期", selection: $cycle) {
                        ForEach(Subscription.Cycle.allCases) { c in
                            Text(c.displayName(locale: locale)).tag(c)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(DesignTokens.Spacing.sm)
                    .onChange(of: cycle) { _, newCycle in
                        // Weekly reinterprets billingDay as a weekday 1-7.
                        if newCycle == .weekly, billingDay > 7 { billingDay = 1 }
                    }

                    Divider()

                    if cycle == .weekly {
                        Picker("扣款日", selection: $billingDay) {
                            ForEach(1...7, id: \.self) { d in Text(weekdayName(d)).tag(d) }
                        }
                        .padding(.horizontal, DesignTokens.Spacing.md)
                        .padding(.vertical, DesignTokens.Spacing.sm)
                    } else {
                        Picker("扣款日", selection: $billingDay) {
                            ForEach(1...31, id: \.self) { d in Text(locale.ratiocinatorUsesEnglish ? "Day \(d)" : "\(d) 日").tag(d) }
                        }
                        .padding(.horizontal, DesignTokens.Spacing.md)
                        .padding(.vertical, DesignTokens.Spacing.sm)
                    }

                    if cycle == .yearly || cycle == .quarterly {
                        Divider()
                        Picker(cycle == .yearly ? "扣款月" : "起繳月", selection: $billingMonth) {
                            ForEach(1...12, id: \.self) { m in Text(billingMonthName(m)).tag(m) }
                        }
                        .padding(.horizontal, DesignTokens.Spacing.md)
                        .padding(.vertical, DesignTokens.Spacing.sm)
                    }
                }
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
            }

            field(label: "分類（選填）", icon: "tag") {
                categoryGrid
            }

            field(label: "免費試用（選填）", icon: "gift") {
                VStack(spacing: 0) {
                    Toggle("此訂閱目前處於試用期", isOn: $hasTrial)
                        .padding(.horizontal, DesignTokens.Spacing.md)
                        .padding(.vertical, DesignTokens.Spacing.sm)
                    if hasTrial {
                        Divider()
                        DatePicker(
                            "試用結束日",
                            selection: $trialEndsAt,
                            in: Date()...,
                            displayedComponents: .date
                        )
                        .padding(.horizontal, DesignTokens.Spacing.md)
                        .padding(.vertical, DesignTokens.Spacing.sm)
                    }
                }
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
            }

            if isEditing {
                field(label: "狀態", icon: "circle.dotted") {
                    Picker("狀態", selection: $status) {
                        ForEach(Subscription.Status.allCases) { s in
                            Text(s.displayName(locale: locale)).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }

            field(label: "備註（選填）", icon: "note.text") {
                TextField("如：家庭方案 6 人", text: $notes, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(DesignTokens.Spacing.md)
                    .background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }

            field(label: "網址（選填）", icon: "link") {
                TextField("如：https://chatgpt.com", text: $websiteUrl)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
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
        let candidates = availableCategories.filter {
            $0.transactionType == "expense" || $0.transactionType == nil
        }
        return LazyVGrid(columns: columns, spacing: DesignTokens.Spacing.sm) {
            categoryButton(label: locale.ratiocinatorUsesEnglish ? "No Category" : "無分類", icon: "circle.dashed", colorHex: "#888888", id: nil)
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

    private func billingMonthName(_ month: Int) -> String {
        guard locale.ratiocinatorUsesEnglish else { return "\(month) 月" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        return formatter.monthSymbols[max(0, min(11, month - 1))]
    }

    /// Weekday name for weekly billing (1 = Sunday, Calendar convention).
    private func weekdayName(_ weekday: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_Hant_TW")
        return formatter.weekdaySymbols[max(0, min(6, weekday - 1))]
    }

    // MARK: - Save bar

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
        } catch {
            self.error = error.localizedDescription
        }
        if let editing {
            name = editing.name
            amount = editing.amount
            cycle = editing.cycle
            billingDay = editing.billingDay
            billingMonth = editing.billingMonth ?? 1
            selectedCategoryId = editing.categoryId
            status = editing.status
            notes = editing.notes ?? ""
            websiteUrl = editing.websiteUrl ?? ""
            if let trialEnd = editing.trialEndsAt {
                hasTrial = true
                trialEndsAt = trialEnd
            }
        }
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = websiteUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let trialDate: Date? = hasTrial ? trialEndsAt : nil
        // billingMonth doubles as the yearly billing month / quarterly anchor month.
        let cycleMonth: Int? = (cycle == .yearly || cycle == .quarterly) ? billingMonth : nil
        // For weekly cycles billingDay is a weekday 1-7.
        let clampedBillingDay = cycle == .weekly ? max(1, min(7, billingDay)) : billingDay

        do {
            if let editing {
                var updated = editing
                updated.name = trimmedName
                updated.amount = amount
                updated.cycle = cycle
                updated.billingDay = clampedBillingDay
                updated.billingMonth = cycleMonth
                updated.categoryId = selectedCategoryId
                updated.trialEndsAt = trialDate
                updated.status = status
                if status == .cancelled, updated.cancelledAt == nil {
                    updated.cancelledAt = Date()
                }
                updated.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
                updated.websiteUrl = trimmedURL.isEmpty ? nil : trimmedURL
                let saved = try await repo.update(updated)
                HapticFeedback.success.play()
                onComplete?(saved)
            } else {
                let new = Subscription(
                    name: trimmedName,
                    amount: amount,
                    cycle: cycle,
                    billingDay: clampedBillingDay,
                    billingMonth: cycleMonth,
                    categoryId: selectedCategoryId,
                    trialEndsAt: trialDate,
                    notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                    websiteUrl: trimmedURL.isEmpty ? nil : trimmedURL
                )
                let saved = try await repo.create(new)
                HapticFeedback.success.play()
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
