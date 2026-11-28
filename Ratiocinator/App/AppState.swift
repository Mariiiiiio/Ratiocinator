import Foundation
import Observation

@Observable
final class AppState {
    var selectedTab: Tab = .dashboard
    var selectedModule: Module = .accounting
    /// Set by the ratiocinator://add deep link (widget tap) — MainTabView opens the
    /// add-expense sheet and clears it.
    var pendingQuickAdd = false

    enum Tab: Int {
        case dashboard = 0
        case transactions = 1
        case stressTest = 2
        case analytics = 3
        case settings = 4
    }

    /// Top-level Binance-style split: daily accounting vs. investment/finance.
    enum Module {
        case accounting   // 記帳
        case finance      // 理財
    }
}
