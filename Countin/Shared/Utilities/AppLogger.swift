import Foundation
import OSLog

enum AppLogger {
    static let database = Logger(subsystem: "com.countin.app", category: "Database")
    static let sync     = Logger(subsystem: "com.countin.app", category: "Sync")
    static let parser   = Logger(subsystem: "com.countin.app", category: "Parser")
    static let auth     = Logger(subsystem: "com.countin.app", category: "Auth")
    static let security = Logger(subsystem: "com.countin.app", category: "Security")
    static let ui       = Logger(subsystem: "com.countin.app", category: "UI")
}
