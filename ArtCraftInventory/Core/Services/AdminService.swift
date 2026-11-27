import Foundation
import FirebaseCore
import FirebaseFirestore

@MainActor
protocol AdminServicing: AnyObject {
    func fetchAllSupplies(actor: AppUser) async throws -> [Supply]
    func updateSupply(_ supply: Supply, actor: AppUser) async throws
    func deleteSupply(_ supply: Supply, actor: AppUser) async throws
    func fetchActivityLogs(actor: AppUser, limit: Int) async throws -> [ActivityLog]
    func logActivity(_ log: ActivityLog) async
}

@MainActor
final class AdminService: AdminServicing {
    private let permissionService: PermissionService

    init(permissionService: PermissionService = PermissionService()) {
        self.permissionService = permissionService
    }

    private var db: Firestore { Firestore.firestore() }

    func fetchAllSupplies(actor: AppUser) async throws -> [Supply] {
        _ = try permissionService.requireAdmin(actor)
        guard FirebaseApp.app() != nil else { return [] }

        let snapshot = try await db.collection("supplies")
            .order(by: "updatedAt", descending: true)
            .getDocuments()

        return snapshot.documents.compactMap { doc in
            FirestoreSupplyMapper.decode(documentID: doc.documentID, data: doc.data())
        }
    }

    func updateSupply(_ supply: Supply, actor: AppUser) async throws {
        _ = try permissionService.requireAdmin(actor)
        guard FirebaseApp.app() != nil else { return }

        var updated = supply
        updated.updatedAt = Date()
        let payload = FirestoreSupplyMapper.encode(updated)
        try await db.collection("supplies").document(updated.supplyId).setData(payload, merge: true)

        await logActivity(
            ActivityLog(
                performedBy: actor.uid,
                performedByEmail: actor.email,
                action: "Admin updated inventory item",
                affectedUserId: updated.ownerUserId,
                affectedRecordId: updated.supplyId,
                details: "\(updated.name) (Qty: \(updated.quantity))"
            )
        )
    }

    func deleteSupply(_ supply: Supply, actor: AppUser) async throws {
        _ = try permissionService.requireAdmin(actor)
        guard FirebaseApp.app() != nil else { return }

        try await db.collection("supplies").document(supply.supplyId).delete()

        await logActivity(
            ActivityLog(
                performedBy: actor.uid,
                performedByEmail: actor.email,
                action: "Admin deleted inventory item",
                affectedUserId: supply.ownerUserId,
                affectedRecordId: supply.supplyId,
                details: supply.name
            )
        )
    }

    func fetchActivityLogs(actor: AppUser, limit: Int = 100) async throws -> [ActivityLog] {
        _ = try permissionService.requireAdmin(actor)
        guard FirebaseApp.app() != nil else { return [] }

        let snapshot = try await db.collection("activityLogs")
            .order(by: "timestamp", descending: true)
            .limit(to: limit)
            .getDocuments()

        return snapshot.documents.compactMap { doc in
            let data = doc.data()
            guard let performedBy = data["performedBy"] as? String,
                  let action = data["action"] as? String else {
                return nil
            }
            let timestamp = (data["timestamp"] as? Timestamp)?.dateValue() ?? Date()
            return ActivityLog(
                activityId: data["activityId"] as? String ?? doc.documentID,
                performedBy: performedBy,
                performedByEmail: data["performedByEmail"] as? String,
                action: action,
                affectedUserId: data["affectedUserId"] as? String,
                affectedRecordId: data["affectedRecordId"] as? String,
                details: data["details"] as? String,
                timestamp: timestamp
            )
        }
    }

    func logActivity(_ log: ActivityLog) async {
        guard FirebaseApp.app() != nil else { return }

        var payload: [String: Any] = [
            "activityId": log.activityId,
            "performedBy": log.performedBy,
            "action": log.action,
            "timestamp": FieldValue.serverTimestamp()
        ]
        if let performedByEmail = log.performedByEmail {
            payload["performedByEmail"] = performedByEmail
        }
        if let affectedUserId = log.affectedUserId {
            payload["affectedUserId"] = affectedUserId
        }
        if let affectedRecordId = log.affectedRecordId {
            payload["affectedRecordId"] = affectedRecordId
        }
        if let details = log.details {
            payload["details"] = details
        }

        try? await db.collection("activityLogs").document(log.activityId).setData(payload)
    }
}
