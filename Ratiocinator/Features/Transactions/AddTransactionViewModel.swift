import Foundation
import Observation

/// State + actions for AddTransactionView. Used in both add and edit modes
/// (edit just pre-populates from an existing transaction).
@Observable
@MainActor
final class AddTransactionViewModel {

    enum Mode {
        case add
        case edit(DBTransaction)

        var isAdd: Bool {
            if case .add = self { return true }
            return false
        }
    }

    // MARK: - Form state
    var amount: Double = 0
    var transactionType: TransactionType = .expense
    var selectedCategoryId: String?
    var merchantName: String = ""
    var items: String = ""
    var date: Date = Date()
    var note: String = ""
    /// Entry currency (旅遊外幣記帳). Non-TWD entries are converted to TWD at
    /// the current rate on save; the original amount/currency are kept for display.
    var entryCurrency: String = "TWD"
    var fxRate: Double?   // entryCurrency → TWD, refreshed when currency changes

    func refreshFxRate() async {
        guard entryCurrency != "TWD" else { fxRate = nil; return }
        fxRate = await QuoteService.shared.rateToTWD(entryCurrency)
    }

    var convertedTWDPreview: Double? {
        guard entryCurrency != "TWD", let fxRate, amount > 0 else { return nil }
        return amount * fxRate
    }

    // MARK: - Available data
    var allCategories: [Category] = []
    var merchantSuggestions: [MerchantSuggestion] = []
    var recentMerchants: [MerchantSuggestion] = []
    var recentIncomeSources: [MerchantSuggestion] = []
    /// Past items bought at the currently-entered merchant (智慧建議).
    var itemSuggestions: [String] = []

    // MARK: - Tags
    var tags: [String] = []
    var tagSuggestions: [String] = []

