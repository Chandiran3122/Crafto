import Foundation
import Combine

enum AdminTab: String, CaseIterable, Identifiable {
    case dashboard
    case users
    case inventory
    case logs
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .users: return "Users"
        case .inventory: return "Inventory"
        case .logs: return "Logs"
        case .profile: return "Profile"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "shield.checkered"
        case .users: return "person.2.fill"
        case .inventory: return "shippingbox.fill"
        case .logs: return "list.bullet.rectangle"
        case .profile: return "person.crop.circle.fill"
        }
    }
}

/// Centralized navigation coordinator that strictly binds routes to verified `AuthenticationState` and `UserRole`.
@MainActor
final class AppCoordinator: ObservableObject {
    enum RootRoute: Equatable {
        case loading
        case authentication
        case emailVerification(email: String)
        case accountDisabled(email: String)
        case userFlow(AppUser)
        case adminFlow(AppUser)
    }

    @Published private(set) var rootRoute: RootRoute = .loading
    @Published var selectedUserTab: AppTab = .home
    @Published var selectedAdminTab: AdminTab = .dashboard
    @Published var accessDeniedAlertMessage: String?

    private let sessionManager: SessionManager
    private let permissionService: PermissionService
    private var cancellables = Set<AnyCancellable>()

    init(
        sessionManager: SessionManager,
        permissionService: PermissionService = PermissionService()
    ) {
        self.sessionManager = sessionManager
        self.permissionService = permissionService

        sessionManager.$authState
            .sink { [weak self] state in
                self?.syncRoute(with: state)
            }
            .store(in: &cancellables)

        syncRoute(with: sessionManager.authState)
    }

    func syncRoute(with state: AuthenticationState) {
        switch state {
        case .loading:
            rootRoute = .loading
        case .unauthenticated:
            selectedUserTab = .home
            selectedAdminTab = .dashboard
            rootRoute = .authentication
        case .emailVerificationRequired(let email, _):
            rootRoute = .emailVerification(email: email)
        case .accountDisabled(let email):
            rootRoute = .accountDisabled(email: email)
        case .authenticated(let user):
            guard user.isActive else {
                rootRoute = .accountDisabled(email: user.email)
                return
            }
            switch user.role {
            case .admin:
                if permissionService.canAccessAdminDashboard(for: user) {
                    rootRoute = .adminFlow(user)
                } else {
                    rootRoute = .accountDisabled(email: user.email)
                }
            case .user:
                rootRoute = .userFlow(user)
            }
        }
    }

    /// Role-guarded Admin navigation; denies any non-admin user from entering Admin destinations.
    @discardableResult
    func navigateToAdminTab(_ tab: AdminTab) -> Bool {
        guard permissionService.canAccessAdminDashboard(for: sessionManager.currentUser) else {
            accessDeniedAlertMessage = PermissionError.adminRequired.localizedDescription
            return false
        }
        selectedAdminTab = tab
        return true
    }

    @discardableResult
    func navigateToUserTab(_ tab: AppTab) -> Bool {
        guard let user = sessionManager.currentUser, user.isActive else {
            accessDeniedAlertMessage = PermissionError.unauthenticated.localizedDescription
            return false
        }
        selectedUserTab = tab
        return true
    }
}
