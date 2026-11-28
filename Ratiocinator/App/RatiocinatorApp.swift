import SwiftUI


@main
struct RatiocinatorApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(AppLanguage.storageKey) private var languageRawValue = AppLanguage.system.rawValue
    @AppStorage(AppCurrency.storageKey) private var currencyRawValue = AppCurrency.twd.rawValue
    @AppStorage("ratiocinator.onboardingCompleted") private var onboardingCompleted = false
    @State private var appState = AppState()
    @State private var auth = AuthCoordinator.shared

    private var appLanguage: AppLanguage {
        AppLanguage(rawValue: languageRawValue) ?? .system
    }

    #if DEBUG
    /// `simctl launch booted com.ratiocinator.app -ratiocinatorSkipAuth` bypasses Firebase
    /// auth for local UI testing (no network, no credentials). DEBUG-only.
    private let debugSkipAuth = ProcessInfo.processInfo.arguments.contains("-ratiocinatorSkipAuth")
    #endif

    private var isAuthBypassed: Bool {
        #if DEBUG
        return debugSkipAuth
        #else
        return false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            AppLockGate {
                if isAuthBypassed {
                    if onboardingCompleted {
                        MainTabView()
                    } else {
                        OnboardingView()
                    }
                } else {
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
            }
            // Rebuild on currency change so every amount re-formats. Tab/module
            // selection lives in appState (@State here) and survives the rebuild.
            .id(currencyRawValue)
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
                if url.scheme == "ratiocinator", url.host == "add" {
                    appState.pendingQuickAdd = true
                    return
                }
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
                Text("Ratiocinator")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                ProgressView()
            }
        }
    }
}
