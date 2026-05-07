import SwiftUI

/// Settings sub-section showing the signed-in user, sync state, and last sync time.
/// Tap routes to the full `AccountView`.
struct AccountSection: View {
    @Environment(\.locale) private var locale

    @State private var auth = AuthCoordinator.shared
    @State private var sync = SyncStatusPublisher.shared
    @State private var iCloudStatusText = "檢查中…"
    @State private var isCheckingICloud = false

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
                    Text(CountinL10n.itemCount(sync.pendingChangeCount, singular: "item", plural: "items", zhUnit: "筆", locale: locale))
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.warning)
                }
            }

            LabeledContent("iCloud") {
                Text(iCloudStatusText)
                    .font(.caption)
                    .foregroundStyle(iCloudStatusColor)
            }

            Button {
                Task { await syncNow() }
            } label: {
                Label(LocalizedStringKey(sync.state.isSyncing ? "同步中…" : "立即同步"), systemImage: "arrow.triangle.2.circlepath")
            }
            .disabled(sync.state.isSyncing)
        }
        .task { await refreshICloudStatus() }
    }

    private var displayName: String {
        if case .signedIn(let user) = auth.session { return user.displayName }
        return locale.countinUsesEnglish ? "Signed Out" : "未登入"
    }

    private var syncSubtitle: String {
        switch sync.state {
        case .syncing:
            return locale.countinUsesEnglish ? "Syncing..." : "同步中…"
        case .error(let msg):
            return locale.countinUsesEnglish ? "Sync failed: \(msg)" : "同步失敗：\(msg)"
        case .idle:
            if let date = sync.lastSyncDate {
                return locale.countinUsesEnglish
                    ? "Last synced \(date.relativeString(locale: locale))"
                    : "最後同步 \(date.relativeString(locale: locale))"
            }
            return locale.countinUsesEnglish ? "Not synced yet" : "尚未同步"
        }
    }

    private var iCloudStatusColor: Color {
        if iCloudStatusText == "iCloud 可用" { return DesignTokens.Color.income }
        if iCloudStatusText.contains("未登入") || iCloudStatusText.contains("失敗") {
            return DesignTokens.Color.warning
        }
        return DesignTokens.Color.textSecondary
    }

    private func refreshICloudStatus() async {
        guard !isCheckingICloud else { return }
        isCheckingICloud = true
        defer { isCheckingICloud = false }
        iCloudStatusText = await CloudKitSyncEngine.shared.iCloudAccountStatusText()
    }

    private func syncNow() async {
        await refreshICloudStatus()
        await CloudKitSyncEngine.shared.bootstrap()
    }
}
