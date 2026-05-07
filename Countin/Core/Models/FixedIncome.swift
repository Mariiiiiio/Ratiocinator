import Foundation
@preconcurrency import GRDB

/// A recurring income source such as salary, freelance retainers, allowance,
/// or recurring dividends. The app can auto-create confirmed income
/// transactions once the monthly posting date has arrived.
struct FixedIncome: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "fixedIncomes"

    enum Status: String, Codable, Sendable, CaseIterable, Identifiable {
        case active
        case paused
        case ended

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .active: return "使用中"
            case .paused: return "暫停"
            case .ended:  return "已結束"
            }
        }
    }

    var id: String
    var name: String
    var amount: Double
    var currency: String
    var payday: Int
    var categoryId: String?
    var status: Status
    var startedAt: Date
    var endedAt: Date?
    var lastPostedAt: Date?
    var notes: String?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        name: String,
        amount: Double,
        currency: String = "TWD",
        payday: Int = 1,
        categoryId: String? = "cat_salary",
        status: Status = .active,
        startedAt: Date = Date(),
        endedAt: Date? = nil,
        lastPostedAt: Date? = nil,
        notes: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.currency = currency
        self.payday = max(1, min(31, payday))
        self.categoryId = categoryId
        self.status = status
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.lastPostedAt = lastPostedAt
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    func nextPostingDate(after now: Date = Date()) -> Date? {
        guard status == .active else { return nil }
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: now)
        guard let year = comps.year, let month = comps.month else { return nil }

        let thisMonth = clampedDate(year: year, month: month, day: payday, calendar: cal)
        if let thisMonth, thisMonth > now { return thisMonth }

        let nextMonth = month == 12 ? 1 : month + 1
        let nextYear = month == 12 ? year + 1 : year
        return clampedDate(year: nextYear, month: nextMonth, day: payday, calendar: cal)
    }

    func postingDateInCurrentMonthIfDayHasArrived(on now: Date = Date()) -> Date? {
        guard status == .active else { return nil }
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: now)
        guard let year = comps.year, let month = comps.month else { return nil }
        guard let postingDate = clampedDate(year: year, month: month, day: payday, calendar: cal) else {
            return nil
        }
        guard cal.startOfDay(for: postingDate) <= cal.startOfDay(for: now) else { return nil }
        return postingDate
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
        components.hour = 9
        components.minute = 0
        return cal.date(from: components)
    }
}

extension FixedIncome {
    static let category = belongsTo(Category.self)
}
