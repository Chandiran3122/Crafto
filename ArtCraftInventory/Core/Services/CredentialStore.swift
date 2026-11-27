import Foundation
import CryptoKit
import Security

struct UserAccount: Codable, Equatable, Identifiable {
    let id: UUID
    var fullName: String
    var username: String
    var email: String
    var studioName: String
    var role: String
    let createdAt: Date

    var initials: String {
        let words = fullName.split(separator: " ").prefix(2)
        let letters = words.compactMap { $0.first }
        if letters.isEmpty {
            return String(username.prefix(2)).uppercased()
        }
        return String(letters).uppercased()
    }
}

enum CredentialStoreError: LocalizedError {
    case usernameAlreadyExists
    case accountNotFound

    var errorDescription: String? {
        switch self {
        case .usernameAlreadyExists:
            return "An account with this username already exists."
        case .accountNotFound:
            return "No matching account was found."
        }
    }
}

protocol CredentialStoring {
    var hasCredentials: Bool { get }
    var storedUsername: String? { get }
    var activeAccount: UserAccount? { get }
    var allAccounts: [UserAccount] { get }

    func register(username: String, password: String) throws
    func registerAccount(
        fullName: String,
        email: String,
        studioName: String,
        role: String,
        username: String,
        password: String
    ) throws -> UserAccount
    func verify(username: String, password: String) -> Bool
    func authenticate(identifier: String, password: String) -> UserAccount?
    func setActiveAccount(username: String?)
    func updateProfile(
        for username: String,
        fullName: String,
        email: String,
        studioName: String,
        role: String
    ) throws -> UserAccount
    func changePassword(for username: String, currentPassword: String, newPassword: String) throws -> Bool
    func deleteAccount(username: String) throws
}

/// Keychain-backed local account & credential store using salted, stretched SHA-256 hashes.
final class CredentialStore: CredentialStoring {
    private struct StoredCredentialRecord: Codable {
        var account: UserAccount
        var salt: Data
        var hash: Data
    }

    private struct LegacyStoredCredential: Codable {
        let username: String
        let salt: Data
        let hash: Data
    }

    private let storage: SecureStoring
    private let accountsKey = "craftstock.accounts.v2"
    private let activeUsernameKey = "craftstock.active.username"
    private let legacyKey = "local.fallback.credential"
    private static let stretchingRounds = 10_000

    init(storage: SecureStoring = KeychainService()) {
        self.storage = storage
        migrateLegacyIfNeeded()
    }

    var hasCredentials: Bool {
        !loadRecords().isEmpty
    }

    var storedUsername: String? {
        activeAccount?.username ?? loadRecords().first?.account.username
    }

    var activeAccount: UserAccount? {
        let records = loadRecords()
        if let activeName = loadActiveUsername(),
           let match = records.first(where: { $0.account.username.caseInsensitiveCompare(activeName) == .orderedSame }) {
            return match.account
        }
        return records.first?.account
    }

    var allAccounts: [UserAccount] {
        loadRecords().map(\.account)
    }

    func register(username: String, password: String) throws {
        _ = try registerAccount(
            fullName: username.trimmed,
            email: "\(username.trimmed.lowercased())@craftstock.local",
            studioName: "CraftStock Studio",
            role: "Studio Owner",
            username: username,
            password: password
        )
    }

    func registerAccount(
        fullName: String,
        email: String,
        studioName: String,
        role: String,
        username: String,
        password: String
    ) throws -> UserAccount {
        var records = loadRecords()
        let cleanUsername = username.trimmed
        if records.contains(where: { $0.account.username.caseInsensitiveCompare(cleanUsername) == .orderedSame }) {
            throw CredentialStoreError.usernameAlreadyExists
        }

        let cleanStudio = studioName.trimmed.isEmpty ? "CraftStock Studio" : studioName.trimmed
        let cleanRole = role.trimmed.isEmpty ? "Studio Owner" : role.trimmed
        let account = UserAccount(
            id: UUID(),
            fullName: fullName.trimmed,
            username: cleanUsername,
            email: email.trimmed.lowercased(),
            studioName: cleanStudio,
            role: cleanRole,
            createdAt: Date()
        )
        let salt = Self.makeSalt()
        let record = StoredCredentialRecord(
            account: account,
            salt: salt,
            hash: Self.hash(password: password, salt: salt)
        )
        records.append(record)
        try saveRecords(records)
        saveActiveUsername(account.username)
        return account
    }

    func verify(username: String, password: String) -> Bool {
        authenticate(identifier: username, password: password) != nil
    }