    /// Add a sanitized tag (quotes stripped — they'd break the JSON LIKE filter).
    func addTag(_ raw: String) {
        let tag = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\"", with: "")
        guard !tag.isEmpty, !tags.contains(tag) else { return }
        tags.append(tag)
    }

    func removeTag(_ tag: String) {
        tags.removeAll { $0 == tag }
    }

    /// 智慧建議 master switch (Settings): merchants filtered by the selected
    /// category, items filtered by the entered merchant. Defaults to on.
    static let smartSuggestionsKey = "ratiocinator.smartSuggestions"
    var smartSuggestionsEnabled: Bool {
        UserDefaults.standard.object(forKey: Self.smartSuggestionsKey) == nil
            ? true
            : UserDefaults.standard.bool(forKey: Self.smartSuggestionsKey)
    }

    // MARK: - UI flags
    var isSaving = false
    var error: String?
    private(set) var mode: Mode = .add

    /// Set when the form was filled from a scanned e-invoice: the invoice
    /// number becomes the contentHash so the same receipt can't be saved twice.
    var invoiceContentHash: String?
    /// Set when the form was pre-filled from a payment-notification screenshot
    /// (OCR). Recorded as the transaction's 加入管道 (parsingTier .screenshot).
    var screenshotFilled = false
    /// Card last-4 recovered from a screenshot; persisted on save.
    var cardLast4: String?
    /// True when save() found a probable duplicate (±5 min, same amount) and
    /// is waiting for the user to confirm; confirming retries with override.
    var duplicateWarning = false
    private var overrideDuplicate = false

    /// User confirmed "save anyway" on the duplicate alert.
    func confirmDuplicateSave() async -> DBTransaction? {
        overrideDuplicate = true
        defer { overrideDuplicate = false }
        return await save()
    }

    private let txRepo = TransactionRepository()
    private let catRepo = CategoryRepository()
    private let merchantSvc = MerchantSuggestionService.shared

    // MARK: - Computed

    var visibleCategories: [Category] {
        let typeKey = transactionType.rawValue
        return allCategories.filter { c in
            c.transactionType == typeKey || c.transactionType == nil
        }
    }

    var canSave: Bool {
        amount > 0 && selectedCategoryId != nil && !isSaving
    }

    var sourceSuggestions: [MerchantSuggestion] {
        if transactionType == .income {
            if !merchantSuggestions.isEmpty { return merchantSuggestions }
            // History first, default chips fill the remaining slots.
            var seen = Set(recentIncomeSources.map(\.name))
            var merged = recentIncomeSources
            for fallback in incomeSourceSuggestions where !seen.contains(fallback.name) {
                merged.append(fallback)
                seen.insert(fallback.name)
            }
            return Array(merged.prefix(6))
        }
        return merchantSuggestions.isEmpty ? recentMerchants : merchantSuggestions
    }

    var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    // MARK: - Lifecycle

    /// Configure for add or edit mode. Loads category list either way.
    /// Pass `seed` to pre-fill add mode from an existing transaction
    /// (duplicate / repeat-last): copies everything except the date.
    func bootstrap(mode: Mode = .add, initialType: TransactionType = .expense, seed: DBTransaction? = nil) async {
        self.mode = mode
        if case .edit(let tx) = mode {
            amount             = tx.amount
            transactionType    = tx.type
            selectedCategoryId = tx.categoryId
            merchantName       = tx.merchantName ?? ""
            items              = tx.type == .income ? "" : (tx.items ?? "")
            date               = tx.transactionDate
            note               = tx.description ?? ""
            tags               = tx.tags
        } else if let seed {
            amount             = seed.amount
            transactionType    = seed.type
            selectedCategoryId = seed.categoryId
            merchantName       = seed.merchantName ?? ""
            items              = seed.type == .income ? "" : (seed.items ?? "")
            note               = seed.description ?? ""
            tags               = seed.tags
            date               = Date()
        } else {
            // Always reflect "now" when the add sheet is opened — the VM's
            // init-time Date() can be stale if the sheet is re-presented later
            // in the app session.
            date = Date()
            transactionType = initialType
        }
        await loadCategories()
        if selectedCategoryId == nil {
            selectedCategoryId = visibleCategories.first?.id
        }
        await loadRecentMerchants()
        tagSuggestions = (try? await txRepo.recentTags(limit: 12)) ?? []
    }

    private static let incomeTypes = ["income", "refund"]

    /// Category filter applied to merchant suggestions when 智慧建議 is on:
    /// each expense category surfaces only merchants previously used with it.
    private var suggestionCategoryId: String? {
        guard smartSuggestionsEnabled, transactionType != .income else { return nil }
        return selectedCategoryId
    }

    private func loadRecentMerchants() async {
        do {
            recentMerchants = try await merchantSvc.suggestions(matching: "", limit: 8, categoryId: suggestionCategoryId)
            // A category with no history yet: fall back to the global recents
            // so the chip row isn't empty.
            if recentMerchants.isEmpty, suggestionCategoryId != nil {
                recentMerchants = try await merchantSvc.suggestions(matching: "", limit: 8)
            }
        } catch {
            recentMerchants = []
        }
        do {
            recentIncomeSources = try await merchantSvc.suggestions(matching: "", limit: 6, types: Self.incomeTypes)
        } catch {
            recentIncomeSources = []
        }
    }

    /// Reload category-scoped merchant chips after the user picks a category.
    func categorySelectionChanged() async {
        await loadRecentMerchants()
        if !merchantName.isEmpty {
            await refreshMerchantSuggestions()
        }
    }

    /// Refresh the past-items chips for the entered merchant (智慧建議).
    func refreshItemSuggestions() async {
        guard smartSuggestionsEnabled, transactionType != .income else {
            itemSuggestions = []
            return
        }
        do {
            itemSuggestions = try await merchantSvc.itemSuggestions(forMerchant: merchantName)
        } catch {
            itemSuggestions = []
        }
    }

    /// Append a suggested item to the items field (、-separated).
    func appendItem(_ item: String) {
        let existing = items.split(whereSeparator: { "、，,/ ".contains($0) }).map(String.init)
        guard !existing.contains(item) else { return }
        items = items.trimmingCharacters(in: .whitespaces).isEmpty ? item : "\(items)、\(item)"
    }

    private func loadCategories() async {
        do {
            allCategories = try await catRepo.findOrdered()
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: - Type switching

    func selectType(_ type: TransactionType) {
        guard transactionType != type else { return }
        transactionType = type
        // Reset category to first one matching the new type
        selectedCategoryId = visibleCategories.first?.id
        items = ""
        merchantSuggestions = []
    }

    // MARK: - Merchant autocomplete

    func refreshMerchantSuggestions() async {
        do {
            // Income entries autocomplete against income sources only, so
            // typing 「家」 suggests 家人轉帳, not an expense merchant.
            let types = transactionType == .income ? Self.incomeTypes : nil
            merchantSuggestions = try await merchantSvc.suggestions(
                matching: merchantName, limit: 5, types: types, categoryId: suggestionCategoryId)
        } catch {
            merchantSuggestions = []
        }
        await refreshItemSuggestions()
    }

    func applyMerchantSuggestion(_ suggestion: MerchantSuggestion) {
        merchantName = suggestion.name
        merchantSuggestions = []
        Task { await refreshItemSuggestions() }
    }

    private var incomeSourceSuggestions: [MerchantSuggestion] {
        [
            MerchantSuggestion(name: "薪資", lastUsed: Date.distantPast, frequency: 1),
            MerchantSuggestion(name: "接案收入", lastUsed: Date.distantPast, frequency: 1),
            MerchantSuggestion(name: "投資收益", lastUsed: Date.distantPast, frequency: 1),
            MerchantSuggestion(name: "配息", lastUsed: Date.distantPast, frequency: 1),
            MerchantSuggestion(name: "退款", lastUsed: Date.distantPast, frequency: 1),
            MerchantSuggestion(name: "家人轉帳", lastUsed: Date.distantPast, frequency: 1)
        ]
    }

    // MARK: - Save

    /// Persists the transaction and returns the saved row. Caller is responsible
    /// for dismissing the sheet (or clearing for chain-entry).
    func save() async -> DBTransaction? {
        guard canSave else { return nil }
        isSaving = true
        defer { isSaving = false }

        let trimmedMerchant = merchantName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedItems = transactionType == .income
            ? ""
            : items.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        let direction: TransactionDirection = (transactionType == .income || transactionType == .refund)
            ? .credit : .debit

        // Foreign-currency entry: convert to TWD at the current rate so all
        // aggregations stay single-currency. rateToTWD falls back to the last
        // cached rate when offline.
        var twdAmount = amount
        var originalAmount: Double?
        var originalCurrency: String?
        if mode.isAdd, entryCurrency != "TWD" {
            let rate = await QuoteService.shared.rateToTWD(entryCurrency)
            twdAmount = amount * rate
            originalAmount = amount
            originalCurrency = entryCurrency
        }

        // Probable-duplicate guard (add mode only): same amount within ±5 min.
        // Scanned invoices skip it — their contentHash already dedupes exactly.
        if mode.isAdd, invoiceContentHash == nil, !overrideDuplicate {
            let dups = (try? await txRepo.findPotentialDuplicates(amount: amount, date: date)) ?? []
            if !dups.isEmpty {
                duplicateWarning = true
                return nil
            }
        }

        do {
            switch mode {
            case .add:
                var tx = DBTransaction(
                    accountId: nil,
                    cardId: nil,
                    categoryId: selectedCategoryId,
                    type: transactionType,
                    amount: twdAmount,
                    currency: "TWD",
                    direction: direction,
                    merchantName: trimmedMerchant.isEmpty ? nil : trimmedMerchant,
                    description: trimmedNote.isEmpty ? nil : trimmedNote,
                    items: trimmedItems.isEmpty ? nil : trimmedItems,
                    transactionDate: date,
                    isConfirmed: true,
                    confidenceScore: 1.0,
                    parsingTier: screenshotFilled ? .screenshot : .manual,
                    contentHash: invoiceContentHash ?? UUID().uuidString,
                    bankCode: nil,
                    cardLast4: cardLast4
                )
                tx.originalAmount = originalAmount
                tx.originalCurrency = originalCurrency
                tx.tags = tags
                let saved = try await txRepo.create(tx)
                HapticFeedback.success.play()
                return saved

            case .edit(let original):
                var updated = original
                updated.amount = amount
                updated.type = transactionType
                updated.direction = direction
                updated.categoryId = selectedCategoryId
                updated.merchantName = trimmedMerchant.isEmpty ? nil : trimmedMerchant
                updated.description = trimmedNote.isEmpty ? nil : trimmedNote
                updated.items = trimmedItems.isEmpty ? nil : trimmedItems
                updated.transactionDate = date
                updated.tags = tags
                updated.isManuallyEdited = true
                updated.updatedAt = Date()
                let saved = try await txRepo.update(updated)
                HapticFeedback.success.play()
                return saved
            }
        } catch {
            self.error = error.localizedDescription
            HapticFeedback.error.play()
            return nil
        }
    }

    /// Reset form for "Save & Add Another" — keeps category + type selected,
    /// clears amount + merchant + items + note + resets date to now.
    func resetForChainEntry() {
        amount = 0
        merchantName = ""
        items = ""
        note = ""
        date = Date()
        merchantSuggestions = []
        itemSuggestions = []
        invoiceContentHash = nil
        screenshotFilled = false
        cardLast4 = nil
    }

    // MARK: - Screenshot import (截圖帶入)

    /// Pre-fill the form from an OCR-parsed payment-notification screenshot.
    /// Only overwrites fields the parser actually found.
    func applyScreenshotResult(_ result: PaymentScreenshotResult) {
        // 入帳類截圖切到收入（selectType resets category, so do it first）。
        if result.isIncome, transactionType != .income {
            selectType(.income)
        } else if !result.isIncome, transactionType == .income {
            selectType(.expense)
        }
        if let amount = result.amount { self.amount = amount }
        if let merchant = result.merchantName {
            merchantName = merchant
            Task { await refreshItemSuggestions() }
        }
        if let date = result.date { self.date = date }
        if let last4 = result.cardLast4 { cardLast4 = last4 }
        screenshotFilled = true
    }
}
