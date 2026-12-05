import Foundation
import Testing
import UIKit
import UserNotifications
@testable import ArtCraftInventory

// MARK: - Test Doubles

@MainActor
private final class MockAuthService: AuthenticationServicing {
    var isFirebaseConfigured: Bool = true
    var hasPasswordProvider: Bool = true
    var snapshot: AuthUserSnapshot?
    var reloadOverride: AuthUserSnapshot?
    var signUpError: Error?
    var signInError: Error?
    var googleSignInError: Error?
    var googleSignInResult: AuthUserSnapshot?
    var passwordResetError: Error?
    var sentPasswordResetEmails: [String] = []
    var sendVerificationCount = 0
    var signOutCount = 0

    private var listenerHandler: (@MainActor (AuthUserSnapshot?) -> Void)?
    private var nextHandleToken = 0

    func currentSnapshot() -> AuthUserSnapshot? {
        snapshot
    }

    func observeAuthStateChanges(_ handler: @escaping @MainActor (AuthUserSnapshot?) -> Void) -> AnyObject? {
        listenerHandler = handler
        handler(snapshot)
        nextHandleToken += 1
        return NSNumber(value: nextHandleToken)
    }

    func removeAuthStateObserver(_ handle: AnyObject?) {
        if handle != nil {
            listenerHandler = nil
        }
    }

    func signUp(fullName: String, email: String, password: String) async throws -> AuthSignUpResult {
        if let signUpError { throw signUpError }
        let normalizedEmail = email.trimmed.lowercased()
        let newSnapshot = AuthUserSnapshot(
            uid: "uid-\(normalizedEmail)",
            email: normalizedEmail,
            isEmailVerified: false,
            claimedRole: .user
        )
        snapshot = newSnapshot
        reloadOverride = newSnapshot
        return AuthSignUpResult(uid: newSnapshot.uid, email: normalizedEmail, isEmailVerified: false)
    }

    func signIn(email: String, password: String) async throws -> AuthUserSnapshot {
        if let signInError { throw signInError }
        let normalizedEmail = email.trimmed.lowercased()
        let signedIn = snapshot ?? AuthUserSnapshot(
            uid: "uid-\(normalizedEmail)",
            email: normalizedEmail,
            isEmailVerified: true,
            claimedRole: .user
        )
        snapshot = signedIn
        reloadOverride = signedIn
        return signedIn
    }

    func signInWithGoogle() async throws -> AuthUserSnapshot {
        if let googleSignInError { throw googleSignInError }
        let signedIn = googleSignInResult ?? AuthUserSnapshot(
            uid: "google-uid-1",
            email: "google@craft.app",
            isEmailVerified: true,
            claimedRole: .user
        )
        hasPasswordProvider = false
        snapshot = signedIn
        reloadOverride = signedIn
        return signedIn
    }

    func reloadCurrentUser() async throws -> AuthUserSnapshot? {
        if let reloadOverride {
            snapshot = reloadOverride
            return reloadOverride
        }
        return snapshot
    }

    func sendEmailVerification() async throws {
        sendVerificationCount += 1
    }

    func sendPasswordReset(email: String) async throws {
        if let passwordResetError {
            throw passwordResetError
        }
        sentPasswordResetEmails.append(email)
    }

    func updatePassword(currentPassword: String, newPassword: String) async throws {}

    func signOut() throws {
        signOutCount += 1
        snapshot = nil
        reloadOverride = nil
    }
}

@MainActor
private final class MockUserManagementService: UserManaging {
    var profilesByUID: [String: AppUser] = [:]
    var allUsers: [AppUser] = []
    var deletedUIDs: [String] = []
    var statusUpdates: [(uid: String, status: AccountStatus)] = []

    private var profileHandlers: [String: @MainActor (Result<AppUser, Error>) -> Void] = [:]
    private let permissionService = PermissionService()

    func fetchUserProfile(uid: String, claimedRole: UserRole?) async throws -> AppUser {
        guard let stored = profilesByUID[uid] else {
            throw UserManagementError.profileNotFound
        }
        return AppUser(
            uid: stored.uid,
            fullName: stored.fullName,
            email: stored.email,
            role: claimedRole ?? stored.role,
            accountStatus: stored.accountStatus,
            createdAt: stored.createdAt,
            studioName: stored.studioName
        )
    }

    func observeUserProfile(
        uid: String,
        claimedRole: UserRole?,
        onChange: @escaping @MainActor (Result<AppUser, Error>) -> Void
    ) -> AnyObject? {
        profileHandlers[uid] = onChange
        return uid as NSString
    }

    func removeProfileObserver(_ handle: AnyObject?) {
        if let uid = handle as? String {
            profileHandlers.removeValue(forKey: uid)
        }
    }

    func emitProfileUpdate(uid: String, result: Result<AppUser, Error>) {
        profileHandlers[uid]?(result)
    }

    func updateOwnProfile(uid: String, fullName: String, studioName: String) async throws {
        guard var profile = profilesByUID[uid] else { throw UserManagementError.profileNotFound }
        profile.fullName = fullName.trimmed
        profile.studioName = studioName.trimmed
        profilesByUID[uid] = profile
    }

    func fetchAllUsers(actor: AppUser) async throws -> [AppUser] {
        _ = try permissionService.requireAdmin(actor)
        return allUsers
    }

