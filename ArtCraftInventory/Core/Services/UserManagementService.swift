import Foundation
import FirebaseCore
import FirebaseFirestore
import FirebaseFunctions

enum UserManagementError: LocalizedError {
    case firebaseNotConfigured
    case profileNotFound
    case malformedProfile
    case backendFunctionFailed(String)

    var errorDescription: String? {
        switch self {
        case .firebaseNotConfigured:
            return "Firebase is not configured."
        case .profileNotFound:
            return "User profile record was not found."
        case .malformedProfile:
            return "User profile data is incomplete or invalid."
        case .backendFunctionFailed(let message):
            return message
        }
    }
}

@MainActor
protocol UserManaging: AnyObject {
    func fetchUserProfile(uid: String, claimedRole: UserRole?) async throws -> AppUser
    func observeUserProfile(
        uid: String,
        claimedRole: UserRole?,
        onChange: @escaping @MainActor (Result<AppUser, Error>) -> Void
    ) -> AnyObject?
    func removeProfileObserver(_ handle: AnyObject?)
    func updateOwnProfile(uid: String, fullName: String, studioName: String) async throws
    func fetchAllUsers(actor: AppUser) async throws -> [AppUser]
    func setAccountStatus(targetUser: AppUser, status: AccountStatus, actor: AppUser) async throws
    func deleteUserAccount(targetUser: AppUser, actor: AppUser) async throws
}

@MainActor
final class UserManagementService: UserManaging {
    private let permissionService: PermissionService
    private let adminService: AdminServicing

    init(
        permissionService: PermissionService = PermissionService(),
        adminService: AdminServicing? = nil
    ) {
        self.permissionService = permissionService
        self.adminService = adminService ?? AdminService(permissionService: permissionService)
    }

    private var db: Firestore { Firestore.firestore() }

    func fetchUserProfile(uid: String, claimedRole: UserRole? = nil) async throws -> AppUser {
        guard FirebaseApp.app() != nil else { throw UserManagementError.firebaseNotConfigured }

        let snapshot = try await db.collection("users").document(uid).getDocument()
        guard snapshot.exists, let data = snapshot.data() else {
            throw UserManagementError.profileNotFound
        }
        return try Self.decodeUser(uid: uid, data: data, claimedRole: claimedRole)
    }

    func observeUserProfile(
        uid: String,
        claimedRole: UserRole?,
        onChange: @escaping @MainActor (Result<AppUser, Error>) -> Void
    ) -> AnyObject? {
        guard FirebaseApp.app() != nil else { return nil }

        return db.collection("users").document(uid).addSnapshotListener { snapshot, error in
            if let error {
                Task { @MainActor in onChange(.failure(error)) }
                return
            }
            guard let snapshot, snapshot.exists, let data = snapshot.data() else {
                Task { @MainActor in onChange(.failure(UserManagementError.profileNotFound)) }
                return
            }
            do {
                let user = try Self.decodeUser(uid: uid, data: data, claimedRole: claimedRole)
                Task { @MainActor in onChange(.success(user)) }
            } catch {
                Task { @MainActor in onChange(.failure(error)) }
            }
        }
    }

    func removeProfileObserver(_ handle: AnyObject?) {
        (handle as? ListenerRegistration)?.remove()
    }

    func updateOwnProfile(uid: String, fullName: String, studioName: String) async throws {
        guard FirebaseApp.app() != nil else { throw UserManagementError.firebaseNotConfigured }

        // Only allow editing permitted profile fields; never write role or accountStatus.
        try await db.collection("users").document(uid).updateData([
            "fullName": fullName.trimmed,
            "studioName": studioName.trimmed
        ])
    }

    func fetchAllUsers(actor: AppUser) async throws -> [AppUser] {
        _ = try permissionService.requireAdmin(actor)
        guard FirebaseApp.app() != nil else { throw UserManagementError.firebaseNotConfigured }

        let snapshot = try await db.collection("users")
            .order(by: "createdAt", descending: true)
            .getDocuments()

        return snapshot.documents.compactMap { doc in
            try? Self.decodeUser(uid: doc.documentID, data: doc.data(), claimedRole: nil)
        }
    }

    func setAccountStatus(targetUser: AppUser, status: AccountStatus, actor: AppUser) async throws {
        _ = try permissionService.requireAdmin(actor)
        guard permissionService.canToggleAccountStatus(targetUser: targetUser, actor: actor) else {
            throw PermissionError.cannotModifySelfStatus
        }
        guard FirebaseApp.app() != nil else { throw UserManagementError.firebaseNotConfigured }

        // Prefer trusted Cloud Function if deployed so Firebase Auth disabled flag is synced too.
        do {
            _ = try await Functions.functions().httpsCallable("setUserAccountStatus").call([
                "targetUid": targetUser.uid,
                "accountStatus": status.rawValue
            ])
        } catch {
            // Fallback to direct Admin Firestore update (enforced by Firestore rules)
            // when Cloud Functions are not yet deployed in development.
            try await db.collection("users").document(targetUser.uid).updateData([
                "accountStatus": status.rawValue,
                "updatedAt": FieldValue.serverTimestamp()
            ])
        }

        await adminService.logActivity(
            ActivityLog(
                performedBy: actor.uid,
                performedByEmail: actor.email,
                action: status == .active ? "Activated user account" : "Deactivated user account",
                affectedUserId: targetUser.uid,
                affectedRecordId: targetUser.uid,
                details: "Target: \(targetUser.email) -> \(status.rawValue)"
            )
        )
    }

    func deleteUserAccount(targetUser: AppUser, actor: AppUser) async throws {
        _ = try permissionService.requireAdmin(actor)
        guard permissionService.canDeleteUserAccount(targetUser: targetUser, actor: actor) else {
            throw PermissionError.cannotDeleteSelf
        }
        guard FirebaseApp.app() != nil else { throw UserManagementError.firebaseNotConfigured }

        do {
            // Deleting another user's Firebase Auth account requires the backend Admin SDK.
            _ = try await Functions.functions().httpsCallable("deleteUserAccount").call([
                "targetUid": targetUser.uid
            ])
        } catch {
            throw UserManagementError.backendFunctionFailed(
                "Secure user deletion requires the 'deleteUserAccount' Cloud Function to be deployed. (\(error.localizedDescription))"
            )
        }
    }

    static func decodeUser(uid: String, data: [String: Any], claimedRole: UserRole?) throws -> AppUser {
        guard let fullName = data["fullName"] as? String,
              let email = data["email"] as? String else {
            throw UserManagementError.malformedProfile
        }

        let firestoreRole: UserRole
        if let rawRole = data["role"] as? String, rawRole.lowercased() == "admin" {
            firestoreRole = .admin
        } else {
            firestoreRole = .user
        }

        // Authoritative role resolution: backend custom claim overrides if present.
        let resolvedRole = claimedRole ?? firestoreRole

        let status: AccountStatus
        if let rawStatus = data["accountStatus"] as? String,
           rawStatus.lowercased() == "inactive" || rawStatus.lowercased() == "disabled" {
            status = .inactive
        } else {
            status = .active
        }

        let createdAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? Date()
        let studioName = data["studioName"] as? String ?? ""

        return AppUser(
            uid: data["uid"] as? String ?? uid,
            fullName: fullName,
            email: email,
            role: resolvedRole,
            accountStatus: status,
            createdAt: createdAt,
            studioName: studioName
        )
    }
}
