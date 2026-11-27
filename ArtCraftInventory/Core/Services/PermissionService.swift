import Foundation

enum PermissionError: LocalizedError, Equatable {
    case unauthenticated
    case accountInactive
    case adminRequired
    case ownershipRequired
    case cannotModifySelfStatus
    case cannotDeleteSelf
    case clientRoleModificationForbidden

    var errorDescription: String? {
        switch self {
        case .unauthenticated:
            return "You must be signed in to perform this action."
        case .accountInactive:
            return "Your account is currently deactivated. Contact an administrator."
        case .adminRequired:
            return "Administrator privileges are required to access this area."
        case .ownershipRequired:
            return "You do not have permission to access or modify another user's supply record."
        case .cannotModifySelfStatus:
            return "Administrators cannot deactivate their own account."
        case .cannotDeleteSelf:
            return "Administrators cannot delete their own account from the app."
        case .clientRoleModificationForbidden:
            return "User roles can only be assigned or modified by a trusted backend administrator."
        }
    }
}

/// Centralized RBAC permission validator used across coordinators, ViewModels, and services.
struct PermissionService: Sendable {
    func canAccessAdminDashboard(for user: AppUser?) -> Bool {
        guard let user else { return false }
        return user.isAdmin
    }

    func canManageUsers(for user: AppUser?) -> Bool {
        canAccessAdminDashboard(for: user)
    }

    func canToggleAccountStatus(targetUser: AppUser, actor: AppUser?) -> Bool {
        guard let actor, actor.isAdmin else { return false }
        return targetUser.uid != actor.uid
    }

    func canDeleteUserAccount(targetUser: AppUser, actor: AppUser?) -> Bool {
        guard let actor, actor.isAdmin else { return false }
        return targetUser.uid != actor.uid
    }

    func canViewAllInventories(for user: AppUser?) -> Bool {
        canAccessAdminDashboard(for: user)
    }

    func canViewActivityLogs(for user: AppUser?) -> Bool {
        canAccessAdminDashboard(for: user)
    }

    func canViewSupply(_ supply: Supply, user: AppUser?) -> Bool {
        guard let user, user.isActive else { return false }
        if user.role == .admin { return true }
        return !supply.ownerUserId.isEmpty && supply.ownerUserId == user.uid
    }

    func canCreateSupply(ownerUserId: String, user: AppUser?) -> Bool {
        guard let user, user.isActive else { return false }
        if user.role == .admin { return !ownerUserId.isEmpty }
        return ownerUserId == user.uid
    }

    func canEditSupply(_ supply: Supply, user: AppUser?) -> Bool {
        guard let user, user.isActive else { return false }
        if user.role == .admin { return true }
        return !supply.ownerUserId.isEmpty && supply.ownerUserId == user.uid
    }

    func canDeleteSupply(_ supply: Supply, user: AppUser?) -> Bool {
        canEditSupply(supply, user: user)
    }

    func requireActiveUser(_ user: AppUser?) throws -> AppUser {
        guard let user else { throw PermissionError.unauthenticated }
        guard user.isActive else { throw PermissionError.accountInactive }
        return user
    }

    func requireAdmin(_ user: AppUser?) throws -> AppUser {
        let active = try requireActiveUser(user)
        guard active.role == .admin else { throw PermissionError.adminRequired }
        return active
    }

    func requireSupplyWriteAccess(_ supply: Supply, user: AppUser?) throws {
        let active = try requireActiveUser(user)
        guard canEditSupply(supply, user: active) else {
            throw PermissionError.ownershipRequired
        }
    }
}
