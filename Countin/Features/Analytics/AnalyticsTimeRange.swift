import Foundation

/// User-facing time-range options for analytics views. Each case resolves to a
/// concrete `(start, end)` window via `dateRange`.
///
/// Phase 5 introduces a Shortcuts-facing `TimeRange` AppEnum with similar cases
/// — keeping these separate for now since the AppEnum has additional scope
/// (today, yesterday, custom intervals) that we don't need for the initial UI.
enum AnalyticsTimeRange: String, CaseIterable, Sendable, Identifiable {
    case thisWeek
    case thisMonth
    case lastMonth
    case thisYear
    case allTime

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .thisWeek:   return "本週"
        case .thisMonth:  return "本月"
        case .lastMonth:  return "上月"
        case .thisYear:   return "今年"
        case .allTime:    return "全部"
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
        }
    }

    /// The previous equivalent range, used for delta comparisons.
    var previousRange: (start: Date, end: Date)? {
        let cal = Calendar.current
        guard let current = dateRange else { return nil }
        let duration = current.end.timeIntervalSince(current.start)
        let component: Calendar.Component
        switch self {
        case .thisWeek:  component = .weekOfYear
        case .thisMonth, .lastMonth: component = .month
        case .thisYear:  component = .year
        case .allTime:   return nil
        }
        guard let prevStart = cal.date(byAdding: component, value: -1, to: current.start) else {
            return (current.start.addingTimeInterval(-duration), current.start)
        }
        return (prevStart, current.start)
    }
}
