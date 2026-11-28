import Foundation
@preconcurrency import GRDB

/// A recurring service the user pays for: Netflix, Spotify, iCloud+, ChatGPT,
/// gym membership, etc. The user maintains this list manually; the app can
/// auto-create confirmed transactions for elapsed billing dates and still
/// schedule reminders for upcoming renewals.
struct Subscription: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "subscriptions"

    enum Cycle: String, Codable, Sendable, CaseIterable, Identifiable {
        case weekly
        case monthly
        case quarterly
        case yearly
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .weekly:    return "每週"
            case .monthly:   return "每月"
            case .quarterly: return "每季"
            case .yearly:    return "每年"
            }
        }
    }

    enum Status: String, Codable, Sendable, CaseIterable, Identifiable {
        case active
        case paused
        case cancelled
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .active:    return "使用中"
            case .paused:    return "暫停"
            case .cancelled: return "已取消"
            }
        }
    }

    var id: String
    var name: String
    var amount: Double
    var currency: String
    var cycle: Cycle
    var billingDay: Int        // 1-31 (clamped to last day of month for short months);
                               // for weekly cycles this is a weekday 1-7 (1 = Sunday)
    var billingMonth: Int?     // 1-12: billing month for yearly, anchor month for quarterly
    var categoryId: String?
    var trialEndsAt: Date?
    var status: Status
    var startedAt: Date
    var cancelledAt: Date?
    var lastBilledAt: Date?    // most recent billing date already logged as a transaction
    var notes: String?
    var websiteUrl: String?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        name: String,
        amount: Double,
        currency: String = "TWD",
        cycle: Cycle = .monthly,
        billingDay: Int = 1,
        billingMonth: Int? = nil,
        categoryId: String? = nil,
        trialEndsAt: Date? = nil,
        status: Status = .active,
        startedAt: Date = Date(),
        cancelledAt: Date? = nil,
        lastBilledAt: Date? = nil,
        notes: String? = nil,
        websiteUrl: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.currency = currency
        self.cycle = cycle
        self.billingDay = max(1, min(31, billingDay))
        self.billingMonth = billingMonth.map { max(1, min(12, $0)) }
        self.categoryId = categoryId
        self.trialEndsAt = trialEndsAt
        self.status = status
        self.startedAt = startedAt
        self.cancelledAt = cancelledAt
        self.lastBilledAt = lastBilledAt
        self.notes = notes
        self.websiteUrl = websiteUrl
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Equivalent monthly cost (used for the "本月訂閱合計" summary). Yearly
    /// subscriptions divide by 12.
    var monthlyEquivalent: Double {
        switch cycle {
        case .weekly:    return amount * 52.0 / 12.0
        case .monthly:   return amount
        case .quarterly: return amount / 3.0
        case .yearly:    return amount / 12.0
        }
    }

    /// Whether this row is currently in a free trial. Trial ends > now → trial.
    var isInTrial: Bool {
        guard let end = trialEndsAt else { return false }
        return end > Date()
    }

    /// Next scheduled charge date relative to `now`. Returns nil for
    /// non-active subscriptions or if the schedule is malformed.
    func nextBillingDate(after now: Date = Date()) -> Date? {
        guard status == .active else { return nil }
        let cal = Calendar.current

        switch cycle {
        case .weekly:
            return nextWeeklyBilling(after: now, calendar: cal)
        case .monthly:
            return nextMonthlyBilling(after: now, calendar: cal)
        case .quarterly:
            return nextQuarterlyBilling(after: now, calendar: cal)
        case .yearly:
            return nextYearlyBilling(after: now, calendar: cal)
        }
    }

    /// Scheduled billing date in the current calendar month if its *day* has
    /// arrived. This intentionally ignores the 9am reminder time: users think
    /// of subscriptions by date, not by a precise hour. If the billing day is
    /// today at 6:30am, creating the subscription should still log this cycle's
    /// charge immediately.
    func billingDateInCurrentMonthIfDayHasArrived(on now: Date = Date()) -> Date? {
        guard status == .active else { return nil }
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: now)
        guard let year = comps.year, let month = comps.month else { return nil }

        if cycle == .weekly {
            // Weekly cycles bill on a weekday, not a day of month: log
            // immediately only when created on the billing weekday itself.
            guard cal.component(.weekday, from: now) == max(1, min(7, billingDay)) else { return nil }
            return cal.date(bySettingHour: 9, minute: 0, second: 0, of: now)
        }
        if cycle == .yearly, billingMonth != month {
            return nil
        }
        if cycle == .quarterly, !Self.isQuarterMonth(month, anchor: billingMonth ?? 1) {
            return nil
        }

        guard let billingDate = clampedDate(year: year, month: month, day: billingDay, calendar: cal) else {
            return nil
        }
        let billingDayStart = cal.startOfDay(for: billingDate)
        let todayStart = cal.startOfDay(for: now)
        guard billingDayStart <= todayStart else { return nil }
        return billingDate
    }

    private func nextMonthlyBilling(after now: Date, calendar cal: Calendar) -> Date? {
        let comps = cal.dateComponents([.year, .month], from: now)
        guard let year = comps.year, let month = comps.month else { return nil }
        let thisMonth = clampedDate(year: year, month: month, day: billingDay, calendar: cal)
        if let thisMonth, thisMonth > now { return thisMonth }
        let nextMonth = month == 12 ? 1 : month + 1
        let nextYear = month == 12 ? year + 1 : year
        return clampedDate(year: nextYear, month: nextMonth, day: billingDay, calendar: cal)
    }

    private func nextWeeklyBilling(after now: Date, calendar cal: Calendar) -> Date? {
        var comps = DateComponents()
        comps.weekday = max(1, min(7, billingDay))
        comps.hour = 9
        comps.minute = 0
        return cal.nextDate(after: now, matching: comps, matchingPolicy: .nextTime)
    }

    /// Months in the quarterly series anchored at `anchor` (e.g. anchor 2 → 2/5/8/11).
    private static func isQuarterMonth(_ month: Int, anchor: Int) -> Bool {
        ((month - anchor) % 3 + 3) % 3 == 0
    }

    private func nextQuarterlyBilling(after now: Date, calendar cal: Calendar) -> Date? {
        let anchor = billingMonth ?? 1
        let comps = cal.dateComponents([.year, .month], from: now)
        guard let startYear = comps.year, let startMonth = comps.month else { return nil }
        var year = startYear
        var month = startMonth
        // Worst case: this month's billing already passed and the next series
        // month is 3 months out — 5 iterations always covers it.
        for _ in 0..<5 {
            if Self.isQuarterMonth(month, anchor: anchor),
               let d = clampedDate(year: year, month: month, day: billingDay, calendar: cal),
               d > now {
                return d
            }
            month += 1
            if month > 12 { month = 1; year += 1 }
        }
        return nil
    }

    private func nextYearlyBilling(after now: Date, calendar cal: Calendar) -> Date? {
        let month = billingMonth ?? 1
        let comps = cal.dateComponents([.year], from: now)
        guard let year = comps.year else { return nil }
        let thisYear = clampedDate(year: year, month: month, day: billingDay, calendar: cal)
        if let thisYear, thisYear > now { return thisYear }
        return clampedDate(year: year + 1, month: month, day: billingDay, calendar: cal)
    }

    private func clampedDate(year: Int, month: Int, day: Int, calendar cal: Calendar) -> Date? {
        let firstOfMonth = DateComponents(year: year, month: month, day: 1)
        guard let monthStart = cal.date(from: firstOfMonth),
              let range = cal.range(of: .day, in: .month, for: monthStart) else {
            return nil
        }
        let validDay = min(day, range.upperBound - 1)
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = validDay
        components.hour = 9       // default to 9am for billing reminders
        components.minute = 0
        return cal.date(from: components)
    }
}

extension Subscription {
    static let category = belongsTo(Category.self)
}
