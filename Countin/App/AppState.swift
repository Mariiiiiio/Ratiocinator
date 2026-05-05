import Foundation
import Observation

@Observable
final class AppState {
    var selectedTab: Tab = .dashboard

    enum Tab: Int {
        case dashboard = 0
        case transactions = 1
        case analytics = 2
        case settings = 3
    }
}
