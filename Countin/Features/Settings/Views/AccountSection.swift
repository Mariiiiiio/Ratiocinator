import SwiftUI

/// Settings sub-section showing the signed-in user, sync state, and last sync time.
/// Tap routes to the full `AccountView`.
struct AccountSection: View {
    @State private var auth = AuthCoordinator.shared
    @State private var sync = SyncStatusPublisher.shared

    var body: some View {
        Section("帳號") {
            NavigationLink {
                AccountView()
            } label: {
                HStack(spacing: DesignTokens.Spacing.md) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.title2)
                        .foregroundStyle(DesignTokens.Color.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName)
                            .font(.subheadline.weight(.medium))
                        Text(syncSubtitle)
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                }
                .padding(.vertical, DesignTokens.Spacing.xs)
            }

            if sync.pendingChangeCount > 0 {
                LabeledContent("待同步") {
                    Text("\(sync.pendingChangeCount) 筆")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.warning)
                }
            }
        }
    }

    private var displayName: String {
        if case .signedIn(let user) = auth.session { return user.displayName }
        return "未登入"
    }

    private var syncSubtitle: String {
        switch sync.state {
        case .syncing:
            return "同步中…"
        case .error(let msg):
            return "同步失敗：\(msg)"
        case .idle:
            if let date = sync.lastSyncDate {
                return "最後同步 \(date.relativeString)"
            }
            return "尚未同步"
        }
    }
}
