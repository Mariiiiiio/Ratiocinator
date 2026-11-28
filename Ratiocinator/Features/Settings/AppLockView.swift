import SwiftUI
import LocalAuthentication

/// Face ID / passcode gate for the whole app (設定 → App 鎖).
///
/// When enabled, the app locks on cold start and whenever it leaves the
/// foreground; `AppLockGate` overlays an opaque lock screen (which doubles as
/// the App Switcher snapshot mask) until `LAContext` succeeds. Devices without
/// any biometry/passcode fall back to unlocked so users can't lock themselves out.
enum AppLock {
    static let enabledKey = "ratiocinator.appLockEnabled"

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    /// Whether this device can evaluate any auth policy at all.
    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    static func authenticate() async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            return true // no passcode set on device — don't brick the app
        }
        do {
            // Biometrics first, device passcode as automatic fallback.
            return try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: AppLanguage.currentLocale.ratiocinatorUsesEnglish
                    ? "Unlock Ratiocinator" : "解鎖 Ratiocinator"
            )
        } catch {
            return false
        }
    }
}

/// Wraps the app's root content; shows the lock screen until authenticated.
struct AppLockGate<Content: View>: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale
    @AppStorage(AppLock.enabledKey) private var lockEnabled = false

    @State private var isLocked = AppLock.isEnabled
    @State private var isAuthenticating = false

    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            content

            if lockEnabled && isLocked {
                lockScreen
                    .transition(.opacity)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard lockEnabled else { return }
            switch phase {
            case .background:
                isLocked = true
            case .active:
                if isLocked { Task { await unlock() } }
            default:
                break
            }
        }
        .task {
            if lockEnabled && isLocked { await unlock() }
        }
    }

    private var lockScreen: some View {
        ZStack {
            DesignTokens.Color.surfaceBackground.ignoresSafeArea()
            VStack(spacing: DesignTokens.Spacing.xl) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(DesignTokens.Color.accent)
                Text("Ratiocinator")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Button {
                    Task { await unlock() }
                } label: {
                    Label(locale.ratiocinatorUsesEnglish ? "Unlock" : "解鎖",
                          systemImage: "faceid")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, DesignTokens.Spacing.xl)
                        .frame(height: 44)
                        .background(DesignTokens.Color.accent)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(.pressable)
                .disabled(isAuthenticating)
            }
        }
    }

    private func unlock() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        if await AppLock.authenticate() {
            withAnimation(DesignTokens.Motion.crossFade) { isLocked = false }
        }
    }
}
