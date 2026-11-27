import Foundation

/// Persists supplies as JSON inside Application Support with file protection.
final class FileSupplyRepository: SupplyRepository {
    private let fileURL: URL
    private let fileManager: FileManager

    init(fileName: String = "supplies.json", fileManager: FileManager = .default) {
        let directory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.fileURL = directory.appendingPathComponent(fileName)
        self.fileManager = fileManager
    }

    func load() throws -> [Supply] {
        guard fileManager.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Supply].self, from: data)
    }

    func save(_ supplies: [Supply]) throws {
        let directory = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(supplies)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}
