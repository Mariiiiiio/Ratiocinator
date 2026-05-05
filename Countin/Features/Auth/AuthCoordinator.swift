import AuthenticationServices
import Foundation
import Observation

/// Owns the user session lifecycle: bootstrap from Keychain on launch, persist
/// new sign-ins, react to credential revocation, and broadcast state changes
/// for SwiftUI to gate on.
///
/// Persistence uses `KeychainService.Tags.appleUserID/Name/Email`. The
/// userIdentifier is the canonical key — name/email are display-only.
@Observable
@MainActor
final class AuthCoordinator {

    enum Session: Sendable, Equatable {
        case unknown                // first launch, before bootstrap completes
        case signedOut
        case signedIn(UserSession)
    }

    static let shared = AuthCoordinator()

    var session: Session = .unknown
    var lastError: String?

    private let keychain = KeychainService.shared
    private let signInService = SignInWithAppleService()

    private init() {}

    // MARK: - Bootstrap

    /// Restores the persisted session if any, then verifies the credential is still valid.
    /// Call from the App's `.task` modifier on launch.
    func bootstrap() async {
        do {
            guard let userID = try keychain.loadString(tag: KeychainService.Tags.appleUserID) else {
                session = .signedOut
                return
            }

            // Debug users skip Apple's credential-state check — they're synthetic
            // identities created via signInAsDebugUser() for simulator testing.
            #if DEBUG
            if userID.hasPrefix(Self.debugUserPrefix) {
                let name  = (try? keychain.loadString(tag: KeychainService.Tags.appleUserName))?.nonEmpty
                let email = (try? keychain.loadString(tag: KeychainService.Tags.appleUserEmail))?.nonEmpty
                session = .signedIn(UserSession(id: userID, name: name, email: email, signedInAt: Date()))
                AppLogger.app.info("Auth bootstrap: debug session restored")
                return
            }
            #endif

            let state = await signInService.currentCredentialState(userID: userID)
            switch state {
            case .authorized:
                let name  = (try? keychain.loadString(tag: KeychainService.Tags.appleUserName))?.nonEmpty
                let email = (try? keychain.loadString(tag: KeychainService.Tags.appleUserEmail))?.nonEmpty
                session = .signedIn(UserSession(id: userID, name: name, email: email, signedInAt: Date()))
                AppLogger.app.info("Auth bootstrap: signed in as \(userID, privacy: .private(mask: .hash))")
            case .revoked, .notFound, .transferred:
                AppLogger.app.warning("Auth credential no longer valid (\(state.rawValue)) — clearing local session")
                try? await clearLocalSession()
                session = .signedOut
            @unknown default:
                session = .signedOut
            }
        } catch {
            lastError = error.localizedDescription
            session = .signedOut
        }
    }

    #if DEBUG
    static let debugUserPrefix = "DEBUG_"

    /// DEBUG-only: bypasses Sign in with Apple by creating a synthetic local user.
    /// CloudKit calls will fail (no iCloud account) but local DB operations work
    /// fine — useful for testing the manual entry flow on simulators where SIWA
    /// is flaky. Errors from the sync engine are logged but non-fatal.
    func signInAsDebugUser() async {
        let id = "\(Self.debugUserPrefix)local"
        do {
            try keychain.saveString(tag: KeychainService.Tags.appleUserID, value: id)
            try keychain.saveString(tag: KeychainService.Tags.appleUserName, value: "Debug User")
            try keychain.saveString(tag: KeychainService.Tags.appleUserEmail, value: "debug@countin.local")
            session = .signedIn(UserSession(
                id: id,
                name: "Debug User",
                email: "debug@countin.local",
                signedInAt: Date()
            ))
            AppLogger.app.info("Signed in as debug user")
        } catch {
            lastError = error.localizedDescription
        }
    }
    #endif

    // MARK: - Sign In

    /// Persists a fresh session from a `SignInWithAppleButton.onCompletion` result.
    func handleSignIn(authorization: ASAuthorization) async {
        do {
            let userSession = try signInService.session(from: authorization)
            try keychain.saveString(tag: KeychainService.Tags.appleUserID, value: userSession.id)
            if let name = userSession.name {
                try keychain.saveString(tag: KeychainService.Tags.appleUserName, value: name)
            }
            if let email = userSession.email {
                try keychain.saveString(tag: KeychainService.Tags.appleUserEmail, value: email)
            }
            session = .signedIn(userSession)
            AppLogger.app.info("Sign in success")
        } catch {
            lastError = error.localizedDescription
            AppLogger.app.error("Sign in handling failed: \(error.localizedDescription)")
        }
    }

    func handleSignInError(_ error: any Error) {
        lastError = (error as? SignInWithAppleService.SignInError)?.errorDescription
            ?? error.localizedDescription
        AppLogger.app.error("Sign in failed: \(self.lastError ?? "unknown")")
    }

    // MARK: - Sign Out / Delete

    /// Local sign-out: clears Keychain entries but does NOT touch CloudKit.
    /// User can re-sign-in with the same Apple ID and pull data back.
    func signOut() async {
        try? await clearLocalSession()
        session = .signedOut
    }

    private func clearLocalSession() async throws {
        try keychain.delete(tag: KeychainService.Tags.appleUserID)
        try keychain.delete(tag: KeychainService.Tags.appleUserName)
        try keychain.delete(tag: KeychainService.Tags.appleUserEmail)
    }
}

// MARK: - Helpers

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

private extension ASAuthorizationAppleIDProvider.CredentialState {
    var rawValue: String {
        switch self {
        case .authorized:  return "authorized"
        case .revoked:     return "revoked"
        case .notFound:    return "notFound"
        case .transferred: return "transferred"
        @unknown default:  return "unknown"
        }
    }
}
