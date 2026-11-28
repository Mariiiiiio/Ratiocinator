import Foundation

// MARK: - Pure projection model (no DB — unit-testable)

enum StressLevel: String, Sendable {
    case green   // 安全
    case yellow  // 需要注意
    case red     // 高風險
}

/// A single scheduled cash movement: +inflow / -outflow.
struct CashEvent: Sendable, Identifiable {
    let id = UUID()
    let date: Date
    let amount: Double
    let label: String
}

/// A running-balance projection over a horizon, built from scheduled events.
/// The trough (lowest point) can only occur right after an outflow, so we only
/// need to check the start and each event point — no day-by-day loop.
/// // ponytail: flows = income/subs/loans + a flat historical daily-burn event per
/// day (60-day average). Not a per-category burn model; upgrade if seasonality matters.
struct CashFlowProjection: Sendable {
    let startBalance: Double
    let now: Date
    let horizonDays: Int
    let events: [CashEvent]   // sorted ascending by date, already clipped to the horizon

    private var cal: Calendar { Calendar.current }

    /// Running balance after every event up to and including `date`.
    func balance(on date: Date) -> Double {
        startBalance + events.filter { $0.date <= date }.reduce(0) { $0 + $1.amount }
    }

    /// Projected balance `days` days from now. Compares on day granularity so the
    /// result doesn't flicker with the wall-clock hour the app is opened (events
    /// are stamped at 09:00; `now` is the real time).
    func waterLevel(daysAhead days: Int) -> Double {
        let cutoff = cal.date(byAdding: .day, value: days, to: cal.startOfDay(for: now)) ?? now
        return startBalance + events
            .filter { cal.startOfDay(for: $0.date) <= cutoff }
            .reduce(0) { $0 + $1.amount }
    }

    /// Lowest running balance across the horizon, and when it happens.
    var trough: (balance: Double, date: Date, cause: String?) {
        var running = startBalance
        var minBalance = startBalance
        var minDate = now
        var cause: String? = nil
        for e in events {
            running += e.amount
            if running < minBalance {
                minBalance = running
                minDate = e.date
                cause = e.amount < 0 ? e.label : cause
            }
        }
        return (minBalance, minDate, cause)
    }

    /// First date the running balance dips below `floor` (e.g. the emergency fund).
    func firstDate(below floor: Double) -> Date? {
        var running = startBalance
        if running < floor { return now }
        for e in events {
            running += e.amount
            if running < floor { return e.date }
        }
        return nil
    }

    /// Largest purchase today that keeps the 90-day low above the emergency fund.
    /// The trough already nets every scheduled bill, so the only thing that must
    /// stay reserved is the protected fund itself — no double-ratiocinatorg of bills.
    func safeToSpend(emergencyFund fund: Double) -> Double {
        max(0, trough.balance - fund)
    }

    /// When, with no extra purchase, cash first drops below the emergency fund.
    func firstShortfall(emergencyFund: Double) -> Date? {
        firstDate(below: emergencyFund)
    }

    private func startOfNextMonth() -> Date {
        let comps = cal.dateComponents([.year, .month], from: now)
        let startThisMonth = cal.date(from: comps) ?? now
        return cal.date(byAdding: .month, value: 1, to: startThisMonth) ?? now
    }

    private var daysLeftInMonth: Int {
        let end = startOfNextMonth()
        let d = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: end)).day ?? 1
        return max(1, d)
    }

    /// Daily discretionary allowance to reach month-end while keeping the fund
    /// intact: (projected month-end balance − fund) / days left in month.
    func dailyLiving(emergencyFund: Double, extraOutflowToday: Double = 0) -> Double {
        let monthEnd = startOfNextMonth()
        let projected = balance(on: monthEnd) - extraOutflowToday - emergencyFund
        return max(0, projected) / Double(daysLeftInMonth)
    }

    /// Evaluate a hypothetical purchase made today. Two honest signals decide the
    /// tier (the trough already nets all scheduled bills):
    ///   red    — the post-purchase 90-day low dips into the protected fund
    ///   yellow — it stays above the fund but halves this month's living
    ///            allowance, or eats >75% of the safe cushion above the fund
    ///   green  — otherwise
    func assess(purchase: Double, emergencyFund fund: Double) -> StressAssessment {
        let withBuy = CashFlowProjection(
            startBalance: startBalance - purchase,
            now: now, horizonDays: horizonDays, events: events)
        let t = withBuy.trough
        let livingBefore = dailyLiving(emergencyFund: fund)
        let livingAfter = dailyLiving(emergencyFund: fund, extraOutflowToday: purchase)
        let headroomBefore = trough.balance - fund
        let headroomAfter = t.balance - fund

        let level: StressLevel = {
            if headroomAfter < 0 { return .red }
            if livingBefore > 0, livingAfter < livingBefore * 0.5 { return .yellow }
            if headroomBefore > 0, headroomAfter < headroomBefore * 0.25 { return .yellow }
            return .green
        }()

        return StressAssessment(
            level: level,
            purchase: purchase,
            troughBalance: t.balance,
            troughDate: t.date,
            troughCause: t.cause,
            water30: withBuy.waterLevel(daysAhead: 30),
            water60: withBuy.waterLevel(daysAhead: 60),
            water90: withBuy.waterLevel(daysAhead: 90),
            emergencyFund: fund,
            shortfallBelowFund: t.balance < fund ? fund - t.balance : nil,
            firstShortfallDate: withBuy.firstDate(below: fund),
            dailyLivingBefore: livingBefore,
            dailyLivingAfter: livingAfter,
            safeToSpend: safeToSpend(emergencyFund: fund))
    }
}

