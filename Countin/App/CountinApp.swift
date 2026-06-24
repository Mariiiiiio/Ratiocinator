import SwiftUI


@main
struct CountinApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(AppLanguage.storageKey) private var languageRawValue = AppLanguage.system.rawValue
    @AppStorage("countin.onboardingCompleted") private var onboardingCompleted = false
    @State private var appState = AppState()
    @State private var auth = AuthCoordinator.shared

    private var appLanguage: AppLanguage {
        AppLanguage(rawValue: languageRawValue) ?? .system
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch auth.session {
                case .unknown:
                    BootstrapView()
                case .signedOut:
                    SignInView()
                case .signedIn:
                    if onboardingCompleted {
                        MainTabView()
                    } else {
                        OnboardingView()
                    }
                }
            }
            .environment(appState)
            .applyLocale(appLanguage.locale)
            .task {
                do {
                    try await AppStartupService.shared.bootstrap()
                } catch {
                    AppLogger.app.error("Bootstrap failed: \(error)")
                }
                await auth.bootstrap()
            }
            .onOpenURL { url in
                FirebaseAuthService.shared.handleGoogleURL(url)
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func applyLocale(_ locale: Locale?) -> some View {
        if let locale {
            environment(\.locale, locale)
        } else {
            self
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
