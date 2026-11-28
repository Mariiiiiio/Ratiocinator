import Foundation

/// Identity of the currently signed-in user, backed by Firebase Auth.
///
/// `uid` is Firebase's stable per-project user identifier — safe to use as the
/// canonical local key. Email/displayName depend on which provider the user
/// linked (email/password, Google, or none for anonymous).
struct UserSession: Sendable, Equatable {
    let uid: String
    let displayName: String?
    let email: String?
    let isAnonymous: Bool
    let signedInAt: Date

    /// Best-effort label for showing in the UI.
    var displayLabel: String {
        if let displayName, !displayName.isEmpty { return displayName }
        if let email, !email.isEmpty { return email }
        return isAnonymous ? "訪客" : "Ratiocinator 使用者"
    }
}