    func setAccountStatus(targetUser: AppUser, status: AccountStatus, actor: AppUser) async throws {
        _ = try permissionService.requireAdmin(actor)
        guard permissionService.canToggleAccountStatus(targetUser: targetUser, actor: actor) else {
            throw PermissionError.cannotModifySelfStatus
        }
        statusUpdates.append((targetUser.uid, status))
        if var existing = profilesByUID[targetUser.uid] {
            existing.accountStatus = status
            profilesByUID[targetUser.uid] = existing
        }
        if let idx = allUsers.firstIndex(where: { $0.uid == targetUser.uid }) {
            allUsers[idx].accountStatus = status
        }
    }

    func deleteUserAccount(targetUser: AppUser, actor: AppUser) async throws {
        _ = try permissionService.requireAdmin(actor)
        guard permissionService.canDeleteUserAccount(targetUser: targetUser, actor: actor) else {
            throw PermissionError.cannotDeleteSelf
        }
        deletedUIDs.append(targetUser.uid)
        profilesByUID.removeValue(forKey: targetUser.uid)
        allUsers.removeAll { $0.uid == targetUser.uid }
    }
}

@MainActor
private final class MockAdminService: AdminServicing {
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
private final class MockCloudSupplySync: UserSupplySyncing {
    var suppliesByOwner: [String: [Supply]] = [:]
    var upsertedSupplies: [Supply] = []
    var deletedIDs: [UUID] = []
    private var activeOwner: String?

    func observeSupplies(
        forOwnerUID uid: String,
        onChange: @escaping @MainActor (Result<[Supply], Error>) -> Void
    ) -> AnyObject? {
        activeOwner = uid
        onChange(.success(suppliesByOwner[uid] ?? []))
        return uid as NSString
    }

    func stopObserving(_ handle: AnyObject?) {
        activeOwner = nil
    }

    func upsert(_ supply: Supply) async throws {
        upsertedSupplies.append(supply)
        var list = suppliesByOwner[supply.ownerUserId] ?? []
        if let index = list.firstIndex(where: { $0.id == supply.id }) {
            list[index] = supply
        } else {
            list.insert(supply, at: 0)
        }
        suppliesByOwner[supply.ownerUserId] = list
    }

    func delete(supplyID: UUID) async throws {
        deletedIDs.append(supplyID)
        for owner in suppliesByOwner.keys {
            suppliesByOwner[owner]?.removeAll { $0.id == supplyID }
        }
    }
}

// MARK: - RBAC & Security Test Suite (Scenarios 1–10)

@Suite("CraftStock RBAC & Security Tests")
@MainActor
struct ArtCraftInventoryRBACTests {

    private func makeUser(
        uid: String,
        email: String,
        role: UserRole = .user,
        status: AccountStatus = .active
    ) -> AppUser {
        AppUser(
            uid: uid,
            fullName: role == .admin ? "Admin User" : "Creator \(uid)",
            email: email,
            role: role,
            accountStatus: status,
            studioName: "Test Studio"
        )
    }

    private func makeSupply(name: String, ownerUserId: String) -> Supply {
        Supply(
            ownerUserId: ownerUserId,
            name: name,
            category: .painting,
            storageLocation: "Shelf A1",
            quantity: 10,
            minimumStock: 3,
            unitPrice: 14.5
        )
    }

    // Scenario 1: Independent User Sign Up validation, default role/status, duplicate email rejection, and no Admin signup mode
    @Test("Scenario 1: Independent User signup validation, defaults, and duplicate email rejection")
    func independentUserSignUpValidationAndDefaults() async {
        #expect(CredentialValidator.validateIndependentSignUp(
            fullName: "   ",
            email: "artist@craft.app",
            password: "Password1",
            confirmation: "Password1"
        ) == .fullNameRequired)

