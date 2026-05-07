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
    }

    // MARK: - Form state
    var amount: Double = 0
    var transactionType: TransactionType = .expense
    var selectedCategoryId: String?
    var merchantName: String = ""
    var items: String = ""
    var date: Date = Date()
    var note: String = ""

    // MARK: - Available data
    var allCategories: [Category] = []
    var merchantSuggestions: [MerchantSuggestion] = []
    var recentMerchants: [MerchantSuggestion] = []

    // MARK: - UI flags
    var isSaving = false
    var error: String?
    private(set) var mode: Mode = .add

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
            return incomeSourceSuggestions
        }
        return merchantSuggestions.isEmpty ? recentMerchants : merchantSuggestions
    }

    var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    // MARK: - Lifecycle

    /// Configure for add or edit mode. Loads category list either way.
    func bootstrap(mode: Mode = .add, initialType: TransactionType = .expense) async {
        self.mode = mode
        if case .edit(let tx) = mode {
            amount             = tx.amount
            transactionType    = tx.type
            selectedCategoryId = tx.categoryId
            merchantName       = tx.merchantName ?? ""
            items              = tx.type == .income ? "" : (tx.items ?? "")
            date               = tx.transactionDate
            note               = tx.description ?? ""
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
    }

    private func loadRecentMerchants() async {
        do {
            recentMerchants = try await merchantSvc.suggestions(matching: "", limit: 8)
        } catch {
            recentMerchants = []
        }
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
            merchantSuggestions = try await merchantSvc.suggestions(matching: merchantName, limit: 5)
        } catch {
            merchantSuggestions = []
        }
    }

    func applyMerchantSuggestion(_ suggestion: MerchantSuggestion) {
        merchantName = suggestion.name
        merchantSuggestions = []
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

        do {
            switch mode {
            case .add:
                let tx = DBTransaction(
                    accountId: nil,
                    cardId: nil,
                    categoryId: selectedCategoryId,
                    type: transactionType,
                    amount: amount,
                    currency: "TWD",
                    direction: direction,
                    merchantName: trimmedMerchant.isEmpty ? nil : trimmedMerchant,
                    description: trimmedNote.isEmpty ? nil : trimmedNote,
                    items: trimmedItems.isEmpty ? nil : trimmedItems,
                    transactionDate: date,
                    isConfirmed: true,
                    confidenceScore: 1.0,
                    parsingTier: .manual,
                    contentHash: UUID().uuidString,
                    bankCode: nil,
                    cardLast4: nil
                )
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
    }
}
