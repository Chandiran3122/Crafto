import CoreSpotlight
import Foundation
import Testing
@testable import ArtCraftInventory

@MainActor
private final class Tier3MockAdminService: AdminServicing {
    var supplies: [Supply] = []
    var logs: [ActivityLog] = []
    private let permissionService = PermissionService()

    func fetchAllSupplies(actor: AppUser) async throws -> [Supply] {
        _ = try permissionService.requireAdmin(actor)
        return supplies
    }

    func updateSupply(_ supply: Supply, actor: AppUser) async throws {
        _ = try permissionService.requireAdmin(actor)
        if let idx = supplies.firstIndex(where: { $0.id == supply.id }) {
            supplies[idx] = supply
        }
    }

    func deleteSupply(_ supply: Supply, actor: AppUser) async throws {
        _ = try permissionService.requireAdmin(actor)
        supplies.removeAll { $0.id == supply.id }
    }

    func fetchActivityLogs(actor: AppUser, limit: Int) async throws -> [ActivityLog] {
        _ = try permissionService.requireAdmin(actor)
        return Array(logs.prefix(limit))
    }

    func logActivity(_ log: ActivityLog) async {
        logs.insert(log, at: 0)
    }
}

@MainActor
private final class Tier3MockUserManager: UserManaging {
    var users: [AppUser] = []

    func fetchUserProfile(uid: String, claimedRole: UserRole?) async throws -> AppUser {
        guard let user = users.first(where: { $0.uid == uid }) else {
            throw UserManagementError.profileNotFound
        }
        return user
    }

    func observeUserProfile(
        uid: String,
        claimedRole: UserRole?,
        onChange: @escaping @MainActor (Result<AppUser, Error>) -> Void
    ) -> AnyObject? { nil }

    func removeProfileObserver(_ handle: AnyObject?) {}
    func updateOwnProfile(uid: String, fullName: String, studioName: String) async throws {}
    func updateOwnProfileImage(uid: String, imageData: Data?) async throws {}
    func fetchAllUsers(actor: AppUser) async throws -> [AppUser] { users }
    func setAccountStatus(targetUser: AppUser, status: AccountStatus, actor: AppUser) async throws {}
    func deleteUserAccount(targetUser: AppUser, actor: AppUser) async throws {}
}

struct Tier3PlatformEnterpriseTests {

