import Foundation

/// Strict RBAC roles enforced by backend custom claims, Firestore rules, and SessionManager.
enum UserRole: String, Codable, CaseIterable, Identifiable, Sendable {
    case admin = "admin"
    case user = "user"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .admin:
            return "Admin"
        case .user:
            return "Independent User"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch raw {
        case "admin":
            self = .admin
        case "user":
            self = .user
        default:
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported UserRole value: \(raw)"
            )
        }
    }
}
