import AppIntents
import Foundation

/// Time-range options exposed to Siri / Shortcuts. Distinct from
/// `AnalyticsTimeRange` (which is the in-app picker enum) so each layer can
/// evolve independently — Siri vocabulary is a superset (today / yesterday)
/// while the analytics chip strip keeps presets the user actually picks.
enum SiriTimeRange: String, AppEnum {
    case today
    case yesterday
    case thisWeek
    case lastWeek
    case thisMonth
    case lastMonth
    case thisYear

    static let typeDisplayRepresentation: TypeDisplayRepresentation =
        TypeDisplayRepresentation(name: "時間範圍")

    static let caseDisplayRepresentations: [SiriTimeRange: DisplayRepresentation] = [
        .today:     DisplayRepresentation(title: "今天"),
        .yesterday: DisplayRepresentation(title: "昨天"),
        .thisWeek:  DisplayRepresentation(title: "本週"),
        .lastWeek:  DisplayRepresentation(title: "上週"),
        .thisMonth: DisplayRepresentation(title: "本月"),
        .lastMonth: DisplayRepresentation(title: "上個月"),
        .thisYear:  DisplayRepresentation(title: "今年"),
    ]

    /// Inclusive start, exclusive end. Resolved against `Calendar.current` at the moment of access.
    var dateRange: (start: Date, end: Date) {
        let cal = Calendar.current
        let now = Date()
        switch self {
        case .today:
            let start = cal.startOfDay(for: now)
            let end = cal.date(byAdding: .day, value: 1, to: start) ?? now
            return (start, end)
        case .yesterday:
            let todayStart = cal.startOfDay(for: now)
            let yesterdayStart = cal.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart
            return (yesterdayStart, todayStart)
        case .thisWeek:
            let i = cal.dateInterval(of: .weekOfYear, for: now) ?? DateInterval(start: now, duration: 0)
            return (i.start, i.end)
        case .lastWeek:
            guard let lw = cal.date(byAdding: .weekOfYear, value: -1, to: now),
                  let i = cal.dateInterval(of: .weekOfYear, for: lw) else {
                return (now, now)
            }
            return (i.start, i.end)
        case .thisMonth:
            let i = cal.dateInterval(of: .month, for: now) ?? DateInterval(start: now, duration: 0)
            return (i.start, i.end)
        case .lastMonth:
            guard let lm = cal.date(byAdding: .month, value: -1, to: now),
                  let i = cal.dateInterval(of: .month, for: lm) else {
                return (now, now)
            }
            return (i.start, i.end)
        case .thisYear:
            let i = cal.dateInterval(of: .year, for: now) ?? DateInterval(start: now, duration: 0)
            return (i.start, i.end)
        }
    }

    var displayName: String {
        Self.caseDisplayRepresentations[self]?.title.key.description ?? rawValue
    }
}
