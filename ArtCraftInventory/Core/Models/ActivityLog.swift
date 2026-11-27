import Foundation

/// Security & administrative audit record stored in `activityLogs/{activityId}`.
struct ActivityLog: Identifiable, Codable, Equatable, Hashable, Sendable {
    let activityId: String
    let performedBy: String
    let performedByEmail: String?
    let action: String
    let affectedUserId: String?
    let affectedRecordId: String?
    let details: String?
    let timestamp: Date

    var id: String { activityId }

    init(
        activityId: String = UUID().uuidString,
        performedBy: String,
        performedByEmail: String? = nil,
        action: String,
        affectedUserId: String? = nil,
        affectedRecordId: String? = nil,
        details: String? = nil,
        timestamp: Date = Date()
    ) {
        self.activityId = activityId
        self.performedBy = performedBy
        self.performedByEmail = performedByEmail
        self.action = action
        self.affectedUserId = affectedUserId
        self.affectedRecordId = affectedRecordId
        self.details = details
        self.timestamp = timestamp
    }
}
