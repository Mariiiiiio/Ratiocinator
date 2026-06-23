import Foundation
import Observation

@Observable
final class AppState {
    var selectedTab: Tab = .dashboard
    var selectedModule: Module = .accounting

    enum Tab: Int {
        case dashboard = 0
        case transactions = 1
        case analytics = 2
        case settings = 3
    }

    /// Top-level Binance-style split: daily accounting vs. investment/finance.
    enum Module {
        case accounting   // 記帳
        case finance      // 理財
    }
}
