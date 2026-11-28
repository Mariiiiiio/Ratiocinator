import Foundation
import OSLog

enum AppLogger {
    static let app      = Logger(subsystem: "com.countin.app", category: "App")
    static let database = Logger(subsystem: "com.countin.app", category: "Database")
    static let security = Logger(subsystem: "com.countin.app", category: "Security")
    static let ui       = Logger(subsystem: "com.countin.app", category: "UI")
}
