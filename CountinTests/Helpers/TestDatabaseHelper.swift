import Foundation
@testable import Countin

final class TestDatabaseHelper {
    static func makeInMemory() throws -> DatabaseManager {
        try DatabaseManager.makeInMemory()
    }
}