    func authenticate(identifier: String, password: String) -> UserAccount? {
        let clean = identifier.trimmed
        guard !clean.isEmpty else { return nil }
        let records = loadRecords()
        guard let record = records.first(where: {
            $0.account.username.caseInsensitiveCompare(clean) == .orderedSame ||
            $0.account.email.caseInsensitiveCompare(clean) == .orderedSame
        }) else {
            return nil
        }
        let candidate = Self.hash(password: password, salt: record.salt)
        guard candidate == record.hash else { return nil }
        saveActiveUsername(record.account.username)
        return record.account
    }

    func setActiveAccount(username: String?) {
        saveActiveUsername(username)
    }

    func updateProfile(
        for username: String,
        fullName: String,
        email: String,
        studioName: String,
        role: String
    ) throws -> UserAccount {
        var records = loadRecords()
        guard let index = records.firstIndex(where: {
            $0.account.username.caseInsensitiveCompare(username) == .orderedSame
        }) else {
            throw CredentialStoreError.accountNotFound
        }
        records[index].account.fullName = fullName.trimmed
        records[index].account.email = email.trimmed.lowercased()
        records[index].account.studioName = studioName.trimmed.isEmpty ? "CraftStock Studio" : studioName.trimmed
        records[index].account.role = role.trimmed.isEmpty ? "Studio Owner" : role.trimmed
        try saveRecords(records)
        return records[index].account
    }

    func changePassword(for username: String, currentPassword: String, newPassword: String) throws -> Bool {
        var records = loadRecords()
        guard let index = records.firstIndex(where: {
            $0.account.username.caseInsensitiveCompare(username) == .orderedSame
        }) else {
            throw CredentialStoreError.accountNotFound
        }
        let currentHash = Self.hash(password: currentPassword, salt: records[index].salt)
        guard currentHash == records[index].hash else {
            return false
        }
        let newSalt = Self.makeSalt()
        records[index].salt = newSalt
        records[index].hash = Self.hash(password: newPassword, salt: newSalt)
        try saveRecords(records)
        return true
    }

    func deleteAccount(username: String) throws {
        var records = loadRecords()
        records.removeAll { $0.account.username.caseInsensitiveCompare(username) == .orderedSame }
        try saveRecords(records)
        if let active = loadActiveUsername(),
           active.caseInsensitiveCompare(username) == .orderedSame {
            saveActiveUsername(records.first?.account.username)
        }
    }

    // MARK: - Helpers

    private func loadRecords() -> [StoredCredentialRecord] {
        guard let data = try? storage.read(key: accountsKey) else { return [] }
        return (try? JSONDecoder().decode([StoredCredentialRecord].self, from: data)) ?? []
    }

    private func saveRecords(_ records: [StoredCredentialRecord]) throws {
        let data = try JSONEncoder().encode(records)
        try storage.write(data, key: accountsKey)
    }

    private func loadActiveUsername() -> String? {
        guard let data = try? storage.read(key: activeUsernameKey) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func saveActiveUsername(_ username: String?) {
        if let username, let data = username.data(using: .utf8) {
            try? storage.write(data, key: activeUsernameKey)
        } else {
            try? storage.delete(key: activeUsernameKey)
        }
    }

    private func migrateLegacyIfNeeded() {
        guard loadRecords().isEmpty,
              let legacyData = try? storage.read(key: legacyKey),
              let legacy = try? JSONDecoder().decode(LegacyStoredCredential.self, from: legacyData) else {
            return
        }
        let account = UserAccount(
            id: UUID(),
            fullName: legacy.username,
            username: legacy.username,
            email: "\(legacy.username.lowercased())@craftstock.local",
            studioName: "CraftStock Studio",
            role: "Studio Owner",
            createdAt: Date()
        )
        let migrated = StoredCredentialRecord(account: account, salt: legacy.salt, hash: legacy.hash)
        if (try? saveRecords([migrated])) != nil {
            saveActiveUsername(account.username)
            try? storage.delete(key: legacyKey)
        }
    }

    private static func makeSalt() -> Data {
        var bytes = [UInt8](repeating: 0, count: 16)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            bytes = (0..<16).map { _ in UInt8.random(in: 0...255) }
        }
        return Data(bytes)
    }

    private static func hash(password: String, salt: Data) -> Data {
        var digest = Data(SHA256.hash(data: salt + Data(password.utf8)))
        for _ in 1..<stretchingRounds {
            digest = Data(SHA256.hash(data: digest + salt))
        }
        return digest
    }
}
