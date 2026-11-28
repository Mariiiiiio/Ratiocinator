import Foundation
import GRDB

// MARK: - Base Repository Protocol

protocol Repository: Sendable {
    associatedtype Model: FetchableRecord & PersistableRecord & Identifiable & Sendable
        where Model.ID == String

    var db: DatabaseManager { get }

    func findAll() async throws -> [Model]
    func findById(_ id: String) async throws -> Model?
    func create(_ model: Model) async throws -> Model
    func update(_ model: Model) async throws -> Model
    func delete(_ id: String) async throws
}

// MARK: - Default Implementations

extension Repository {
    func findAll() async throws -> [Model] {
        try await db.read { db in
            try Model.fetchAll(db)
        }
    }

    func findById(_ id: String) async throws -> Model? {
        try await db.read { db in
            try Model.fetchOne(db, key: id)
        }
    }

    func create(_ model: Model) async throws -> Model {
        try await db.write { db in
            try model.insert(db)
            return model
        }
    }

    func update(_ model: Model) async throws -> Model {
        try await db.write { db in
            try model.update(db)
            return model
        }
    }

    func delete(_ id: String) async throws {
        try await db.write { db in
            _ = try Model.deleteOne(db, key: id)
        }
    }
}
