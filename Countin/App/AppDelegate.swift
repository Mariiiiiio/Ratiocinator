import FirebaseCore
import GoogleSignIn
import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        FirebaseApp.configure()

        if let clientID = FirebaseApp.app()?.options.clientID {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        }

        UNUserNotificationCenter.current().delegate = self
        QuickLogNotificationService.shared.registerCategory()

        // 背景自動掃描刷卡截圖：registration must happen before launch ends.
        ScreenshotInboxService.registerBackgroundTask()
        ScreenshotInboxService.shared.scheduleNextBackgroundScan()
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension AppDelegate: UNUserNotificationCenterDelegate {

    /// 通知回覆記帳：parse the inline reply and persist without opening the app.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == QuickLogNotificationService.replyActionIdentifier,
              let textResponse = response as? UNTextInputNotificationResponse
        else { return }
        await QuickLogNotificationService.shared.handleReply(textResponse.userText)
    }

    /// Show notifications while the app is foregrounded too.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