    @Test("StudioQuickSnapshotService builds accurate counts, round-trips persistence, and clears on sign-out")
    func widgetSnapshotBuildAndPersistence() throws {
        let now = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))
        let expiringSoonDate = Calendar.current.date(byAdding: .day, value: 4, to: now)!
        let expiredDate = Calendar.current.date(byAdding: .day, value: -2, to: now)!
        let freshDate = Calendar.current.date(byAdding: .day, value: 90, to: now)!

        let supplies = [
            Supply(
                ownerUserId: "u1",
                name: "Titanium White Acrylic Paint",
                category: .painting,
                storageLocation: "Shelf A1",
                expirationDate: expiringSoonDate,
                quantity: 2,
                minimumStock: 6
            ),
            Supply(
                ownerUserId: "u1",
                name: "Clear Resin Part A",
                category: .tools,
                storageLocation: "Cabinet B",
                expirationDate: expiredDate,
                quantity: 0,
                minimumStock: 3
            ),
            Supply(
                ownerUserId: "u1",
                name: "Watercolor Paper Pad",
                category: .paper,
                storageLocation: "Flat Drawer",
                expirationDate: freshDate,
                quantity: 15,
                minimumStock: 5
            )
        ]

        let snapshot = StudioQuickSnapshotService.makeSnapshot(
            supplies: supplies,
            isSignedIn: true,
            referenceDate: now
        )

        #expect(snapshot.isSignedIn == true)
        #expect(snapshot.totalSuppliesCount == 3)
        #expect(snapshot.lowStockCount == 1)
        #expect(snapshot.outOfStockCount == 1)
        #expect(snapshot.attentionCount == 2)
        #expect(snapshot.expiringSoonCount == 1)
        #expect(snapshot.expiredCount == 1)
        #expect(snapshot.totalExpiringAlertCount == 2)
        #expect(snapshot.urgentStockItems.first?.name == "Clear Resin Part A")
        #expect(snapshot.expiringItems.first?.name == "Clear Resin Part A")

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("WidgetSnapshotTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let suiteName = "group.test.craftstock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)
        defer { defaults?.removePersistentDomain(forName: suiteName) }

        StudioQuickSnapshotService.save(
            snapshot,
            containerURL: tempDir,
            defaults: defaults,
            reloadWidgets: false
        )

        let loaded = try #require(
            StudioQuickSnapshotService.load(containerURL: tempDir, defaults: defaults)
        )
        #expect(loaded == snapshot)

        let signedOut = StudioQuickSnapshotService.makeSnapshot(
            supplies: supplies,
            isSignedIn: false,
            referenceDate: now
        )
        #expect(signedOut.isSignedIn == false)
        #expect(signedOut.totalSuppliesCount == 0)
        #expect(signedOut.allSupplies.isEmpty)
    }

    @Test("AppDeepLink parses scanner, inventory filters, supply URLs, and Spotlight user activities")
    func deepLinkAndSpotlightParsing() {
        #expect(AppDeepLink.parse(url: AppDeepLink.scannerURL) == .scanner)
        #expect(AppDeepLink.parse(url: AppDeepLink.lowStockURL) == .inventory(filter: .lowStock))
        #expect(AppDeepLink.parse(url: AppDeepLink.expiringURL) == .inventory(filter: .expiring))

        let supplyID = UUID()
        #expect(AppDeepLink.parse(url: AppDeepLink.supplyURL(for: supplyID)) == .supplyDetail(supplyID))
        #expect(AppDeepLink.parse(url: URL(string: "https://example.com/scanner")!) == nil)

        let supply = Supply(
            id: supplyID,
            ownerUserId: "u1",
            name: "Cadmium Red Acrylic",
            category: .painting,
            storageLocation: "Rack 2",
            colorCode: "ACR-RED-01",
            quantity: 7,
            minimumStock: 3
        )
        let spotlightItem = SupplySpotlightIndexer.searchableItem(for: supply)
        #expect(spotlightItem.domainIdentifier == SupplySpotlightIndexer.domainIdentifier)
        #expect(SupplySpotlightIndexer.supplyID(fromUniqueIdentifier: spotlightItem.uniqueIdentifier) == supplyID)

        let activity = NSUserActivity(activityType: CSSearchableItemActionType)
        activity.userInfo = [CSSearchableItemActivityIdentifier: spotlightItem.uniqueIdentifier]
        #expect(AppDeepLink.parse(userActivity: activity) == .supplyDetail(supplyID))
    }

    @Test("StudioQuickSnapshotService answers Siri stock queries accurately with plural tolerance")
    func siriStockQueryMatching() {
        let supplies = [
            Supply(
                ownerUserId: "u1",
                name: "Titanium White Acrylic Paint",
                category: .painting,
                storageLocation: "Shelf A1",
                colorCode: "ACR-001",
                quantity: 10,
                minimumStock: 4
            ),
            Supply(
                ownerUserId: "u1",
                name: "Burnt Sienna Acrylic Paint",
                category: .painting,
                storageLocation: "Shelf A2",
                colorCode: "ACR-002",
                quantity: 4,
                minimumStock: 5
            ),
            Supply(
                ownerUserId: "u1",
                name: "6B Graphite Pencil",
                category: .drawing,
                storageLocation: "Drawer D1",
                quantity: 12,
                minimumStock: 6
            )
        ]

        let snapshot = StudioQuickSnapshotService.makeSnapshot(supplies: supplies, isSignedIn: true)
        let acrylicResult = StudioQuickSnapshotService.querySupplies(matching: "Acrylic Paints", in: snapshot)
        #expect(acrylicResult.matches.count == 2)
        #expect(acrylicResult.totalQuantity == 14)
        #expect(acrylicResult.spokenSummary.contains("14 pcs"))
        #expect(acrylicResult.spokenSummary.contains("CraftStock"))

        let missingResult = StudioQuickSnapshotService.querySupplies(matching: "Kiln", in: snapshot)
        #expect(missingResult.matches.isEmpty)
        #expect(missingResult.totalQuantity == 0)

        let signedOutResult = StudioQuickSnapshotService.querySupplies(matching: "Acrylic Paints", in: .signedOutEmpty)
        #expect(signedOutResult.spokenSummary.contains("Sign in"))
    }

    @MainActor
    @Test("ActivityLogsViewModel filters by action type, date range, and exports .xlsx report")
    func activityLogsFilteringAndExcelExport() async throws {
        let adminService = Tier3MockAdminService()
        let now = Date()
        let twoHoursAgo = now.addingTimeInterval(-7200)
        let fiveDaysAgo = Calendar.current.date(byAdding: .day, value: -5, to: now)!
        let fortyDaysAgo = Calendar.current.date(byAdding: .day, value: -40, to: now)!

        adminService.logs = [
            ActivityLog(
                activityId: "1",
                performedBy: "admin-1",
                performedByEmail: "admin@craftstock.app",
                action: "USER_SUSPENDED",
                affectedUserId: "user-2",
                details: "Suspended inactive studio member",
                timestamp: twoHoursAgo
            ),
            ActivityLog(
                activityId: "2",
                performedBy: "admin-1",
                performedByEmail: "admin@craftstock.app",
                action: "SUPPLY_UPDATED",
                affectedUserId: "user-3",
                affectedRecordId: "sup-9",
                details: "Adjusted stock level",
                timestamp: fiveDaysAgo
            ),
            ActivityLog(
                activityId: "3",
                performedBy: "admin-1",
                performedByEmail: "admin@craftstock.app",
                action: "USER_SUSPENDED",
                affectedUserId: "user-4",
                details: "Older suspension event",
                timestamp: fortyDaysAgo
            )
        ]

        let viewModel = ActivityLogsViewModel(
            sessionManager: .preview(role: .admin),
            adminService: adminService
        )
        await viewModel.loadLogs()

        #expect(viewModel.logs.count == 3)
        #expect(viewModel.availableActions == ["SUPPLY_UPDATED", "USER_SUSPENDED"])

        viewModel.selectedActionFilter = "USER_SUSPENDED"
        #expect(viewModel.filteredLogs(referenceDate: now).count == 2)

        viewModel.selectedDateRange = .last24Hours
        let recentSuspensions = viewModel.filteredLogs(referenceDate: now)
        #expect(recentSuspensions.count == 1)
        #expect(recentSuspensions.first?.activityId == "1")

        viewModel.selectedActionFilter = nil
        viewModel.selectedDateRange = .last7Days
        #expect(viewModel.filteredLogs(referenceDate: now).count == 2)

        viewModel.selectedDateRange = .custom
        viewModel.customStartDate = Calendar.current.date(byAdding: .day, value: -6, to: now)!
        viewModel.customEndDate = Calendar.current.date(byAdding: .day, value: -4, to: now)!
        let customRangeLogs = viewModel.filteredLogs(referenceDate: now)
        #expect(customRangeLogs.count == 1)
        #expect(customRangeLogs.first?.activityId == "2")

        viewModel.clearFilters()
        #expect(viewModel.filteredLogs(referenceDate: now).count == 3)

        let exportURL = try viewModel.exportFilteredLogsURL()
        defer { try? FileManager.default.removeItem(at: exportURL) }
        #expect(exportURL.pathExtension == "xlsx")
        let data = try Data(contentsOf: exportURL)
        #expect(data.prefix(2) == Data([0x50, 0x4B]))
        let archiveString = String(decoding: data, as: UTF8.self)
        #expect(archiveString.contains("Activity Logs"))
        #expect(archiveString.contains("Audit Summary"))
    }

    @MainActor
    @Test("GlobalInventoryViewModel and AdminDashboardViewModel compute analytics and export .xlsx")
    func globalInventoryAndDashboardAnalyticsExport() async throws {
        let adminService = Tier3MockAdminService()
        let userManager = Tier3MockUserManager()

        let user1 = AppUser(
            uid: "artist-1",
            fullName: "Maya Lin",
            email: "maya@studio.app",
            role: .user,
            accountStatus: .active
        )
        userManager.users = [user1]

        let soonDate = Calendar.current.date(byAdding: .day, value: 6, to: Date())!
        adminService.supplies = [
            Supply(
                ownerUserId: "artist-1",
                name: "Cerulean Blue Oil",
                category: .painting,
                storageLocation: "Rack C1",
                expirationDate: soonDate,
                quantity: 3,
                minimumStock: 5,
                unitPrice: 12.50
            ),
            Supply(
                ownerUserId: "artist-1",
                name: "Palette Knife Set",
                category: .tools,
                storageLocation: "Bin 4",
                quantity: 10,
                minimumStock: 2,
                unitPrice: 8.00
            )
        ]

        let globalVM = GlobalInventoryViewModel(
            sessionManager: .preview(role: .admin),
            adminService: adminService,
            userService: userManager
        )
        await globalVM.loadAllSupplies()

        #expect(globalVM.filteredSupplies.count == 2)
        #expect(globalVM.totalUnitsCount == 13)
        #expect(globalVM.lowOrOutCount == 1)
        #expect(abs(globalVM.totalGlobalValue - 117.50) < 0.01)

        let exportURL = try globalVM.exportGlobalInventoryURL()
        defer { try? FileManager.default.removeItem(at: exportURL) }
        #expect(exportURL.pathExtension == "xlsx")
        let data = try Data(contentsOf: exportURL)
        #expect(data.prefix(2) == Data([0x50, 0x4B]))
        let archiveString = String(decoding: data, as: UTF8.self)
        #expect(archiveString.contains("Global Inventory"))
        #expect(archiveString.contains("Global Summary"))

        let dashboardVM = AdminDashboardViewModel(
            sessionManager: .preview(role: .admin),
            userService: userManager,
            adminService: adminService
        )
        await dashboardVM.loadOverview()
        #expect(dashboardVM.totalSuppliesCount == 2)
        #expect(dashboardVM.totalUnitsCount == 13)
        #expect(dashboardVM.lowStockCount == 1)
        #expect(dashboardVM.expiringSoonCount == 1)
        #expect(abs(dashboardVM.totalInventoryValue - 117.50) < 0.01)
    }

    @MainActor
    @Test("GlobalInventoryViewModel groups stocked products user-wise and filters per user")
    func globalInventoryGroupsProductsByUserAndFiltersPerUser() async {
        let adminService = Tier3MockAdminService()
        let userManager = Tier3MockUserManager()

        let maya = AppUser(
            uid: "user-maya",
            fullName: "Maya Lin",
            email: "maya@studio.app",
            role: .user,
            accountStatus: .active
        )
        let arjun = AppUser(
            uid: "user-arjun",
            fullName: "Arjun Patel",
            email: "arjun@studio.app",
            role: .user,
            accountStatus: .active
        )
        userManager.users = [maya, arjun]

        adminService.supplies = [
            Supply(
                ownerUserId: "user-maya",
                name: "Cold Press Block",
                category: .paper,
                storageLocation: "Bin D2",
                quantity: 5,
                minimumStock: 8,
                unitPrice: 10
            ),
            Supply(
                ownerUserId: "user-maya",
                name: "Round Sable Brush",
                category: .tools,
                storageLocation: "Drawer B1",
                quantity: 12,
                minimumStock: 4,
                unitPrice: 15
            ),
            Supply(
                ownerUserId: "user-arjun",
                name: "Milk Paper",
                category: .paper,
                storageLocation: "Shelf A1",
                quantity: 10,
                minimumStock: 3,
                unitPrice: 6
            )
        ]

        let globalVM = GlobalInventoryViewModel(
            sessionManager: .preview(role: .admin),
            adminService: adminService,
            userService: userManager
        )
        await globalVM.loadAllSupplies()

        let groups = globalVM.userInventoryGroups
        #expect(groups.count == 2)
        #expect(groups[0].displayName == "Arjun Patel")
        #expect(groups[0].itemsCount == 1)
        #expect(groups[0].totalUnits == 10)
        #expect(groups[0].alertCount == 0)

        #expect(groups[1].displayName == "Maya Lin")
        #expect(groups[1].itemsCount == 2)
        #expect(groups[1].totalUnits == 17)
        #expect(groups[1].alertCount == 1)

        let mayaLowStock = globalVM.supplies(for: "user-maya", status: .lowStock)
        #expect(mayaLowStock.count == 1)
        #expect(mayaLowStock.first?.name == "Cold Press Block")

        let mayaSearch = globalVM.supplies(for: "user-maya", searchQuery: "Brush")
        #expect(mayaSearch.count == 1)
        #expect(mayaSearch.first?.name == "Round Sable Brush")
    }
}
