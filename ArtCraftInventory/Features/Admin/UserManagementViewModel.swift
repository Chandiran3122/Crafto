import Foundation

@MainActor
final class UserManagementViewModel: ObservableObject {
    enum StatusFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case active = "Active"
        case inactive = "Inactive"

        var id: String { rawValue }
    }

    @Published private(set) var users: [AppUser] = []
    @Published var searchText = ""
    @Published var statusFilter: StatusFilter = .all
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published var actionNotice: String?

    private let sessionManager: SessionManager
    private let userService: UserManaging
    private let permissionService: PermissionService
    private var usersListenerHandle: AnyObject?

    init(
        sessionManager: SessionManager,
        userService: UserManaging? = nil,
        permissionService: PermissionService = PermissionService()
    ) {
        self.sessionManager = sessionManager
        self.userService = userService ?? sessionManager.userService
        self.permissionService = permissionService
    }

    deinit {
        let userService = self.userService
        let handle = usersListenerHandle
        Task { @MainActor in
            userService.removeAllUsersObserver(handle)
        }
    }

    var filteredUsers: [AppUser] {
        users.filter { user in
            let matchesStatus: Bool = switch statusFilter {
            case .all: true
            case .active: user.accountStatus == .active
            case .inactive: user.accountStatus == .inactive
            }
            guard matchesStatus else { return false }

            let query = searchText.trimmed
            guard !query.isEmpty else { return true }
            return user.fullName.localizedCaseInsensitiveContains(query)
                || user.email.localizedCaseInsensitiveContains(query)
                || user.role.displayName.localizedCaseInsensitiveContains(query)
        }
    }

    func canToggleStatus(for target: AppUser) -> Bool {
        permissionService.canToggleAccountStatus(targetUser: target, actor: sessionManager.currentUser)
    }

    func canDelete(for target: AppUser) -> Bool {
        permissionService.canDeleteUserAccount(targetUser: target, actor: sessionManager.currentUser)
    }

    func loadUsers() async {
        do {
            let actor = try permissionService.requireAdmin(sessionManager.currentUser)
            isLoading = true
            errorMessage = nil
            defer { isLoading = false }
            startObservingUsers(actor: actor)
            users = try await userService.fetchAllUsers(actor: actor)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startObservingUsers(actor: AppUser) {
        userService.removeAllUsersObserver(usersListenerHandle)
        usersListenerHandle = userService.observeAllUsers(actor: actor) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let liveUsers):
                self.users = liveUsers
            case .failure(let error):
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func toggleStatus(for user: AppUser) async {
        do {
            let actor = try permissionService.requireAdmin(sessionManager.currentUser)
            let nextStatus: AccountStatus = user.accountStatus == .active ? .inactive : .active
            try await userService.setAccountStatus(targetUser: user, status: nextStatus, actor: actor)
            if let index = users.firstIndex(where: { $0.uid == user.uid }) {
                users[index].accountStatus = nextStatus
            }
            actionNotice = "\(user.fullName) is now \(nextStatus.displayName)."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteUser(_ user: AppUser) async {
        do {
            let actor = try permissionService.requireAdmin(sessionManager.currentUser)
            try await userService.deleteUserAccount(targetUser: user, actor: actor)
            users.removeAll { $0.uid == user.uid }
            actionNotice = "Deleted account for \(user.email)."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
