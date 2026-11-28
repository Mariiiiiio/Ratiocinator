import Foundation
import UserNotifications

/// Local notifications when a budget crosses 100% spending. Notifications fire
/// at most once per budget per calendar month to avoid spam — the user can
/// review continuing overruns on the Dashboard's BudgetSummaryCard.
///
/// Permission is requested lazily — we ask the first time the user creates a
/// budget, not on app launch. If denied, the feature silently no-ops.
final class BudgetNotificationService: @unchecked Sendable {

    static let shared = BudgetNotificationService()

    private let service = BudgetService.shared
    private let center = UNUserNotificationCenter.current()

    private init() {}

    // MARK: - Permission

    /// Request alert+sound permission. Idempotent; returns the granted state.
    @discardableResult
    func requestPermissionIfNeeded() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default:
            return false
        }
    }

    // MARK: - Check after a save

    /// Inspects the budget(s) affected by a categoryId — both the per-category
    /// budget and the "all" total budget — and schedules a notification for
    /// any that newly crossed 100% (overrun) or 80% (early warning) this month.
    func checkBudgetsAfterTransaction(categoryId: String?) async {
        do {
            let progresses = try await service.currentMonthProgress()
            for progress in progresses {
                let bid = progress.budget.id
                let isAffected = (progress.budget.categoryId == nil) || (progress.budget.categoryId == categoryId)
                guard isAffected else { continue }
                if progress.isOverBudget {
                    guard !hasNotifiedThisMonth(budgetId: bid) else { continue }
                    await scheduleNotification(progress: progress, kind: .overrun)
                    markNotifiedThisMonth(budgetId: bid)
                } else if progress.isWarning {
                    guard !hasNotifiedThisMonth(budgetId: bid, suffix: ".warning") else { continue }
                    await scheduleNotification(progress: progress, kind: .warning)
                    markNotifiedThisMonth(budgetId: bid, suffix: ".warning")
                }
            }
        } catch {
            AppLogger.app.error("BudgetNotification check failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Private

    private enum Kind { case overrun, warning }

    private func scheduleNotification(progress: BudgetService.BudgetProgress, kind: Kind) async {
        let granted = await requestPermissionIfNeeded()
        guard granted else { return }

        let categoryName = progress.category?.name ?? "全部支出"
        let amount = progress.effectiveLimit.twdString
        let spent = progress.spent.twdString
        let percent = Int(progress.ratio * 100)

        let content = UNMutableNotificationContent()
        switch kind {
        case .overrun:
            let over = (progress.spent - progress.effectiveLimit).twdString
            content.title = "\(categoryName)預算超支"
            content.body = "本月已花 \(spent) / \(amount)，超出 \(over)（\(percent)%）"
        case .warning:
            let remaining = (progress.effectiveLimit - progress.spent).twdString
            content.title = "\(categoryName)預算即將用完"
            content.body = "本月已花 \(spent) / \(amount)（\(percent)%），剩餘 \(remaining)"
        }
        content.sound = .default

        let idPrefix = kind == .overrun ? "budget-overrun" : "budget-warning"
        let request = UNNotificationRequest(
            identifier: "\(idPrefix)-\(progress.budget.id)-\(monthKey())",
            content: content,
            trigger: nil   // fire immediately
        )
        do {
            try await center.add(request)
        } catch {
            AppLogger.app.error("Schedule budget notification failed: \(error.localizedDescription)")
        }
    }

    private func hasNotifiedThisMonth(budgetId: String, suffix: String = "") -> Bool {
        UserDefaults.standard.bool(forKey: storageKey(for: budgetId) + suffix)
    }

    private func markNotifiedThisMonth(budgetId: String, suffix: String = "") {
        UserDefaults.standard.set(true, forKey: storageKey(for: budgetId) + suffix)
    }

    private func storageKey(for budgetId: String) -> String {
        "com.ratiocinator.budgetNotified.\(budgetId).\(monthKey())"
    }

    private func monthKey() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        return f.string(from: Date())
    }
}