        #expect(CredentialValidator.validateIndependentSignUp(
            fullName: "Maya Lin",
            email: "invalid-email",
            password: "Password1",
            confirmation: "Password1"
        ) == .invalidEmail)

        #expect(CredentialValidator.validateIndependentSignUp(
            fullName: "Maya Lin",
            email: "maya@craft.app",
            password: "weak",
            confirmation: "weak"
        ) == .passwordTooShort)

        #expect(CredentialValidator.validateIndependentSignUp(
            fullName: "Maya Lin",
            email: "maya@craft.app",
            password: "Password1",
            confirmation: "Password2"
        ) == .passwordsDoNotMatch)

        // Only Login & Sign Up exist in public auth UI modes (no Admin registration mode)
        #expect(AuthenticationViewModel.Mode.allCases == [.login, .register])

        let authService = MockAuthService()
        let userService = MockUserManagementService()
        let session = SessionManager(
            authService: authService,
            userService: userService,
            startObserving: false
        )
        let viewModel = AuthenticationViewModel(sessionManager: session)
        viewModel.mode = .register
        viewModel.fullName = "Maya Lin"
        viewModel.email = "maya@craft.app"
        viewModel.password = "Studio2026"
        viewModel.confirmPassword = "Studio2026"

        await viewModel.signUp()
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.infoMessage?.contains("maya@craft.app") == true)

        // Unverified signup routes to Email Verification gate
        if case .emailVerificationRequired(let email, _) = session.authState {
            #expect(email == "maya@craft.app")
        } else {
            Issue.record("Expected emailVerificationRequired after unverified signup")
        }

        // Duplicate email rejection
        authService.signUpError = AuthServiceError.emailAlreadyInUse
        viewModel.password = "Studio2026"
        viewModel.confirmPassword = "Studio2026"
        await viewModel.signUp()
        #expect(viewModel.errorMessage == AuthServiceError.emailAlreadyInUse.localizedDescription)
    }

    // Scenario 2 & 3: Email Verification Gate + Revalidation to Independent User Dashboard
    @Test("Scenario 2 & 3: Unverified user blocked; verified user routed to Independent User flow")
    func emailVerificationGateAndRevalidation() async {
        let authService = MockAuthService()
        let userService = MockUserManagementService()
        let uid = "user-verified"
        let profile = makeUser(uid: uid, email: "verified@craft.app", role: .user, status: .active)
        userService.profilesByUID[uid] = profile

        let unverifiedSnapshot = AuthUserSnapshot(
            uid: uid,
            email: "verified@craft.app",
            isEmailVerified: false,
            claimedRole: .user
        )
        authService.snapshot = unverifiedSnapshot
        authService.reloadOverride = unverifiedSnapshot

        let session = SessionManager(
            authService: authService,
            userService: userService,
            startObserving: false
        )
        let coordinator = AppCoordinator(sessionManager: session)

        await session.applyAuthenticatedSnapshot(unverifiedSnapshot)
        #expect(coordinator.rootRoute == .emailVerification(email: "verified@craft.app"))

        // User verifies email and taps "I've Verified My Email"
        authService.reloadOverride = AuthUserSnapshot(
            uid: uid,
            email: "verified@craft.app",
            isEmailVerified: true,
            claimedRole: .user
        )
        await session.revalidateSession()

        #expect(session.authState == .authenticated(profile))
        #expect(coordinator.rootRoute == .userFlow(profile))
    }

    // Scenario 4: Owner Data Isolation & Cross-User Write Protection
    @Test("Scenario 4: Inventory is strictly scoped to ownerUserId and blocks cross-owner writes")
    func ownerDataIsolationAndPermissionGuard() async {
        let userA = makeUser(uid: "user-a", email: "a@craft.app", role: .user, status: .active)
        let userB = makeUser(uid: "user-b", email: "b@craft.app", role: .user, status: .active)

        let supplyA = makeSupply(name: "Cobalt Blue", ownerUserId: userA.uid)
        let supplyB = makeSupply(name: "Burnt Umber", ownerUserId: userB.uid)

        let permission = PermissionService()
        #expect(permission.canViewSupply(supplyA, user: userA) == true)
        #expect(permission.canViewSupply(supplyB, user: userA) == false)
        #expect(permission.canEditSupply(supplyB, user: userA) == false)
        #expect(permission.canDeleteSupply(supplyB, user: userA) == false)
        #expect(throws: PermissionError.ownershipRequired) {
            try permission.requireSupplyWriteAccess(supplyB, user: userA)
        }

        let cloudSync = MockCloudSupplySync()
        cloudSync.suppliesByOwner[userA.uid] = [supplyA]
        cloudSync.suppliesByOwner[userB.uid] = [supplyB]

        let authService = MockAuthService()
        let userService = MockUserManagementService()
        let session = SessionManager(
            authService: authService,
            userService: userService,
            startObserving: false
        )
        let store = SupplyStore(
            repository: InMemorySupplyRepository(),
            cloudSync: cloudSync,
            permissionService: permission
        )
        store.bind(to: session)

        // Sign in as User A -> only User A's supplies load
        session.setAuthStateForTesting(.authenticated(userA))
        #expect(store.supplies.map(\.ownerUserId) == [userA.uid])
        #expect(store.supplies.map(\.name) == ["Cobalt Blue"])

        // Adding a supply with blank ownerUserId stamps User A's uid
        let added = makeSupply(name: "Titanium White", ownerUserId: "")
        store.add(added)
        #expect(store.supplies.first?.ownerUserId == userA.uid)

        // Switching to User B clears User A's data and loads only User B's data
        session.setAuthStateForTesting(.authenticated(userB))
        #expect(store.supplies.map(\.ownerUserId) == [userB.uid])
        #expect(store.supplies.map(\.name) == ["Burnt Umber"])
    }

    // Scenario 5 & 9: Inactive User Blocked at Login AND Live Deactivation Revokes Active Session
    @Test("Scenario 5 & 9: Inactive user denied on login and active session revoked on deactivation")
    func accountStatusEnforcementAndLiveDeactivation() async {
        let authService = MockAuthService()
        let userService = MockUserManagementService()
        let uid = "user-status"

        // Case A: Account is already inactive on login
        let inactiveProfile = makeUser(uid: uid, email: "inactive@craft.app", role: .user, status: .inactive)
        userService.profilesByUID[uid] = inactiveProfile
        let verifiedSnapshot = AuthUserSnapshot(
            uid: uid,
            email: "inactive@craft.app",
            isEmailVerified: true,
            claimedRole: .user
        )
        authService.snapshot = verifiedSnapshot
        authService.reloadOverride = verifiedSnapshot

        let session = SessionManager(
            authService: authService,
            userService: userService,
            startObserving: false
        )
        let coordinator = AppCoordinator(sessionManager: session)
        await session.applyAuthenticatedSnapshot(verifiedSnapshot)

        #expect(session.authState == .accountDisabled(email: "inactive@craft.app"))
        #expect(coordinator.rootRoute == .accountDisabled(email: "inactive@craft.app"))
        #expect(authService.signOutCount == 1)

        // Case B: Account starts active, then Admin deactivates it mid-session
        let activeProfile = makeUser(uid: uid, email: "inactive@craft.app", role: .user, status: .active)
        userService.profilesByUID[uid] = activeProfile
        authService.snapshot = verifiedSnapshot
        authService.reloadOverride = verifiedSnapshot

        await session.applyAuthenticatedSnapshot(verifiedSnapshot)
        #expect(session.authState == .authenticated(activeProfile))
        #expect(coordinator.rootRoute == .userFlow(activeProfile))

        userService.emitProfileUpdate(uid: uid, result: .success(inactiveProfile))
        #expect(session.authState == .accountDisabled(email: "inactive@craft.app"))
        #expect(coordinator.rootRoute == .accountDisabled(email: "inactive@craft.app"))
        #expect(authService.signOutCount == 2)
    }

    // Scenario 6, 7 & 8: Admin Authorization, Role Claim Resolution, Global Access, & Self-Action Guards
    @Test("Scenario 6, 7 & 8: Admin route/service authorization, global access, and self-protection guards")
    func adminAuthorizationAndSelfProtectionGuards() async throws {
        let authService = MockAuthService()
        let userService = MockUserManagementService()
        let adminService = MockAdminService()
        let session = SessionManager(
            authService: authService,
            userService: userService,
            startObserving: false
        )
        let coordinator = AppCoordinator(sessionManager: session)

        let regularUser = makeUser(uid: "u1", email: "user@craft.app", role: .user, status: .active)
        let adminUser = makeUser(uid: "admin1", email: "admin@craft.app", role: .admin, status: .active)
        let otherUser = makeUser(uid: "u2", email: "other@craft.app", role: .user, status: .active)

        userService.allUsers = [adminUser, regularUser, otherUser]
        adminService.supplies = [
            makeSupply(name: "Oil Paint", ownerUserId: regularUser.uid),
            makeSupply(name: "Gouache Set", ownerUserId: otherUser.uid)
        ]

        // Non-admin denied from Admin navigation and Admin ViewModels
        session.setAuthStateForTesting(.authenticated(regularUser))
        let allowedForUser = coordinator.navigateToAdminTab(.users)
        #expect(allowedForUser == false)
        #expect(coordinator.accessDeniedAlertMessage == PermissionError.adminRequired.localizedDescription)

        let userMgmtVM = UserManagementViewModel(sessionManager: session, userService: userService)
        await userMgmtVM.loadUsers()
        #expect(userMgmtVM.errorMessage == PermissionError.adminRequired.localizedDescription)
        #expect(userMgmtVM.users.isEmpty)

        // Verified Admin gains access to Admin flow, all users, and global supplies
        session.setAuthStateForTesting(.authenticated(adminUser))
        #expect(coordinator.rootRoute == .adminFlow(adminUser))
        #expect(coordinator.navigateToAdminTab(.inventory) == true)

        let adminDashboardVM = AdminDashboardViewModel(
            sessionManager: session,
            userService: userService,
            adminService: adminService
        )
        await adminDashboardVM.loadOverview()
        #expect(adminDashboardVM.totalUsersCount == 3)
        #expect(adminDashboardVM.totalSuppliesCount == 2)

        // Self-deactivation and self-deletion guards
        #expect(userMgmtVM.canToggleStatus(for: adminUser) == false)
        #expect(userMgmtVM.canDelete(for: adminUser) == false)
        #expect(userMgmtVM.canToggleStatus(for: otherUser) == true)
        #expect(userMgmtVM.canDelete(for: otherUser) == true)

        await userMgmtVM.toggleStatus(for: adminUser)
        #expect(userMgmtVM.errorMessage == PermissionError.cannotModifySelfStatus.localizedDescription)

        await userMgmtVM.deleteUser(adminUser)
        #expect(userMgmtVM.errorMessage == PermissionError.cannotDeleteSelf.localizedDescription)

        // Admin toggling another user's status succeeds
        await userMgmtVM.loadUsers()
        await userMgmtVM.toggleStatus(for: otherUser)
        #expect(userService.statusUpdates.last?.uid == otherUser.uid)
        #expect(userService.statusUpdates.last?.status == .inactive)

        // Authoritative backend claim overrides client-side Firestore role
        let decoded = try UserManagementService.decodeUser(
            uid: "u1",
            data: [
                "uid": "u1",
                "fullName": "Claim Test",
                "email": "claim@craft.app",
                "role": "admin",
                "accountStatus": "active"
            ],
            claimedRole: .user
        )
        #expect(decoded.role == .user)
    }

    // Scenario 10: Sign Out Resets Session, Coordinator Route, and In-Memory Supplies
    @Test("Scenario 10: Sign out resets SessionManager, AppCoordinator route, and SupplyStore")
    func signOutClearsSessionAndInventory() {
        let authService = MockAuthService()
        let userService = MockUserManagementService()
        let cloudSync = MockCloudSupplySync()
        let user = makeUser(uid: "user-signout", email: "signout@craft.app", role: .user, status: .active)
        cloudSync.suppliesByOwner[user.uid] = [makeSupply(name: "Canvas Roll", ownerUserId: user.uid)]

        let session = SessionManager(
            authService: authService,
            userService: userService,
            startObserving: false
        )
        let coordinator = AppCoordinator(sessionManager: session)
        let store = SupplyStore(repository: InMemorySupplyRepository(), cloudSync: cloudSync)
        store.bind(to: session)

        session.setAuthStateForTesting(.authenticated(user))
        #expect(coordinator.rootRoute == .userFlow(user))
        #expect(store.supplies.count == 1)

        session.signOut()
        #expect(session.authState == .unauthenticated)
        #expect(coordinator.rootRoute == .authentication)
        #expect(store.supplies.isEmpty)
        #expect(store.activeUser == nil)
        #expect(authService.signOutCount == 1)
    }

    @Test("InventoryAnalytics computes stock status, storage distribution, and most sold products")
    func inventoryAnalyticsMetrics() {
        let supplies = SampleData.supplies

        let statusMetrics = InventoryAnalytics.stockStatusMetrics(from: supplies)
        #expect(statusMetrics.first(where: { $0.status == .inStock })?.productCount == 7)
        #expect(statusMetrics.first(where: { $0.status == .lowStock })?.productCount == 3)
        #expect(statusMetrics.first(where: { $0.status == .outOfStock })?.productCount == 1)

        let storageSummaries = InventoryAnalytics.storageLocationSummaries(from: supplies)
        #expect(storageSummaries.count == 11)
        let drawerA2 = storageSummaries.first(where: { $0.storageLocation == "Drawer A2" })
        #expect(drawerA2?.lowStockUnits == 5)
        #expect(drawerA2?.inStockUnits == 0)

        let topSold = InventoryAnalytics.topSoldProduct(from: supplies)
        #expect(topSold?.supply.name == "Canvas Sheets")
        #expect(topSold?.unitsSold == 14)

        let topFive = InventoryAnalytics.mostSoldProducts(from: supplies, limit: 5)
        #expect(topFive.count == 5)
        #expect(topFive.map(\.unitsSold) == [14, 12, 12, 10, 9])
    }

    @Test("Supply image persistence supports Codable round-trip, legacy fallback, and Firestore mapping")
    func supplyImagePersistence() throws {
        // Legacy sample data all resolve catalog image asset names
        #expect(SampleData.supplies.allSatisfy { $0.effectiveImageAssetName != nil })

        // Explicit removal clears catalog fallback
        var removed = SampleData.supplies[0]
        removed.imageAssetName = ""
        #expect(removed.effectiveImageAssetName == nil)
        #expect(removed.hasProductImage == false)

        // Codable round-trip with custom image data
        let sampleBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02])
        let custom = Supply(
            ownerUserId: "user-1",
            name: "Custom Resin Kit",
            category: .decoration,
            storageLocation: "Shelf Z1",
            imageAssetName: nil,
            imageData: sampleBytes
        )
        let encoded = try JSONEncoder().encode(custom)
        let decoded = try JSONDecoder().decode(Supply.self, from: encoded)
        #expect(decoded.imageData == sampleBytes)
        #expect(decoded.hasProductImage == true)

        // Firestore mapper encodes and decodes imageBase64 and imageAssetName
        let mapped = FirestoreSupplyMapper.encode(custom)
        #expect((mapped["imageBase64"] as? String) == sampleBytes.base64EncodedString())
        let restored = FirestoreSupplyMapper.decode(documentID: custom.supplyId, data: mapped)
        #expect(restored?.imageData == sampleBytes)
    }

    @Test("Supply barcode persistence supports backward-compatible Codable decoding, search, and Firestore mapping")
    func supplyBarcodePersistenceAndSearch() throws {
        // Backward compatibility: JSON without a "barcode" key still decodes with empty barcode
        let legacySupply = Supply(
            ownerUserId: "user-1",
            name: "Legacy Paint",
            category: .painting,
            storageLocation: "Shelf A1",
            colorCode: "LP-01",
            barcode: ""
        )
        let encodedData = try JSONEncoder().encode(legacySupply)
        var jsonObject = try #require(JSONSerialization.jsonObject(with: encodedData) as? [String: Any])
        jsonObject.removeValue(forKey: "barcode")
        let legacyData = try JSONSerialization.data(withJSONObject: jsonObject)
        let decodedLegacy = try JSONDecoder().decode(Supply.self, from: legacyData)
        #expect(decodedLegacy.barcode == "")
        #expect(decodedLegacy.preferredLinearBarcodeValue == "LP-01")

        // Round-trip + search + Firestore mapping with explicit barcode
        let barcoded = Supply(
            ownerUserId: "user-1",
            name: "Studio Gesso",
            category: .painting,
            storageLocation: "Shelf B2",
            colorCode: "GS-500",
            barcode: "074427123456"
        )
        #expect(barcoded.matches(searchQuery: "074427123456") == true)
        #expect(barcoded.preferredLinearBarcodeValue == "074427123456")

        let roundTripped = try JSONDecoder().decode(Supply.self, from: JSONEncoder().encode(barcoded))
        #expect(roundTripped.barcode == "074427123456")

        let firestorePayload = FirestoreSupplyMapper.encode(barcoded)
        #expect((firestorePayload["barcode"] as? String) == "074427123456")
        let restored = FirestoreSupplyMapper.decode(documentID: barcoded.supplyId, data: firestorePayload)
        #expect(restored?.barcode == "074427123456")
    }

    @Test("SupplyCodeService matches QR payloads, barcodes, SKUs, and supports quick restocking")
    func barcodeLookupAndQuickRestock() async {
        let user = makeUser(uid: "scanner-user", email: "scan@craft.app", role: .user, status: .active)
        let otherUser = makeUser(uid: "other-user", email: "other@craft.app", role: .user, status: .active)

        let paint = Supply(
            ownerUserId: user.uid,
            name: "Cobalt Watercolor",
            category: .painting,
            storageLocation: "Shelf A1",
            colorCode: "WC-24",
            barcode: "0890101234567",
            quantity: 4,
            minimumStock: 10
        )
        let otherPaint = Supply(
            ownerUserId: otherUser.uid,
            name: "Private Oil",
            category: .painting,
            storageLocation: "Shelf Z9",
            colorCode: "OP-99",
            barcode: "9990001112223"
        )

        let cloudSync = MockCloudSupplySync()
        cloudSync.suppliesByOwner[user.uid] = [paint]
        cloudSync.suppliesByOwner[otherUser.uid] = [otherPaint]

        let session = SessionManager(
            authService: MockAuthService(),
            userService: MockUserManagementService(),
            startObserving: false
        )
        let store = SupplyStore(repository: InMemorySupplyRepository(), cloudSync: cloudSync)
        store.bind(to: session)
        session.setAuthStateForTesting(.authenticated(user))

        // Match by QR payload
        let qrPayload = SupplyCodeService.qrPayload(for: paint)
        #expect(SupplyCodeService.parseScannedPayload(qrPayload) == .supplyUUID(paint.id))
        #expect(store.findSupply(matchingScannedCode: qrPayload)?.id == paint.id)

        // Match by exact barcode and normalized leading-zero UPC/EAN
        #expect(store.findSupply(matchingScannedCode: "0890101234567")?.id == paint.id)
        #expect(store.findSupply(matchingScannedCode: "890101234567")?.id == paint.id)

        // Match by case-insensitive SKU
        #expect(store.findSupply(matchingScannedCode: "wc-24")?.id == paint.id)

        // Owner isolation: cannot match another user's barcode
        #expect(store.findSupply(matchingScannedCode: "9990001112223") == nil)

        // Quick restock after lookup
        if let matched = store.findSupply(matchingScannedCode: "0890101234567") {
            store.adjustStock(for: matched.id, delta: 8)
        }
        #expect(store.supply(withID: paint.id)?.quantity == 12)
        #expect(store.supply(withID: paint.id)?.stockStatus == .inStock)
    }

    @Test("SupplyCodeService generates valid QR & Code 128 images and detects generated QR payload")
    func barcodeAndQRGenerationRoundTrip() async throws {
        let sample = SampleData.supplies[0]
        let payload = SupplyCodeService.qrPayload(for: sample)

        let qrImage = try #require(SupplyCodeService.generateQRCodeImage(from: payload, scale: 8))
        #expect(qrImage.size.width > 0 && qrImage.size.height > 0)

        let barcodeImage = try #require(SupplyCodeService.generateBarcodeImage(from: sample.preferredLinearBarcodeValue))
        #expect(barcodeImage.size.width > 0 && barcodeImage.size.height > 0)

        #expect(SupplyCodeService.generateQRCodeImage(from: "   ") == nil)
        #expect(SupplyCodeService.generateBarcodeImage(from: "") == nil)

        // Verify Vision detects the generated QR code payload
        let detected = await SupplyCodeService.detectCodes(in: qrImage)
        #expect(detected.contains(payload))
    }

    @Test("Google Sign-In authenticates verified users, suppresses cancellation errors, and hides password change for Google-only accounts")
    func googleSignInRoutingAndCancellationHandling() async {
        let authService = MockAuthService()
        let userService = MockUserManagementService()
        let googleUser = makeUser(uid: "google-uid-1", email: "google@craft.app", role: .user, status: .active)
        userService.profilesByUID[googleUser.uid] = googleUser

        let session = SessionManager(
            authService: authService,
            userService: userService,
            startObserving: false
        )
        let coordinator = AppCoordinator(sessionManager: session)
        let authViewModel = AuthenticationViewModel(sessionManager: session)
        let settingsViewModel = SettingsViewModel(sessionManager: session)

        // Email/password accounts allow changing password
        #expect(settingsViewModel.canChangePassword == true)

        // Cancelled Google Sign-In does not display an error banner
        authService.googleSignInError = AuthServiceError.googleSignInCancelled
        await authViewModel.signInWithGoogle()
        #expect(authViewModel.errorMessage == nil)
        #expect(coordinator.rootRoute == .authentication)

        // Unexpected provider failure displays error
        authService.googleSignInError = AuthServiceError.networkUnavailable
        await authViewModel.signInWithGoogle()
        #expect(authViewModel.errorMessage == AuthServiceError.networkUnavailable.localizedDescription)

        // Successful Google Sign-In authenticates and routes to user flow
        authService.googleSignInError = nil
        authService.googleSignInResult = AuthUserSnapshot(
            uid: googleUser.uid,
            email: googleUser.email,
            isEmailVerified: true,
            claimedRole: .user
        )
        await authViewModel.signInWithGoogle()
        #expect(authViewModel.errorMessage == nil)
        #expect(session.authState == .authenticated(googleUser))
        #expect(coordinator.rootRoute == .userFlow(googleUser))
        #expect(settingsViewModel.canChangePassword == false)
    }

    @Test("App bundle configuration and date/currency formatters enforce English-only output")
    func englishOnlyConfigurationAndFormatting() {
        let info = Bundle.main.infoDictionary
        #expect(info?["CFBundleDevelopmentRegion"] as? String == "en")
        #expect(info?["CFBundleLocalizations"] as? [String] == ["en"])
        #expect(info?["CFBundleAllowMixedLocalizations"] as? Bool == false)

        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000) // Nov 14, 2023 UTC
        let formattedDate = fixedDate.englishFormatted(date: .abbreviated, time: .shortened)
        #expect(formattedDate.contains("2023"))
        #expect(formattedDate.contains("Nov"))

        let store = SupplyStore.preview
        let dashboard = DashboardViewModel(store: store)
        #expect(dashboard.formattedTotalValue.hasPrefix("$"))
    }

    @Test("Google-signed-in and logged-out users can send password reset verification emails to Gmail")
    func gmailPasswordResetFlowsForAuthAndGoogleSignedInUsers() async throws {
        let authService = MockAuthService()
        let userService = MockUserManagementService()
        let gmailUser = makeUser(uid: "google-uid-reset", email: "Artist@Gmail.com", role: .user, status: .active)
        userService.profilesByUID[gmailUser.uid] = gmailUser

        let session = SessionManager(
            authService: authService,
            userService: userService,
            startObserving: false
        )
        let authViewModel = AuthenticationViewModel(sessionManager: session)
        let settingsViewModel = SettingsViewModel(sessionManager: session)

        // Invalid email on Auth screen does not dispatch reset email
        await authViewModel.sendPasswordReset(to: "not-an-email")
        #expect(authViewModel.errorMessage != nil)
        #expect(authService.sentPasswordResetEmails.isEmpty)

        // Valid Gmail on Auth screen sends reset email and updates prefilled email
        await authViewModel.sendPasswordReset(to: "  Artist@Gmail.com ")
        #expect(authViewModel.errorMessage == nil)
        #expect(authViewModel.email == "artist@gmail.com")
        #expect(authViewModel.infoMessage?.contains("artist@gmail.com") == true)
        #expect(authService.sentPasswordResetEmails == ["artist@gmail.com"])

        // Google-signed-in user in Settings can send reset email to their signed-in Gmail
        authService.googleSignInResult = AuthUserSnapshot(
            uid: gmailUser.uid,
            email: gmailUser.email,
            isEmailVerified: true,
            claimedRole: .user
        )
        await authViewModel.signInWithGoogle()
        #expect(settingsViewModel.canChangePassword == false)

        let sentEmail = try await settingsViewModel.sendPasswordResetEmail()
        #expect(sentEmail == "artist@gmail.com")
        #expect(authService.sentPasswordResetEmails == ["artist@gmail.com", "artist@gmail.com"])
    }

    @Test("Expiration status classification, Codable compatibility, and list/dashboard filtering")
    func expirationTrackingAndFiltering() throws {
        let now = Date()
        let calendar = Calendar.current
        let expiredDate = calendar.date(byAdding: .day, value: -3, to: now)!
        let soonDate = calendar.date(byAdding: .day, value: 10, to: now)!
        let freshDate = calendar.date(byAdding: .day, value: 90, to: now)!

        let expiredSupply = Supply(name: "Old Resin", category: .decoration, storageLocation: "Shelf A1", expirationDate: expiredDate)
        let soonSupply = Supply(name: "Heavy Acrylic", category: .painting, storageLocation: "Shelf B1", expirationDate: soonDate)
        let freshSupply = Supply(name: "Fresh Glue", category: .tools, storageLocation: "Drawer C1", expirationDate: freshDate)
        let undatedSupply = Supply(name: "Watercolor Brushes", category: .painting, storageLocation: "Bin D1")

        #expect(expiredSupply.isExpired)
        #expect(expiredSupply.needsExpirationAttention)
        #expect(soonSupply.isExpiringSoon)
        #expect(soonSupply.needsExpirationAttention)
        #expect(!freshSupply.needsExpirationAttention)
        #expect(undatedSupply.expirationStatus() == nil)

        // Codable round-trip preserves optional expirationDate
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let encoded = try encoder.encode([soonSupply, undatedSupply])
        let decoded = try decoder.decode([Supply].self, from: encoded)
        #expect(decoded[0].expirationDate != nil)
        #expect(decoded[1].expirationDate == nil)

        let store = SupplyStore(
            repository: InMemorySupplyRepository(supplies: [expiredSupply, soonSupply, freshSupply, undatedSupply]),
            cloudSync: nil,
            defaults: UserDefaults(suiteName: "expiry-filter-\(UUID().uuidString)")!,
            isPreviewStore: true
        )
        let dashboard = DashboardViewModel(store: store)
        #expect(dashboard.expiringItems.map { $0.id } == [expiredSupply.id, soonSupply.id])

        let listVM = SupplyListViewModel(store: store)
        #expect(listVM.filteredSupplies.count == 4)
        listVM.expiringSoonOnly = true
        #expect(listVM.filteredSupplies.count == 2)
    }

    @Test("Local notification service schedules low-stock alerts, morning restock digests, and expiration reminders")
    func localNotificationSchedulingForLowStockDigestAndExpiration() async throws {
        final class MockNotificationScheduler: NotificationCenterScheduling {
            var status: UNAuthorizationStatus = .authorized
            var addedRequests: [UNNotificationRequest] = []
            var removedIdentifiers: [String] = []

            func currentAuthorizationStatus() async -> UNAuthorizationStatus { status }
            func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { true }
            func add(_ request: UNNotificationRequest) async throws {
                addedRequests.removeAll { $0.identifier == request.identifier }
                addedRequests.append(request)
            }
            func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
                removedIdentifiers.append(contentsOf: identifiers)
                addedRequests.removeAll { identifiers.contains($0.identifier) }
            }
            func pendingNotificationIdentifiers() async -> [String] {
                addedRequests.map(\.identifier)
            }
        }

        let suiteName = "notif-test-\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        let scheduler = MockNotificationScheduler()
        let service = InventoryNotificationService(
            scheduler: scheduler,
            defaults: testDefaults,
            registerAsDelegate: false
        )
        service.restockDigestFrequency = .daily
        service.digestHour = 8
        service.digestMinute = 30

        let futureExpiry = Calendar.current.date(byAdding: .day, value: 20, to: Date())!
        let acrylic = Supply(
            name: "Cadmium Red Acrylic",
            category: .painting,
            storageLocation: "Rack 1",
            expirationDate: futureExpiry,
            stockStatus: .inStock,
            quantity: 9,
            minimumStock: 8
        )
        let store = SupplyStore(
            repository: InMemorySupplyRepository(),
            cloudSync: nil,
            defaults: testDefaults,
            isPreviewStore: false,
            notificationService: service
        )
        store.add(acrylic)

        // Dropping stock from 9 to 8 (<= minimumStock) triggers low-stock local notification
        store.adjustStock(for: acrylic.id, delta: -1)
        try await Task.sleep(for: .milliseconds(150))

        let lowStockReq = scheduler.addedRequests.first {
            $0.identifier == "\(InventoryNotificationService.IdentifierPrefix.lowStock)\(acrylic.supplyId)"
        }
        #expect(lowStockReq != nil)
        #expect(lowStockReq?.content.title == "Low Stock Alert")

        // Sync scheduled reminders generates daily morning digest + 7d and day-of expiry requests
        await service.performReminderSync(for: store.supplies)
        let digestReq = scheduler.addedRequests.first {
            $0.identifier == InventoryNotificationService.IdentifierPrefix.digest
        }
        #expect(digestReq != nil)
        #expect(digestReq?.content.title == "Morning Restock Digest")
        if let calTrigger = digestReq?.trigger as? UNCalendarNotificationTrigger {
            #expect(calTrigger.dateComponents.hour == 8)
            #expect(calTrigger.dateComponents.minute == 30)
            #expect(calTrigger.repeats == true)
        } else {
            Issue.record("Expected UNCalendarNotificationTrigger for morning digest")
        }

        let expiry7dReq = scheduler.addedRequests.first {
            $0.identifier == "\(InventoryNotificationService.IdentifierPrefix.expiration)7d.\(acrylic.supplyId)"
        }
        let expiryDayReq = scheduler.addedRequests.first {
            $0.identifier == "\(InventoryNotificationService.IdentifierPrefix.expiration)day.\(acrylic.supplyId)"
        }
        #expect(expiry7dReq != nil)
        #expect(expiryDayReq != nil)

        // Switching to weekly updates digest trigger to Monday morning
        service.restockDigestFrequency = .weekly
        await service.performReminderSync(for: store.supplies)
        let weeklyReq = scheduler.addedRequests.first {
            $0.identifier == InventoryNotificationService.IdentifierPrefix.digest
        }
        #expect(weeklyReq?.content.title == "Weekly Restock & Shelf-Life Digest")
        if let weeklyTrigger = weeklyReq?.trigger as? UNCalendarNotificationTrigger {
            #expect(weeklyTrigger.dateComponents.weekday == 2)
        } else {
            Issue.record("Expected weekly UNCalendarNotificationTrigger")
        }
    }

    @Test("New user store starts empty with zeroed monthly baseline and supports product sharing and Excel export")
    func productionEmptyStateSharingAndExcelExport() throws {
        let store = SupplyStore(
            repository: InMemorySupplyRepository(),
            cloudSync: nil,
            defaults: UserDefaults(suiteName: "prod-empty-\(UUID().uuidString)")!,
            isPreviewStore: false
        )

        #expect(store.supplies.isEmpty)
        #expect(store.monthlyStats.count == 6)
        #expect(store.monthlyStats.allSatisfy { $0.stockIn == 0 && $0.stockOut == 0 })

        let paint = Supply(
            name: "Cobalt & Ultramarine Paint",
            category: .painting,
            storageLocation: "Studio Rack B2",
            brand: "Winsor & Newton",
            shade: "Tube 60ml",
            colorCode: "CU-060",
            barcode: "8901234567890",
            usageNotes: "Keep <25C & capped tightly",
            stockStatus: .inStock,
            quantity: 5,
            minimumStock: 2,
            unitPrice: 14.50
        )
        store.add(paint)

        #expect(store.supplies.count == 1)
        #expect(store.monthlyStats.last?.stockIn == 5)

        let shareText = paint.shareSummaryText
        #expect(shareText.contains("CraftStock Product: Cobalt & Ultramarine Paint"))
        #expect(shareText.contains("Quantity: 5 pcs"))
        #expect(shareText.contains("Studio Rack B2"))
        #expect(shareText.contains("SKU: CU-060"))

        let xlsxData = store.inventoryExcelData()
        // PKZIP signature ("PK\u{03}\u{04}")
        #expect(xlsxData.starts(with: [0x50, 0x4B, 0x03, 0x04]))
        let utf8Archive = String(decoding: xlsxData, as: UTF8.self)
        #expect(utf8Archive.contains("xl/workbook.xml"))
        #expect(utf8Archive.contains("xl/worksheets/sheet1.xml"))
        #expect(utf8Archive.contains("xl/worksheets/sheet2.xml"))
        #expect(utf8Archive.contains("Cobalt &amp; Ultramarine Paint"))
        #expect(utf8Archive.contains("Keep &lt;25C &amp; capped tightly"))

        let fileURL = try ExcelExportService.writeWorkbookFile(supplies: store.supplies)
        #expect(fileURL.pathExtension == "xlsx")
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
    }

    @Test("NetworkMonitor updates connectivity state cleanly")
    func networkMonitorStateChanges() {
        let monitor = NetworkMonitor(startMonitoring: false)
        #expect(monitor.isConnected == true)
        monitor.setConnectedForTesting(false)
        #expect(monitor.isConnected == false)
        monitor.setConnectedForTesting(true)
        #expect(monitor.isConnected == true)
    }
}
