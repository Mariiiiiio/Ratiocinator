import Foundation

/// Identity of the currently signed-in user, derived from Sign in with Apple.
///
/// Apple's `userIdentifier` is stable per-Apple-ID-per-developer-team and survives
/// app reinstalls — using it as the canonical user key is safe.
///
/// Name and email are only provided on the *first* successful sign-in; subsequent
/// sign-ins return the userIdentifier alone. We persist the first-issue values in
/// Keychain so the AccountView always has something to display.
struct UserSession: Sendable, Equatable {
    /// Apple user identifier (e.g. "001234.abc...xyz.0123"). Stable across reinstalls.
    let id: String
    /// Optional full name from Sign in with Apple. Only present on first sign-in.
    let name: String?
    /// Optional email from Sign in with Apple. May be a relay address.
    let email: String?
    /// When the local sign-in occurred.
    let signedInAt: Date

    var displayName: String {
        if let name, !name.isEmpty { return name }
        if let email, !email.isEmpty { return email }
        return "Apple ID 使用者"
    }
}
