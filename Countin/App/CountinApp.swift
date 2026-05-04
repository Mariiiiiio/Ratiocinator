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
                    RootView()
                }
            }
            .environment(appState)
            .onOpenURL { url in
                NotificationCenter.default.post(
                    name: .oauthCallbackReceived,
                    object: url
                )
            }
            .task {
                do {
                    try await AppStartupService.shared.bootstrap()
                    // Restore auth state
                    let tokenManager = TokenManager.shared
                    if tokenManager.isAuthenticated {
                        appState.currentUserEmail = tokenManager.currentEmail
                        appState.isAuthenticated = true
                    }
                } catch {
                    AppLogger.sync.error("Bootstrap failed: \(error)")
                }
                isBootstrapping = false
            }
        }
    }
}

struct BootstrapView: View {
    var body: some View {
        ZStack {
            Color(hex: "#1a1a2e").ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "chart.line.uptrend.xyaxis.circle.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(LinearGradient(colors: [.blue, .cyan], startPoint: .top, endPoint: .bottom))
                Text("Countin")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            }
        }
    }
}

// MARK: - Root View (Auth Gate)

struct RootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            if appState.isAuthenticated {
                MainTabView()
            } else {
                LoginView()
            }
        }
        .animation(.easeInOut(duration: 0.3), value: appState.isAuthenticated)
    }
}
