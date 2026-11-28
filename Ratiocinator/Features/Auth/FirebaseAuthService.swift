@preconcurrency import FirebaseAuth
import FirebaseCore
import Foundation
@preconcurrency import GoogleSignIn
import UIKit

/// Wraps Firebase Auth and Google Sign-In behind a small async API.
/// AuthCoordinator is the only caller; views never touch Firebase types directly.
@MainActor
final class FirebaseAuthService {

    enum AuthError: LocalizedError {
        case noPresentingViewController
        case missingIDToken
        case notAnonymous
        case providerError(String)

        var errorDescription: String? {
            switch self {
            case .noPresentingViewController: return "找不到可顯示登入畫面的視窗"
            case .missingIDToken:             return "Google 未回傳 ID Token"
            case .notAnonymous:               return "目前不是匿名帳號，無法升級"
            case .providerError(let m):       return m
            }
        }
    }

    static let shared = FirebaseAuthService()
    private init() {}

    var currentUser: User? { Auth.auth().currentUser }

    func userSession(from user: User) -> UserSession {
        Self.makeSession(from: user)
    }

    // MARK: - State listener

    /// Adds an auth state listener. The Firebase `User` is converted to a Sendable
    /// `UserSession?` inside the listener so callers can safely hop actors with it.
    func addStateListener(_ block: @escaping @Sendable (UserSession?) -> Void) -> AuthStateDidChangeListenerHandle {
        Auth.auth().addStateDidChangeListener { _, user in
            let session: UserSession? = user.map { Self.makeSession(from: $0) }
            block(session)
        }
    }

    func removeStateListener(_ handle: AuthStateDidChangeListenerHandle) {
        Auth.auth().removeStateDidChangeListener(handle)
    }

    var currentSession: UserSession? {
        currentUser.map { Self.makeSession(from: $0) }
    }

    /// Non-isolated factory so it can run inside the Firebase listener closure
    /// (which is invoked on Firebase's main queue, but lacks @MainActor metadata).
    nonisolated static func makeSession(from user: User) -> UserSession {
        UserSession(
            uid: user.uid,
            displayName: user.displayName,
            email: user.email,
            isAnonymous: user.isAnonymous,
            signedInAt: Date()
        )
    }

    // MARK: - Sign in

    func signInAnonymously() async throws -> UserSession {
        let result = try await Auth.auth().signInAnonymously()
        return userSession(from: result.user)
    }

    func signInWithEmail(_ email: String, password: String) async throws -> UserSession {
        let result = try await Auth.auth().signIn(withEmail: email, password: password)
        return userSession(from: result.user)
    }

    func signUpWithEmail(_ email: String, password: String) async throws -> UserSession {
        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        return userSession(from: result.user)
    }

    func signInWithGoogle() async throws -> UserSession {
        let credential = try await googleCredential()
        let result = try await Auth.auth().signIn(with: credential)
        return userSession(from: result.user)
    }

    // MARK: - Upgrade anonymous → permanent

    /// Links the current anonymous account to an email+password credential.
    /// Same `uid` is preserved, so local data stays associated.
    func upgradeAnonymousToEmail(_ email: String, password: String) async throws -> UserSession {
        guard let user = currentUser, user.isAnonymous else { throw AuthError.notAnonymous }
        let credential = EmailAuthProvider.credential(withEmail: email, password: password)
        let result = try await user.link(with: credential)
        return userSession(from: result.user)
    }

    /// Links the current anonymous account to a Google credential.
    func upgradeAnonymousToGoogle() async throws -> UserSession {
        guard let user = currentUser, user.isAnonymous else { throw AuthError.notAnonymous }
        let credential = try await googleCredential()
        let result = try await user.link(with: credential)
        return userSession(from: result.user)
    }

    // MARK: - Sign out / delete

    func signOut() throws {
        GIDSignIn.sharedInstance.signOut()
        try Auth.auth().signOut()
    }

    func deleteCurrentUser() async throws {
        guard let user = currentUser else { return }
        try await user.delete()
        GIDSignIn.sharedInstance.signOut()
    }

    // MARK: - URL callback (Google Sign-In)

    @discardableResult
    func handleGoogleURL(_ url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    /// Silently restores a prior Google sign-in if the user previously signed in
    /// with Google on this device. No-op otherwise.
    func restorePreviousGoogleSignIn() async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            GIDSignIn.sharedInstance.restorePreviousSignIn { _, _ in
                cont.resume()
            }
        }
    }

    // MARK: - Private

    private func googleCredential() async throws -> AuthCredential {
        guard let presenting = topViewController() else {
            throw AuthError.noPresentingViewController
        }
        let result: GIDSignInResult = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenting)
        guard let idToken = result.user.idToken?.tokenString else {
            throw AuthError.missingIDToken
        }
        return GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )
    }

    private func topViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes
                .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              let root = scene.keyWindow?.rootViewController else {
            return nil
        }
        var current = root
        while let presented = current.presentedViewController {
            current = presented
        }
        return current
    }
}
