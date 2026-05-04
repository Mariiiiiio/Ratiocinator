import UIKit
import BackgroundTasks

final class AppDelegate: NSObject, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        registerBackgroundTasks()
        return true
    }

    // MARK: - Background Task Registration

    private func registerBackgroundTasks() {
        // Lightweight metadata refresh (~30 sec budget)
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: BackgroundTaskIdentifier.refresh,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else { return }
            MainActor.assumeIsolated {
                BackgroundSyncManager.shared.handleAppRefresh(task: refreshTask)
            }
        }

        // Heavy processing task (minutes, requires charging)
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: BackgroundTaskIdentifier.processing,
            using: nil
        ) { task in
            guard let processingTask = task as? BGProcessingTask else { return }
            MainActor.assumeIsolated {
                BackgroundSyncManager.shared.handleProcessingTask(task: processingTask)
            }
        }
    }

    // MARK: - Scene Lifecycle

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}

// MARK: - Background Task Identifiers

enum BackgroundTaskIdentifier {
    static let refresh = "com.countin.sync.refresh"
    static let processing = "com.countin.sync.process"
}
