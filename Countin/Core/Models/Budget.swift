import Foundation
@preconcurrency import GRDB

/// A monthly spending cap, optionally scoped to a single category.
/// `categoryId == nil` means a total-spending cap across all expense categories.
///
/// Each budget has a configurable reset schedule (day-of-month + time-of-day)
/// so it can align with credit-card cycles or other personal cadences. Defaults
/// to the 1st of every month at 00:00 (calendar month).
struct Budget: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "budgets"

    var id: String
    var categoryId: String?
    var monthlyAmount: Double
    var resetDayOfMonth: Int      // 1...31 — clamped to last day of month if exceeded
    var resetHour: Int            // 0...23
    var resetMinute: Int          // 0...59
    var carryoverEnabled: Bool    // roll last period's surplus/overrun into this period's limit
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        categoryId: String? = nil,
        monthlyAmount: Double,
        resetDayOfMonth: Int = 1,
        resetHour: Int = 0,
        resetMinute: Int = 0,
        carryoverEnabled: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.categoryId = categoryId
        self.monthlyAmount = monthlyAmount
        self.resetDayOfMonth = max(1, min(31, resetDayOfMonth))
        self.resetHour = max(0, min(23, resetHour))
        self.resetMinute = max(0, min(59, resetMinute))
        self.carryoverEnabled = carryoverEnabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// "每月 X 日 HH:MM 重置" — used in detail/edit views.
    var resetDescription: String {
        let f = NumberFormatter()
        f.minimumIntegerDigits = 2
        let hh = f.string(from: NSNumber(value: resetHour)) ?? "00"
        let mm = f.string(from: NSNumber(value: resetMinute)) ?? "00"
        return "每月 \(resetDayOfMonth) 日 \(hh):\(mm) 重置"
    }
}

extension Budget {
    static let category = belongsTo(Category.self)
}
