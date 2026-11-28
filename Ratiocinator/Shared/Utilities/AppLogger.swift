import Foundation
import OSLog

enum AppLogger {
    static let app      = Logger(subsystem: "com.ratiocinator.app", category: "App")
    static let database = Logger(subsystem: "com.ratiocinator.app", category: "Database")
    static let security = Logger(subsystem: "com.ratiocinator.app", category: "Security")
    static let ui       = Logger(subsystem: "com.ratiocinator.app", category: "UI")
}
