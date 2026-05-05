import SwiftUI

@main
struct CountinApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()
    @State private var isBootstrapping = true

    var body: some Scene {
        WindowGroup {
            Group {
                if isBootstrapping {
                    BootstrapView()
                } else {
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
                isBootstrapping = false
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
