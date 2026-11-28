import SwiftUI

/// Settings sub-section showing the signed-in Firebase user. Tap routes to the
/// full `AccountView` for upgrade / sign-out actions.
struct AccountSection: View {
    @State private var auth = AuthCoordinator.shared

    var body: some View {
        Section("帳號") {
            NavigationLink {
                AccountView()
            } label: {
                HStack(spacing: DesignTokens.Spacing.md) {
                    Image(systemName: iconName)
                        .font(.title2)
                        .foregroundStyle(DesignTokens.Color.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(primary)
                            .font(.subheadline.weight(.medium))
                        Text(secondary)
                            .font(.caption)
                            .foregroundStyle(secondaryColor)
                    }
                }
                .padding(.vertical, DesignTokens.Spacing.xs)
            }
        }
    }

    private var iconName: String {
        if case .signedIn(let u) = auth.session {
            return u.isAnonymous ? "person.crop.circle.dashed" : "person.crop.circle.fill"
        }
        return "person.crop.circle.badge.exclamationmark"
    }

    private var primary: String {
        if case .signedIn(let u) = auth.session { return u.displayLabel }
        return "未登入"
    }

    private var secondary: String {
        if case .signedIn(let u) = auth.session {
            if u.isAnonymous { return "訪客 — 點此連結帳號保護資料" }
            return u.email ?? "Firebase 帳號"
        }
        return "點此登入"
    }

    private var secondaryColor: Color {
        if case .signedIn(let u) = auth.session, u.isAnonymous {
            return DesignTokens.Color.warning
        }
        return DesignTokens.Color.textSecondary
    }
}
