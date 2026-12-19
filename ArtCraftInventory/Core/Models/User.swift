import Foundation

/// Authenticated application user profile backed by `users/{uid}` in Cloud Firestore.
/// Named `AppUser` to avoid symbol collision with `FirebaseAuth.User`.
struct AppUser: Identifiable, Codable, Equatable, Hashable, Sendable {
    let uid: String
    var fullName: String
    var email: String
    let role: UserRole
    var accountStatus: AccountStatus
    let createdAt: Date
    var studioName: String
    var profileImageData: Data?

    var id: String { uid }

    var isActive: Bool {
        accountStatus == .active
    }

    var isAdmin: Bool {
        role == .admin && isActive
    }

    var initials: String {
        let parts = fullName.split(separator: " ").prefix(2)
        let chars = parts.compactMap { $0.first }
        return chars.isEmpty ? "U" : String(chars).uppercased()
    }

    init(
        uid: String,
        fullName: String,
        email: String,
        role: UserRole,
        accountStatus: AccountStatus,
        createdAt: Date = Date(),
        studioName: String = "",
        profileImageData: Data? = nil
    ) {
        self.uid = uid
        self.fullName = fullName
        self.email = email
        self.role = role
        self.accountStatus = accountStatus
        self.createdAt = createdAt
        self.studioName = studioName
        self.profileImageData = profileImageData
    }

    enum CodingKeys: String, CodingKey {
        case uid
        case fullName
        case email
        case role
        case accountStatus
        case createdAt
        case studioName
        case profileImageData
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        uid = try container.decode(String.self, forKey: .uid)
        fullName = try container.decode(String.self, forKey: .fullName)
        email = try container.decode(String.self, forKey: .email)
        role = try container.decode(UserRole.self, forKey: .role)
        accountStatus = try container.decode(AccountStatus.self, forKey: .accountStatus)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        studioName = try container.decodeIfPresent(String.self, forKey: .studioName) ?? ""
        profileImageData = try container.decodeIfPresent(Data.self, forKey: .profileImageData)
    }
}
