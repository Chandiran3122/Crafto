import Foundation

/// Lifecycle status of a registered account, enforced by Firestore and SessionManager.
enum AccountStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case active = "active"
    case inactive = "inactive"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .active:
            return "Active"
        case .inactive:
            return "Inactive"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch raw {
        case "active":
            self = .active
        case "inactive", "disabled", "suspended":
            self = .inactive
        default:
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported AccountStatus value: \(raw)"
            )
        }
    }
}
