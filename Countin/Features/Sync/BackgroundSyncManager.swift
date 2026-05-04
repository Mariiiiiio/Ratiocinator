import Foundation
import BackgroundTasks

/// Manages BGTaskScheduler registration and handling.
/// Follows iOS constraints: tasks are short, idempotent, and gracefully handle cancellation.
final class BackgroundSyncManager: @unchecked Sendable {
    static let shared = BackgroundSyncManager()

    private let coordinator = SyncCoordinator.shared

    private init() {}

    // MARK: - Schedule

    /// Schedule the next lightweight metadata refresh.
    /// Must be called after each task completion to maintain the refresh cycle.
    func scheduleAppRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: BackgroundTaskIdentifier.refresh)
        // Earliest at 15 minutes; iOS may delay significantly longer
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
            AppLogger.sync.debug("BGAppRefreshTask scheduled")
        } catch {
            AppLogger.sync.warning("BGAppRefreshTask schedule failed: \(error)")
        }
    }

    /// Schedule heavy processing (requires charging + idle).
    func scheduleProcessingTask() {
        let request = BGProcessingTaskRequest(identifier: BackgroundTaskIdentifier.processing)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = true
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)  // at least 1 hour later
        do {
            try BGTaskScheduler.shared.submit(request)
            AppLogger.sync.debug("BGProcessingTask scheduled")
        } catch {
            AppLogger.sync.warning("BGProcessingTask schedule failed: \(error)")
        }
    }

    // MARK: - Handle BGAppRefreshTask (~30 seconds budget)
    // Performs only: Gmail metadata fetch + check for new messages
    // Does NOT download full email bodies

    @MainActor
    func handleAppRefresh(task: BGAppRefreshTask) {
        // Immediately re-schedule for next cycle
        scheduleAppRefresh()

        let taskID = Task {
            do {
                let newCount = try await coordinator.performMetadataSync()
                AppLogger.sync.info("BGAppRefresh: found \(newCount) new messages")
                task.setTaskCompleted(success: true)
            } catch {
                AppLogger.sync.error("BGAppRefresh failed: \(error)")
                task.setTaskCompleted(success: false)
            }
        }

        // Graceful cancellation when iOS requests early termination
        task.expirationHandler = {
            AppLogger.sync.warning("BGAppRefreshTask expired — cancelling")
            taskID.cancel()
        }
    }

    // MARK: - Handle BGProcessingTask (minutes, charging required)
    // Performs: full email download + parse + classify + dedup

    @MainActor
    func handleProcessingTask(task: BGProcessingTask) {
        scheduleProcessingTask()  // re-schedule for next cycle

        let taskID = Task {
            do {
                let result = try await coordinator.performFullSync(triggeredBy: .bgProcessing)
                AppLogger.sync.info("BGProcessingTask: parsed \(result.parsed) messages")
                task.setTaskCompleted(success: true)
            } catch {
                AppLogger.sync.error("BGProcessingTask failed: \(error)")
                task.setTaskCompleted(success: false)
            }
        }

        task.expirationHandler = {
            AppLogger.sync.warning("BGProcessingTask expired — saving checkpoint")
            taskID.cancel()
        }
    }
}
