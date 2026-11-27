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

    var totalUsersCount: Int { users.count }
    var activeUsersCount: Int { users.filter { $0.accountStatus == .active }.count }
    var inactiveUsersCount: Int { users.filter { $0.accountStatus == .inactive }.count }
    var totalSuppliesCount: Int { allSupplies.count }
    var lowStockCount: Int { allSupplies.filter { $0.stockStatus == .lowStock }.count }
    var outOfStockCount: Int { allSupplies.filter { $0.stockStatus == .outOfStock }.count }

    var recentlyRegisteredUsers: [AppUser] {
        Array(users.sorted { $0.createdAt > $1.createdAt }.prefix(5))
    }

    func loadOverview() async {
        do {
            let actor = try permissionService.requireAdmin(sessionManager.currentUser)
            isLoading = true
            errorMessage = nil
            defer { isLoading = false }

            async let fetchedUsers = userService.fetchAllUsers(actor: actor)
            async let fetchedSupplies = adminService.fetchAllSupplies(actor: actor)
            let (loadedUsers, loadedSupplies) = try await (fetchedUsers, fetchedSupplies)
            users = loadedUsers
            allSupplies = loadedSupplies
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
