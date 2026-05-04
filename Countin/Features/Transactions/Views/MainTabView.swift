import SwiftUI

struct MainTabView: View {
    @Environment(AppState.self) private var appState
    @State private var syncPublisher = SyncStatusPublisher.shared

    var body: some View {
        @Bindable var state = appState

        TabView(selection: $state.selectedTab) {
            DashboardView()
                .tabItem {
                    Label("總覽", systemImage: "chart.pie.fill")
                }
                .tag(AppState.Tab.dashboard)

            NavigationStack {
                TransactionListView()
            }
            .tabItem {
                Label("交易", systemImage: "list.bullet.rectangle")
            }
            .tag(AppState.Tab.transactions)

            ReviewQueueView()
                .tabItem {
                    Label("待確認", systemImage: "tray.and.arrow.down.fill")
                }
                .badge(syncPublisher.pendingReviewCount > 0 ? syncPublisher.pendingReviewCount : 0)
                .tag(AppState.Tab.reviewQueue)

            SettingsView()
                .tabItem {
                    Label("設定", systemImage: "gear")
                }
                .tag(AppState.Tab.settings)
        }
        .onChange(of: appState.selectedTab) { _, newTab in
            AppLogger.ui.debug("Tab changed to \(newTab.rawValue)")
        }
    }
}
