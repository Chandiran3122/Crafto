import Foundation

@MainActor
final class AdminDashboardViewModel: ObservableObject {
    @Published private(set) var users: [AppUser] = []
    @Published private(set) var allSupplies: [Supply] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let sessionManager: SessionManager
    private let userService: UserManaging
    private let adminService: AdminServicing
    private let permissionService: PermissionService
    private var usersListenerHandle: AnyObject?

    init(
        sessionManager: SessionManager,
        userService: UserManaging? = nil,
        adminService: AdminServicing? = nil,
        permissionService: PermissionService = PermissionService()
    ) {
        self.sessionManager = sessionManager
        self.userService = userService ?? sessionManager.userService
        self.adminService = adminService ?? AdminService(permissionService: permissionService)
        self.permissionService = permissionService
    }

    deinit {
        let userService = self.userService
        let handle = usersListenerHandle
        Task { @MainActor in
            userService.removeAllUsersObserver(handle)
        }
    }

    func resolvedProfileImageData(for user: AppUser) -> Data? {
        if user.uid == sessionManager.currentUser?.uid {
            return sessionManager.currentUser?.profileImageData
        }
        return user.profileImageData
    }

    var totalUsersCount: Int { users.count }
    var activeUsersCount: Int { users.filter { $0.accountStatus == .active }.count }
    var inactiveUsersCount: Int { users.filter { $0.accountStatus == .inactive }.count }
    var totalSuppliesCount: Int { allSupplies.count }
    var totalUnitsCount: Int { allSupplies.reduce(0) { $0 + $1.quantity } }
    var totalInventoryValue: Double { allSupplies.reduce(0.0) { $0 + $1.totalValue } }
    var lowStockCount: Int {
        allSupplies.filter {
            Supply.resolvedStatus(quantity: $0.quantity, minimumStock: $0.minimumStock) == .lowStock
        }.count
    }
    var outOfStockCount: Int {
        allSupplies.filter {
            Supply.resolvedStatus(quantity: $0.quantity, minimumStock: $0.minimumStock) == .outOfStock
        }.count
    }
    var expiringSoonCount: Int {
        allSupplies.filter { $0.needsExpirationAttention }.count
    }

    var recentlyRegisteredUsers: [AppUser] {
        Array(users.sorted { $0.createdAt > $1.createdAt }.prefix(5))
    }

    func loadOverview() async {
        do {
            let actor = try permissionService.requireAdmin(sessionManager.currentUser)
            isLoading = true
            errorMessage = nil
            defer { isLoading = false }

            startObservingUsers(actor: actor)

            async let fetchedUsers = userService.fetchAllUsers(actor: actor)
            async let fetchedSupplies = adminService.fetchAllSupplies(actor: actor)
            let (loadedUsers, loadedSupplies) = try await (fetchedUsers, fetchedSupplies)
            users = loadedUsers
            allSupplies = loadedSupplies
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
}
