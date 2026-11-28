import Foundation

/// User-facing time-range options for analytics views. Each case resolves to a
/// concrete `(start, end)` window via `dateRange`. `.custom` carries explicit
/// bounds picked by the user via the date-range sheet.
enum AnalyticsTimeRange: Sendable, Identifiable, Equatable, Hashable {
    case thisWeek
    case thisMonth
    case lastMonth
    case thisYear
    case allTime
    case custom(start: Date, end: Date)

    /// Preset chips shown in the picker. `.custom` is rendered as a separate
    /// trailing chip that opens a date-picker sheet.
    static let presets: [AnalyticsTimeRange] = [.thisWeek, .thisMonth, .lastMonth, .thisYear, .allTime]

    var id: String {
        switch self {
        case .thisWeek:                  return "thisWeek"
        case .thisMonth:                 return "thisMonth"
        case .lastMonth:                 return "lastMonth"
        case .thisYear:                  return "thisYear"
        case .allTime:                   return "allTime"
        case .custom(let s, let e):
            return "custom-\(s.timeIntervalSince1970)-\(e.timeIntervalSince1970)"
        }
    }

    var isCustom: Bool {
        if case .custom = self { return true }
        return false
    }

    var displayName: String {
        displayName(locale: AppLanguage.currentLocale)
    }

    func displayName(locale: Locale) -> String {
        switch self {
        case .thisWeek:   return locale.ratiocinatorUsesEnglish ? "This Week" : "本週"
        case .thisMonth:  return locale.ratiocinatorUsesEnglish ? "This Month" : "本月"
        case .lastMonth:  return locale.ratiocinatorUsesEnglish ? "Last Month" : "上月"
        case .thisYear:   return locale.ratiocinatorUsesEnglish ? "This Year" : "今年"
        case .allTime:    return locale.ratiocinatorUsesEnglish ? "All" : "全部"
        case .custom(let start, let end):
            let f = DateFormatter()
            f.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_TW")
            f.dateFormat = locale.ratiocinatorUsesEnglish ? "MMM d" : "M/d"
            return "\(f.string(from: start)) – \(f.string(from: end))"
        }
    }

    /// Inclusive start, exclusive end. nil for `.allTime` (no bounds).
    var dateRange: (start: Date, end: Date)? {
        let cal = Calendar.current
        let now = Date()
        switch self {
        case .thisWeek:
            guard let interval = cal.dateInterval(of: .weekOfYear, for: now) else { return nil }
            return (interval.start, interval.end)
        case .thisMonth:
            guard let interval = cal.dateInterval(of: .month, for: now) else { return nil }
            return (interval.start, interval.end)
        case .lastMonth:
            guard let lastMonth = cal.date(byAdding: .month, value: -1, to: now),
                  let interval = cal.dateInterval(of: .month, for: lastMonth) else { return nil }
            return (interval.start, interval.end)
        case .thisYear:
            guard let interval = cal.dateInterval(of: .year, for: now) else { return nil }
            return (interval.start, interval.end)
        case .allTime:
            return nil
        case .custom(let start, let end):
            // Normalize end to end-of-day exclusive.
            let normalizedEnd = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: end)) ?? end
            return (cal.startOfDay(for: start), normalizedEnd)
        }
    }

    /// The previous equivalent range, used for delta comparisons. nil for
    /// `.allTime` and `.custom` (no obvious "previous" period for those).
    var previousRange: (start: Date, end: Date)? {
        let cal = Calendar.current
        guard let current = dateRange else { return nil }
        let component: Calendar.Component
        switch self {
        case .thisWeek:               component = .weekOfYear
        case .thisMonth, .lastMonth:  component = .month
        case .thisYear:               component = .year
        case .allTime, .custom:       return nil
        }
        guard let prevStart = cal.date(byAdding: component, value: -1, to: current.start) else {
            let duration = current.end.timeIntervalSince(current.start)
            return (current.start.addingTimeInterval(-duration), current.start)
        }
        return (prevStart, current.start)
    }
}
