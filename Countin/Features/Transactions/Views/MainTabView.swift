import SwiftUI

struct MainTabView: View {
    @Environment(AppState.self) private var appState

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

            AnalyticsView()
                .tabItem {
                    Label("分析", systemImage: "chart.bar.xaxis")
                }
                .tag(AppState.Tab.analytics)

            SettingsView()
                .tabItem {
                    Label("設定", systemImage: "gear")
                }
                .tag(AppState.Tab.settings)
        }
    }
}