/// Structured result of a stress test. Numbers + dates only — the view composes
/// the localized reason / suggestion from these.
struct StressAssessment: Sendable {
    let level: StressLevel
    let purchase: Double
    let troughBalance: Double
    let troughDate: Date
    let troughCause: String?
    let water30: Double
    let water60: Double
    let water90: Double
    let emergencyFund: Double
    let shortfallBelowFund: Double?
    let firstShortfallDate: Date?
    let dailyLivingBefore: Double
    let dailyLivingAfter: Double
    let safeToSpend: Double
}

// MARK: - Loading service (impure shell)

/// Builds a `CashFlowProjection` from the user's real ledger: current balance +
/// scheduled fixed incomes, subscriptions, and loan due dates over the horizon.
final class CashFlowProjectionService: @unchecked Sendable {
    static let shared = CashFlowProjectionService()

    func loadProjection(now: Date = Date(), horizonDays: Int = 90) async throws -> CashFlowProjection {
        let txRepo = TransactionRepository()
        let balance = try await txRepo.cumulativeSurplus()
        async let incomes = FixedIncomeRepository().findActive()
        async let subs = SubscriptionRepository().findActive()
        async let loans = LoanRepository().findOutstanding()
        // Historical daily burn (60-day average, excluding auto-billed 訂閱費
        // which is already modelled as scheduled events below).
        async let burnTask = txRepo.averageDailyExpense(days: 60, excluding: ["訂閱費"], now: now)

        let cal = Calendar.current
        let horizonEnd = cal.date(byAdding: .day, value: horizonDays, to: now) ?? now
        var events: [CashEvent] = []

        for fi in try await incomes {
            var cursor = now, guardCount = 0
            while let d = fi.nextPostingDate(after: cursor), d <= horizonEnd, guardCount < 24 {
                events.append(CashEvent(date: d, amount: fi.amount, label: fi.name))
                cursor = d; guardCount += 1
            }
        }
        for s in try await subs {
            var cursor = now, guardCount = 0
            while let d = s.nextBillingDate(after: cursor), d <= horizonEnd, guardCount < 24 {
                events.append(CashEvent(date: d, amount: -s.amount, label: s.name))
                cursor = d; guardCount += 1
            }
        }
        for l in try await loans {
            guard let due = l.dueDate, due >= now, due <= horizonEnd else { continue }
            let amount = l.kind == .lend ? l.outstandingAmount : -l.outstandingAmount
            events.append(CashEvent(date: due, amount: amount, label: l.counterparty))
        }

        // Daily discretionary burn as one synthesized outflow per future day
        // (starting tomorrow — today's spending is already in the balance).
        // Keeps the pure model untouched: trough/water levels just see events.
        let burn = (try? await burnTask) ?? 0
        if burn >= 1 {
            let label = AppLanguage.currentLocale.ratiocinatorUsesEnglish ? "Daily living" : "日常開銷"
            let dayStart = cal.startOfDay(for: now)
            for day in 1...horizonDays {
                guard let d = cal.date(byAdding: .day, value: day, to: dayStart),
                      let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: d),
                      noon <= horizonEnd else { continue }
                events.append(CashEvent(date: noon, amount: -burn, label: label))
            }
        }

        events.sort { $0.date < $1.date }
        return CashFlowProjection(startBalance: balance, now: now, horizonDays: horizonDays, events: events)
    }

    /// Stress-test the impact of an expense that was just saved. The expense has
    /// already reduced the current balance, so we add it back to reconstruct the
    /// pre-expense state and assess the amount as today's "purchase".
    func assessExpenseImpact(amount: Double, emergencyFund: Double, now: Date = Date()) async throws -> StressAssessment {
        let base = try await loadProjection(now: now)
        let pre = CashFlowProjection(
            startBalance: base.startBalance + amount,
            now: base.now, horizonDays: base.horizonDays, events: base.events)
        return pre.assess(purchase: amount, emergencyFund: emergencyFund)
    }
}
