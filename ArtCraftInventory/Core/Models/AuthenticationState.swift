import Foundation

/// Authoritative session state evaluated by `SessionManager` on launch and auth transitions.
enum AuthenticationState: Equatable, Sendable {
    case loading
    case unauthenticated
    case emailVerificationRequired(email: String, uid: String)
    case accountDisabled(email: String)
    case authenticated(AppUser)

    var currentUser: AppUser? {
        if case .authenticated(let user) = self {
            return user
        }
        return nil
    }

    var isAuthenticated: Bool {
        currentUser != nil
    }

    var role: UserRole? {
        currentUser?.role
    }
}
