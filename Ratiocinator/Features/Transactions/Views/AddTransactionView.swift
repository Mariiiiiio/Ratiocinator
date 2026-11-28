import SwiftUI
import PhotosUI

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
    let seed: DBTransaction?
    let initialType: TransactionType
    var onComplete: ((DBTransaction?) -> Void)?

    @State private var vm = AddTransactionViewModel()
    @State private var showDetails: Bool = true
    @Environment(\.dismiss) private var dismiss

    @AppStorage("ratiocinator.emergencyFund") private var emergencyFund: Double = 0
    @State private var impact: ImpactAlert?
    @State private var pendingChain = false
    @State private var tagInput = ""
    @State private var templates: [TransactionTemplate] = []
    @State private var screenshotItem: PhotosPickerItem?
    @State private var showScreenshotPicker = false
    @State private var isImportingScreenshot = false
    @State private var screenshotMessage: String?

    init(
        editing: DBTransaction? = nil,
        seed: DBTransaction? = nil,
        initialType: TransactionType = .expense,
        onComplete: ((DBTransaction?) -> Void)? = nil
    ) {
        self.editing = editing
        self.seed = seed
        self.initialType = initialType
        self.onComplete = onComplete
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    if !vm.isEditing && !templates.isEmpty {
                        templatesRow
                            .padding(.horizontal, DesignTokens.Spacing.lg)
                            .padding(.top, DesignTokens.Spacing.sm)
                    }

                    typeSelector
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                        .padding(.top, templates.isEmpty ? DesignTokens.Spacing.sm : 0)

                    AmountField(amount: $vm.amount)

                    if !vm.visibleCategories.isEmpty {
                        CategoryPicker(
                            categories: vm.visibleCategories,
                            selectedId: $vm.selectedCategoryId
                        )
                        .onChange(of: vm.selectedCategoryId) { _, _ in
                            // 智慧建議：換分類後改列該分類消費過的商家。
                            Task { await vm.categorySelectionChanged() }
                        }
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
                // 發票掃描入口暫時下架（2026-07 使用者要求）；EInvoiceScannerView /
                // EInvoiceParser 保留，要恢復時把工具列按鈕與 sheet 接回來即可。
                if !vm.isEditing {
                    ToolbarItem(placement: .topBarTrailing) {
                        if isImportingScreenshot {
                            ProgressView()
                        } else {
                            // 加入管道：刷卡通知截圖 → OCR 自動補齊表單。
                            // 用 .photosPicker modifier 而非 PhotosPicker 元件：
                            // 元件放在 sheet 的 toolbar 裡，選完照片會連著把
                            // 這個 sheet 一起關掉（SwiftUI 已知問題）。
                            Button {
                                showScreenshotPicker = true
                            } label: {
                                Label(locale.ratiocinatorUsesEnglish ? "Fill from Screenshot" : "從截圖帶入",
                                      systemImage: "photo.badge.plus")
                            }
                        }
                    }
                }
            }
            .photosPicker(isPresented: $showScreenshotPicker,
                          selection: $screenshotItem,
                          matching: .images)
            .onChange(of: screenshotItem) { _, item in
                guard let item else { return }
                screenshotItem = nil
                Task { await importScreenshot(item) }
            }
            .alert(locale.ratiocinatorUsesEnglish ? "Screenshot Import" : "截圖帶入",
                   isPresented: .init(get: { screenshotMessage != nil },
                                      set: { if !$0 { screenshotMessage = nil } })) {
                Button("好") { screenshotMessage = nil }
            } message: {
                Text(screenshotMessage ?? "")
            }
            .alert("可能重複", isPresented: $vm.duplicateWarning) {
                Button("仍要儲存", role: .destructive) {
                    Task {
                        if let saved = await vm.confirmDuplicateSave() {
                            handleSaved(saved, chain: pendingChain)
                        }
                    }
                }
                Button("取消", role: .cancel) { pendingChain = false }
            } message: {
                Text(locale.ratiocinatorUsesEnglish
                     ? "A transaction with the same amount exists within 5 minutes. Save anyway?"
                     : "5 分鐘內已有相同金額的交易，仍要儲存嗎？")
            }
            .task {
                templates = TransactionTemplateStore.load()
                if let editing {
                    await vm.bootstrap(mode: .edit(editing))
                } else {
                    await vm.bootstrap(mode: .add, initialType: initialType, seed: seed)
                }
            }
            .alert("儲存失敗", isPresented: errorBinding) {
                Button("好") { vm.error = nil }
            } message: {
                Text(vm.error ?? "")
            }
            .sheet(item: $impact, onDismiss: { finish(chain: pendingChain) }) { alert in
                ImpactNotificationView(assessment: alert.assessment) { impact = nil }
            }
        }
    }

    // MARK: - Templates (釘選範本)

    /// One-tap quick fills pinned from the transaction list. Long-press to unpin.
    private var templatesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                ForEach(templates) { template in
                    Button {
                        applyTemplate(template)
                        HapticFeedback.selection.play()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9))
                            Text(template.label)
                                .font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, DesignTokens.Spacing.sm)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(DesignTokens.Color.accent.opacity(0.12)))
                        .foregroundStyle(DesignTokens.Color.accent)
                    }
                    .buttonStyle(.pressable)
                    .contextMenu {
                        Button(role: .destructive) {
                            TransactionTemplateStore.remove(template)
                            templates = TransactionTemplateStore.load()
                        } label: {
                            Label(locale.ratiocinatorUsesEnglish ? "Unpin" : "移除範本", systemImage: "pin.slash")
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func applyTemplate(_ template: TransactionTemplate) {
        if let type = TransactionType(rawValue: template.typeRaw), vm.transactionType != type {
            vm.selectType(type)
        }
        vm.amount = template.amount
        if let categoryId = template.categoryId { vm.selectedCategoryId = categoryId }
        vm.merchantName = template.merchantName ?? ""
        vm.items = template.items ?? ""
        vm.note = template.note ?? ""
        vm.date = Date()
    }

    // MARK: - Type selector

    private var typeSelector: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            typeButton(.expense, label: locale.ratiocinatorUsesEnglish ? "Expense" : "消費", icon: "cart")
            typeButton(.income, label: locale.ratiocinatorUsesEnglish ? "Income" : "收入", icon: "arrow.down.circle")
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
                    tagsField
                    if !vm.isEditing {
                        currencyRow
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
        if locale.ratiocinatorUsesEnglish {
            return vm.transactionType == .income ? "Hide source / note / date" : "Hide note / merchant / date"
        }
        return vm.transactionType == .income ? "收合收入來源 / 說明 / 日期" : "收合備註 / 商家 / 日期"
    }

    private var collapsedDetailsTitle: String {
        if locale.ratiocinatorUsesEnglish {
            return vm.transactionType == .income ? "Show source / note / date" : "Show note / merchant / date"
        }
        return vm.transactionType == .income ? "顯示收入來源 / 說明 / 日期" : "顯示備註 / 商家 / 日期"
    }

    private var notePlaceholder: String {
        if locale.ratiocinatorUsesEnglish {
            return vm.transactionType == .income ? "Income note (optional)" : "Note (optional)"
        }
        return vm.transactionType == .income ? "收入說明（選填）" : "備註（選填）"
    }

    /// 標籤：cross-category grouping（日本旅遊、公司報帳…）。selected chips
    /// tap-to-remove; recent-tag suggestions tap-to-add; free-text input below.
    private var tagsField: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: "number")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(locale.ratiocinatorUsesEnglish ? "Tags (optional)" : "標籤（選填）")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }

            let unselectedSuggestions = vm.tagSuggestions.filter { !vm.tags.contains($0) }
            if !vm.tags.isEmpty || !unselectedSuggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        ForEach(vm.tags, id: \.self) { tag in
                            Button {
                                vm.removeTag(tag)
                                HapticFeedback.selection.play()
                            } label: {
                                HStack(spacing: 2) {
                                    Text(tag)
                                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                                }
                                .font(.caption)
                                .padding(.horizontal, DesignTokens.Spacing.sm)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(DesignTokens.Color.accent.opacity(0.15)))
                                .foregroundStyle(DesignTokens.Color.accent)
                            }
                            .buttonStyle(.pressable)
                        }
                        ForEach(unselectedSuggestions, id: \.self) { tag in
                            Button {
                                vm.addTag(tag)
                                HapticFeedback.selection.play()
                            } label: {
                                Text(tag)
                                    .font(.caption)
                                    .padding(.horizontal, DesignTokens.Spacing.sm)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(DesignTokens.Color.surfaceElevated))
                                    .foregroundStyle(DesignTokens.Color.textSecondary)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }

            TextField(locale.ratiocinatorUsesEnglish ? "Add a tag, e.g. Japan Trip" : "新增標籤，如：日本旅遊", text: $tagInput)
                .font(.subheadline)
                .submitLabel(.done)
                .onSubmit {
                    vm.addTag(tagInput)
                    tagInput = ""
                }
                .padding(DesignTokens.Spacing.md)
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
    }

    /// 外幣記帳：pick the entry currency; non-TWD shows the live TWD conversion.
    private var currencyRow: some View {
        HStack {
            Text(locale.ratiocinatorUsesEnglish ? "Currency" : "幣別")
                .font(.subheadline)
            Spacer()
            if let twd = vm.convertedTWDPreview {
                Text(locale.ratiocinatorUsesEnglish ? "≈ \(twd.twdString(locale: locale))" : "≈ \(twd.twdString(locale: locale))")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Picker("", selection: $vm.entryCurrency) {
                ForEach(AppCurrency.allCases) { c in
                    Text(c.code).tag(c.code)
                }
            }
            .pickerStyle(.menu)
            .onChange(of: vm.entryCurrency) { _, _ in
                Task { await vm.refreshFxRate() }
            }
        }
    }

    private var merchantField: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: vm.transactionType == .income ? "text.badge.plus" : "storefront")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(vm.transactionType == .income
                     ? (locale.ratiocinatorUsesEnglish ? "Income Source" : "收入來源")
                     : (locale.ratiocinatorUsesEnglish ? "Merchant" : "商家"))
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
        if locale.ratiocinatorUsesEnglish {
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

            // 智慧建議：這家店買過的商品，一鍵帶入。
            if !vm.itemSuggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        ForEach(vm.itemSuggestions, id: \.self) { item in
                            Button {
                                vm.appendItem(item)
                                HapticFeedback.selection.play()
                            } label: {
                                Text(item)
                                    .font(.caption)
                                    .padding(.horizontal, DesignTokens.Spacing.sm)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(DesignTokens.Color.surfaceElevated))
                                    .foregroundStyle(DesignTokens.Color.textPrimary)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }

            TextField(
                locale.ratiocinatorUsesEnglish ? "Milk, bread, apples (optional)" : "如：牛奶, 麵包, 蘋果（選填）",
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

    // MARK: - Screenshot import (截圖帶入)

    /// OCR a payment-notification screenshot and pre-fill the form.
    private func importScreenshot(_ item: PhotosPickerItem) async {
        isImportingScreenshot = true
        defer { isImportingScreenshot = false }

        guard let data = try? await item.loadTransferable(type: Data.self) else {
            screenshotMessage = locale.ratiocinatorUsesEnglish
                ? "Couldn't load that image."
                : "無法讀取這張圖片。"
            return
        }
        do {
            let result = try await PaymentScreenshotParser.parse(imageData: data)
            guard result.hasAnyField else {
                screenshotMessage = locale.ratiocinatorUsesEnglish
                    ? "No amount or merchant found in this screenshot. Please enter it manually."
                    : "沒有在截圖裡找到金額或商家，請手動輸入。"
                return
            }
            vm.applyScreenshotResult(result)
            HapticFeedback.success.play()
        } catch {
            screenshotMessage = locale.ratiocinatorUsesEnglish
                ? "Couldn't read the screenshot: \(error.localizedDescription)"
                : "截圖辨識失敗：\(error.localizedDescription)"
        }
    }

    // MARK: - Actions

    private func saveAndDismiss() async {
        pendingChain = false   // remembered by the duplicate-warning retry
        guard let saved = await vm.save() else { return }
        handleSaved(saved, chain: false)
    }

    private func saveAndChain() async {
        pendingChain = true
        guard let saved = await vm.save() else { return }
        handleSaved(saved, chain: true)
    }

    private func handleSaved(_ saved: DBTransaction, chain: Bool) {
        onComplete?(saved)
        Task { await presentImpactOrFinish(saved, chain: chain) }
    }


    /// Stress-test an expense's cash-flow impact. Yellow/red → show the impact
    /// notification (which finishes on dismiss). Green or non-expense → finish now.
    private func presentImpactOrFinish(_ saved: DBTransaction, chain: Bool) async {
        if saved.type == .expense, saved.amount > 0,
           let assessment = try? await CashFlowProjectionService.shared.assessExpenseImpact(
               amount: saved.amount, emergencyFund: emergencyFund),
           assessment.level != .green {
            pendingChain = chain
            impact = ImpactAlert(assessment: assessment)
        } else {
            finish(chain: chain)
        }
    }

    private func finish(chain: Bool) {
        if chain { vm.resetForChainEntry() } else { dismiss() }
    }

    // MARK: - Bindings

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { vm.error != nil },
            set: { newValue in if !newValue { vm.error = nil } }
        )
    }
}

/// Identifiable wrapper so the impact notification can be driven by `.sheet(item:)`.
private struct ImpactAlert: Identifiable {
    let id = UUID()
    let assessment: StressAssessment
}
