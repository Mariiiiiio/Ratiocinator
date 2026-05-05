import SwiftUI

@main
struct CountinApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()
    @State private var auth = AuthCoordinator.shared

    var body: some Scene {
        WindowGroup {
            Group {
                switch auth.session {
                case .unknown:
                    BootstrapView()
                case .signedOut:
                    SignInView()
                case .signedIn:
                    MainTabView()
                }
            }
            .environment(appState)
            .task {
                do {
                    try await AppStartupService.shared.bootstrap()
                } catch {
                    AppLogger.app.error("Bootstrap failed: \(error)")
                }
                await auth.bootstrap()
            }
            .task(id: auth.session) {
                if case .signedIn = auth.session {
                    await CloudKitSyncEngine.shared.bootstrap()
                }
            }
        }
    }
}

struct BootstrapView: View {
    var body: some View {
        ZStack {
            DesignTokens.Color.surfaceBackground.ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "chart.line.uptrend.xyaxis.circle.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(DesignTokens.Color.accent)
                Text("Countin")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                ProgressView()
            }
        }
    }
}
