@preconcurrency import FirebaseAuth
import Foundation
import Observation

/// Owns the user session lifecycle: subscribes to Firebase auth state, restores
/// any prior Google session on launch, exposes sign-in / sign-up / upgrade /
/// sign-out actions for the UI.
///
/// Views read `session` to gate between SignInView and MainTabView.
@Observable
@MainActor
final class AuthCoordinator {

    enum Session: Sendable, Equatable {
        case unknown    // pre-bootstrap; show splash
        case signedOut
        case signedIn(UserSession)
    }

    static let shared = AuthCoordinator()

    var session: Session = .unknown
    var lastError: String?

    private let service = FirebaseAuthService.shared
    private var listenerHandle: AuthStateDidChangeListenerHandle?

    private init() {
        // IMPORTANT: do NOT touch Firebase here. SwiftUI initializes `@State`
        // stored properties (including `auth = AuthCoordinator.shared`) BEFORE
        // `AppDelegate.didFinishLaunchingWithOptions` runs `FirebaseApp.configure()`.
        // Calling `Auth.auth()` before configure fatalErrors. Listener registration
        // is deferred to `bootstrap()`, which is called from `.task` (after launch).
    }

    // MARK: - Bootstrap

    /// Registers the auth state listener (idempotent), restores any prior Google
    /// session silently, then publishes initial state. Must be called after
    /// `FirebaseApp.configure()` has run — typically from a SwiftUI `.task`.
    func bootstrap() async {
        if listenerHandle == nil {
            listenerHandle = service.addStateListener { [weak self] userSession in
                Task { @MainActor in
                    self?.apply(userSession)
                }
            }
        }
        await service.restorePreviousGoogleSignIn()
        apply(service.currentSession)
    }

    private func apply(_ userSession: UserSession?) {
        if let userSession {
            session = .signedIn(userSession)
        } else {
            session = .signedOut
        }
    }

    // MARK: - Sign in

    func signInAnonymously() async {
        await perform { _ = try await service.signInAnonymously() }
    }

    func signInWithEmail(_ email: String, password: String) async {
        await perform { _ = try await service.signInWithEmail(email, password: password) }
    }

    func signUpWithEmail(_ email: String, password: String) async {
        await perform { _ = try await service.signUpWithEmail(email, password: password) }
    }

    func signInWithGoogle() async {
        await perform { _ = try await service.signInWithGoogle() }
    }

    // MARK: - Upgrade

    func upgradeAnonymousToEmail(_ email: String, password: String) async {
        await perform { _ = try await service.upgradeAnonymousToEmail(email, password: password) }
    }

    func upgradeAnonymousToGoogle() async {
        await perform { _ = try await service.upgradeAnonymousToGoogle() }
    }

    // MARK: - Sign out / delete

    func signOut() async {
        await perform { try service.signOut() }
    }

    func deleteAccount() async {
        await perform { try await service.deleteCurrentUser() }
    }

    // MARK: - Helpers

    private func perform(_ body: () async throws -> Void) async {
        lastError = nil
        do {
            try await body()
        } catch {
            lastError = error.localizedDescription
            AppLogger.app.error("Auth action failed: \(error.localizedDescription)")
        }
    }
}
