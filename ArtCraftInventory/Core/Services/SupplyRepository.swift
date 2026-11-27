import Foundation

/// Abstraction over where supplies are persisted. Swap implementations
/// (file, SwiftData, CloudKit, REST) without touching view models.
protocol SupplyRepository {
    func load() throws -> [Supply]
    func save(_ supplies: [Supply]) throws
}

/// Volatile repository for SwiftUI previews and unit tests.
final class InMemorySupplyRepository: SupplyRepository {
    private var storage: [Supply]

    init(supplies: [Supply] = []) {
        self.storage = supplies
    }

    func load() throws -> [Supply] { storage }

    func save(_ supplies: [Supply]) throws { storage = supplies }
}
