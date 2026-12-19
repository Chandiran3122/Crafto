import Foundation
import PDFKit
import Testing
import UIKit
import UserNotifications
@testable import ArtCraftInventory

// MARK: - Test Doubles

@MainActor
private final class MockAuthService: AuthenticationServicing {
    var isFirebaseConfigured: Bool = true
    var hasPasswordProvider: Bool = true
    var signInMethodLabel: String = "Email & Password"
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
        signInMethodLabel = "Google"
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
    private var allUsersHandlers: [String: @MainActor (Result<[AppUser], Error>) -> Void] = [:]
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

    func updateOwnProfileImage(uid: String, imageData: Data?) async throws {
        guard var profile = profilesByUID[uid] else { throw UserManagementError.profileNotFound }
        profile.profileImageData = imageData
        profilesByUID[uid] = profile
        if let idx = allUsers.firstIndex(where: { $0.uid == uid }) {
            allUsers[idx].profileImageData = imageData
        }
        profileHandlers[uid]?(.success(profile))
        for handler in allUsersHandlers.values {
            handler(.success(allUsers))
        }
    }

    func fetchAllUsers(actor: AppUser) async throws -> [AppUser] {
        _ = try permissionService.requireAdmin(actor)
        return allUsers
    }

    func observeAllUsers(
        actor: AppUser,
        onChange: @escaping @MainActor (Result<[AppUser], Error>) -> Void
    ) -> AnyObject? {
        guard (try? permissionService.requireAdmin(actor)) != nil else { return nil }
        let token = UUID().uuidString
        allUsersHandlers[token] = onChange
        return token as NSString
    }

    func removeAllUsersObserver(_ handle: AnyObject?) {
        if let token = handle as? String {
            allUsersHandlers.removeValue(forKey: token)
        }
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
    var upsertError: Error?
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
        if let upsertError { throw upsertError }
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

@Suite("Crafto RBAC & Security Tests")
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
        #expect(settingsViewModel.signInMethodLabel == "Email & Password")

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
        #expect(settingsViewModel.signInMethodLabel == "Google")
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
        final class MockNotificationScheduler: NotificationCenterScheduling, @unchecked Sendable {
            private let lock = NSLock()
            private var _status: UNAuthorizationStatus = .authorized
            private var _addedRequests: [UNNotificationRequest] = []
            private var _removedIdentifiers: [String] = []

            var status: UNAuthorizationStatus {
                get { lock.withLock { _status } }
                set { lock.withLock { _status = newValue } }
            }

            var addedRequests: [UNNotificationRequest] {
                lock.withLock { _addedRequests }
            }

            var removedIdentifiers: [String] {
                lock.withLock { _removedIdentifiers }
            }

            func currentAuthorizationStatus() async -> UNAuthorizationStatus { status }
            func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { true }
            func add(_ request: UNNotificationRequest) async throws {
                lock.withLock {
                    _addedRequests.removeAll { $0.identifier == request.identifier }
                    _addedRequests.append(request)
                }
            }
            func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
                lock.withLock {
                    _removedIdentifiers.append(contentsOf: identifiers)
                    _addedRequests.removeAll { identifiers.contains($0.identifier) }
                }
            }
            func pendingNotificationIdentifiers() async -> [String] {
                lock.withLock { _addedRequests.map(\.identifier) }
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
        let expectedLowStockID = "\(InventoryNotificationService.IdentifierPrefix.lowStock)\(acrylic.supplyId)"
        for _ in 0..<40 {
            if scheduler.addedRequests.contains(where: { $0.identifier == expectedLowStockID }) {
                break
            }
            try await Task.sleep(for: .milliseconds(50))
        }

        let lowStockReq = scheduler.addedRequests.first {
            $0.identifier == expectedLowStockID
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
        #expect(shareText.contains("Crafto Product: Cobalt & Ultramarine Paint"))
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

    // MARK: - Tier 1 Features

    @Test("Batch printable label PDF generates valid multi-page PDF data and writes temp file")
    func batchLabelPDFGeneration() throws {
        let supplies = (1...10).map { idx in
            Supply(
                name: "Pigment #\(idx)",
                category: .painting,
                storageLocation: "Shelf A\(idx)",
                brand: "CraftPro",
                shade: "60ml",
                colorCode: "PG-\(idx)",
                barcode: "89012345678\(idx % 10)",
                unitPrice: 9.99
            )
        }

        let pdfData = SupplyCodeService.generateBatchLabelSheetPDFData(for: supplies)
        #expect(!pdfData.isEmpty)
        let header = String(decoding: pdfData.prefix(5), as: UTF8.self)
        #expect(header == "%PDF-")

        let pdfURL = try SupplyCodeService.writeBatchLabelSheetPDF(
            for: supplies,
            fileName: "Test_Batch_Labels.pdf"
        )
        defer { try? FileManager.default.removeItem(at: pdfURL) }
        #expect(pdfURL.pathExtension == "pdf")
        #expect(FileManager.default.fileExists(atPath: pdfURL.path))

        let pdfDoc = try #require(PDFDocument(data: pdfData))
        #expect(pdfDoc.pageCount == 2)
        let pdfText = pdfDoc.string ?? ""
        #expect(pdfText.contains("CraftPro • 60ml"))
        #expect(pdfText.contains("890123456781"))
        #expect(pdfText.contains("SKU PG-1"))
        #expect(!pdfText.contains("$9.99"))
    }

    @Test("Supply reorder URL normalization, suggested quantity, and backward-compatible decoding")
    func supplyReorderLinksAndRestockMath() throws {
        let supply = Supply(
            name: "Gouache Set",
            category: .painting,
            storageLocation: "Drawer B1",
            supplierName: "Blick Art Materials",
            reorderURL: "www.dickblick.com/products/gouache",
            stockStatus: .lowStock,
            quantity: 3,
            minimumStock: 5
        )
        #expect(supply.suggestedReorderQuantity == 7)
        #expect(supply.resolvedReorderURL?.absoluteString == "https://www.dickblick.com/products/gouache")
        #expect(supply.shareSummaryText.contains("Supplier: Blick Art Materials"))
        #expect(supply.shareSummaryText.contains("Reorder Link: https://www.dickblick.com/products/gouache"))

        let invalidURLSupply = Supply(
            name: "Bad Link Item",
            category: .tools,
            storageLocation: "Bin 1",
            reorderURL: "not a valid url"
        )
        #expect(invalidURLSupply.resolvedReorderURL == nil)

        // Legacy payload without supplierName / reorderURL decodes cleanly
        let encoded = try JSONEncoder().encode(supply)
        var json = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        json.removeValue(forKey: "supplierName")
        json.removeValue(forKey: "reorderURL")
        let legacyData = try JSONSerialization.data(withJSONObject: json)
        let decodedLegacy = try JSONDecoder().decode(Supply.self, from: legacyData)
        #expect(decodedLegacy.supplierName == "")
        #expect(decodedLegacy.reorderURL == "")
    }

    @Test("SupplyListViewModel groups supplies by storage location and supports moving locations")
    func storageLocationGroupingAndMove() {
        let itemA = Supply(name: "Acrylic Blue", category: .painting, storageLocation: "Shelf A1")
        let itemB = Supply(name: "Brush #4", category: .tools, storageLocation: "Drawer B2")
        let itemC = Supply(name: "Unfiled Glue", category: .decoration, storageLocation: "   ")
        let store = SupplyStore(
            repository: InMemorySupplyRepository(supplies: [itemA, itemB, itemC]),
            defaults: UserDefaults(suiteName: "loc-group-\(UUID().uuidString)")!,
            isPreviewStore: true
        )
        let vm = SupplyListViewModel(store: store)
        vm.viewMode = .byLocation

        let groupNames = vm.locationGroups.map(\.locationName)
        #expect(groupNames == ["Drawer B2", "Shelf A1", "Unassigned Location"])

        vm.moveSupply(itemC, toLocation: "Drawer B2")
        let updatedNames = vm.locationGroups.map(\.locationName)
        #expect(updatedNames == ["Drawer B2", "Shelf A1"])
        let drawerGroup = vm.locationGroups.first { $0.locationName == "Drawer B2" }
        #expect(drawerGroup?.supplies.count == 2)
    }

    @Test("CSVImportService parses quoted CSV rows and SupplyStore bulk-imports with owner scoping")
    func csvImportParsingAndStoreOnboarding() throws {
        let csv = """
        Product Name,Category,Location,Qty,Min Stock,Price,Brand,Shade,SKU,Supplier,Reorder URL,Notes
        "Gold Leaf, 24 Sheet",Decoration,"Cabinet C1",2,5,19.50,"Mona Lisa","Gold","GL-24","Amazon","https://amazon.com/dp/example","Handle with tweezers"
        ,Painting,"Shelf A1",4,2,10.00,,,,,,
        "Sketchbook A4",Paper,"Bin D1",12,4,$8.75,"Strathmore","400 Series","ST-A4","Blick","dickblick.com/strathmore","100 lb"
        """

        let result = try CSVImportService.parseSupplies(fromCSVString: csv)
        #expect(result.supplies.count == 2)
        #expect(result.skippedRows == 1)

        let first = result.supplies[0]
        #expect(first.name == "Gold Leaf, 24 Sheet")
        #expect(first.category == .decoration)
        #expect(first.storageLocation == "Cabinet C1")
        #expect(first.stockStatus == .lowStock)
        #expect(first.supplierName == "Amazon")
        #expect(first.resolvedReorderURL?.absoluteString == "https://amazon.com/dp/example")

        let second = result.supplies[1]
        #expect(second.unitPrice == 8.75)
        #expect(second.stockStatus == .inStock)
        #expect(second.resolvedReorderURL?.absoluteString == "https://dickblick.com/strathmore")

        let user = makeUser(uid: "owner-csv-1", email: "csv@craft.app", role: .user, status: .active)
        let session = SessionManager(
            authService: MockAuthService(),
            userService: MockUserManagementService(),
            startObserving: false
        )
        let store = SupplyStore(
            repository: InMemorySupplyRepository(),
            cloudSync: nil,
            defaults: UserDefaults(suiteName: "csv-store-\(UUID().uuidString)")!,
            isPreviewStore: false
        )
        store.bind(to: session)
        session.setAuthStateForTesting(.authenticated(user))

        let importedCount = store.importSupplies(result.supplies)
        #expect(importedCount == 2)
        #expect(store.supplies.count == 2)
        #expect(store.supplies.allSatisfy { $0.ownerUserId == "owner-csv-1" })
        #expect(store.monthlyStats.last?.stockIn == 14)

        let templateURL = try CSVImportService.writeTemplateFile(fileName: "Test_Template.csv")
        #expect(FileManager.default.fileExists(atPath: templateURL.path))
    }

    @Test("CSVImportService and SupplyStore prevent duplicate products across CSV rows and re-imports")
    func csvImportDeduplication() throws {
        let csvWithDuplicates = """
        Name,Category,Storage Location,Quantity,Min Stock,Unit Price,Brand,Shade,SKU,Barcode
        Heavy Body Titanium White,Painting,Shelf A1,0,4,18.50,Golden,4 oz Tube,GLD-TW4,890111222333
        heavy  body titanium white ,Painting,Shelf A1,2,4,18.50,Golden,4 oz Tube,GLD-TW4,890111222333
        Acrylic Paint,Painting,Shelf A2,5,3,12.00,Golden,Crimson,GLD-CR,
        Acrylic Paint,Painting,Shelf A2,5,3,12.00,Golden,Cobalt,GLD-CB,
        """

        let parsed = try CSVImportService.parseSupplies(fromCSVString: csvWithDuplicates)
        #expect(parsed.supplies.count == 3)
        #expect(parsed.duplicateRows == 1)
        #expect(parsed.skippedRows == 1)

        let existingWithoutBarcode = Supply(
            name: "Heavy Body Titanium White",
            category: .painting,
            storageLocation: "Shelf A1",
            quantity: 0,
            minimumStock: 4
        )
        let store = SupplyStore(
            repository: InMemorySupplyRepository(supplies: [existingWithoutBarcode]),
            defaults: UserDefaults(suiteName: "csv-dedupe-\(UUID().uuidString)")!,
            isPreviewStore: true
        )

        let firstImport = store.importSuppliesWithReport(parsed.supplies)
        #expect(firstImport.importedCount == 2)
        #expect(firstImport.duplicateCount == 1)
        #expect(store.supplies.count == 3)

        // Re-importing the exact same CSV adds zero duplicates
        let secondImport = store.importSuppliesWithReport(parsed.supplies)
        #expect(secondImport.importedCount == 0)
        #expect(secondImport.duplicateCount == 3)
        #expect(store.supplies.count == 3)
    }

    @Test("ProjectKit calculates craftable count, material cost, and deducts recipe materials on craft")
    func projectKitsCraftableMathAndRecipeDeduction() {
        let paint = Supply(
            name: "Titanium White",
            category: .painting,
            storageLocation: "Shelf A1",
            quantity: 6,
            minimumStock: 2,
            unitPrice: 10.0
        )
        let canvas = Supply(
            name: "16x20 Canvas",
            category: .paper,
            storageLocation: "Rack B2",
            quantity: 4,
            minimumStock: 2,
            unitPrice: 15.0
        )
        let store = SupplyStore(
            repository: InMemorySupplyRepository(supplies: [paint, canvas]),
            defaults: UserDefaults(suiteName: "kit-test-\(UUID().uuidString)")!,
            isPreviewStore: true
        )

        let kit = ProjectKit(
            name: "Botanical Acrylic Panel",
            category: .painting,
            estimatedCraftMinutes: 60,
            ingredients: [
                ProjectKitIngredient(supplyID: paint.id, supplyNameSnapshot: paint.name, quantityRequired: 2),
                ProjectKitIngredient(supplyID: canvas.id, supplyNameSnapshot: canvas.name, quantityRequired: 1)
            ]
        )
        store.addProjectKit(kit)

        #expect(kit.craftableCount(using: store.supplies) == 3)
        #expect(kit.materialCost(using: store.supplies) == 35.0)
        #expect(kit.missingIngredients(using: store.supplies).isEmpty)
        let sharedKitText = kit.shareText(using: store.supplies)
        #expect(sharedKitText.contains("Crafto Project Kit: Botanical Acrylic Panel"))
        #expect(sharedKitText.contains("2× Titanium White"))
        #expect(sharedKitText.contains("$35.00/kit"))

        let crafted = store.craftProjectKit(id: kit.id, count: 2)
        #expect(crafted == true)
        #expect(store.supply(withID: paint.id)?.quantity == 2)
        #expect(store.supply(withID: canvas.id)?.quantity == 2)
        #expect(store.projectKits.first(where: { $0.id == kit.id })?.timesCrafted == 2)

        // Trying to craft 2 more kits now requires 4 paint, only 2 available -> blocked cleanly
        let overCrafted = store.craftProjectKit(id: kit.id, count: 2)
        #expect(overCrafted == false)
        #expect(store.supply(withID: paint.id)?.quantity == 2)
    }

    @Test("ColorRecipe blends weighted RGB swatches, checks pigment stock, and persists in store")
    func colorRecipeBlendingAndStockCheck() {
        let white = Supply(
            name: "Titanium White",
            category: .painting,
            storageLocation: "Shelf A1",
            swatchHex: "FFFFFF",
            quantity: 5,
            minimumStock: 2
        )
        let blue = Supply(
            name: "Cobalt Blue",
            category: .painting,
            storageLocation: "Shelf A1",
            swatchHex: "0000FF",
            quantity: 0,
            minimumStock: 2
        )
        let store = SupplyStore(
            repository: InMemorySupplyRepository(supplies: [white, blue]),
            defaults: UserDefaults(suiteName: "palette-test-\(UUID().uuidString)")!,
            isPreviewStore: true
        )

        let blended = ColorRecipe.blendHex(from: [
            ColorMixComponent(supplyID: white.id, pigmentName: white.name, hexSwatch: "FF0000", parts: 1),
            ColorMixComponent(supplyID: blue.id, pigmentName: blue.name, hexSwatch: "0000FF", parts: 1)
        ])
        #expect(blended == "800080")

        let recipe = ColorRecipe(
            name: "Sky Wash",
            finish: .matte,
            components: [
                ColorMixComponent(supplyID: white.id, pigmentName: white.name, hexSwatch: white.swatchHex, parts: 3),
                ColorMixComponent(supplyID: blue.id, pigmentName: blue.name, hexSwatch: blue.swatchHex, parts: 1)
            ]
        )
        store.addColorRecipe(recipe)

        #expect(store.colorRecipes.count == 1)
        #expect(recipe.ratioSummary == "3 pts Titanium White • 1 pt Cobalt Blue")
        #expect(recipe.allPigmentsInStock(using: store.supplies) == false)

        store.adjustStock(for: blue.id, delta: 2)
        #expect(recipe.allPigmentsInStock(using: store.supplies) == true)
    }

    @Test("SupplyStore applyStockAudit reconciles changed shelves and skips unchanged counts")
    func physicalStockAuditBatchReconciliation() {
        let brush = Supply(name: "Round Brush", category: .tools, storageLocation: "Drawer B1", quantity: 4, minimumStock: 2)
        let tape = Supply(name: "Masking Tape", category: .decoration, storageLocation: "Drawer B1", quantity: 10, minimumStock: 3)
        let paper = Supply(name: "Watercolor Block", category: .paper, storageLocation: "Bin D2", quantity: 2, minimumStock: 4)

        let store = SupplyStore(
            repository: InMemorySupplyRepository(supplies: [brush, tape, paper]),
            defaults: UserDefaults(suiteName: "audit-test-\(UUID().uuidString)")!,
            isPreviewStore: true
        )

        let adjusted = store.applyStockAudit([
            brush.id: 7,
            tape.id: 10,
            paper.id: 1
        ])

        #expect(adjusted == 2)
        #expect(store.supply(withID: brush.id)?.quantity == 7)
        #expect(store.supply(withID: tape.id)?.quantity == 10)
        #expect(store.supply(withID: paper.id)?.quantity == 1)
        #expect(store.supply(withID: paper.id)?.stockStatus == .lowStock)
    }

    @MainActor
    @Test("Unique products are enforced across manual add, edit, barcode match, and load deduplication")
    func uniqueProductEnforcementAcrossAddEditAndLoad() throws {
        let olderDuplicate = Supply(
            name: "Acrylic Paint",
            category: .painting,
            storageLocation: "Shelf A1",
            brand: "Liquitex",
            shade: "Cadmium Red",
            barcode: "88880001",
            quantity: 3,
            minimumStock: 2,
            updatedAt: Date(timeIntervalSince1970: 1_000)
        )
        let newerCanonical = Supply(
            name: "  acrylic   paint ",
            category: .painting,
            storageLocation: "Shelf A1",
            brand: "Liquitex",
            shade: "Cadmium Red",
            barcode: "88880001",
            quantity: 5,
            minimumStock: 2,
            updatedAt: Date(timeIntervalSince1970: 2_000)
        )
        let uniqueBrush = Supply(
            name: "Round Sable Brush #6",
            category: .tools,
            storageLocation: "Cup B1",
            barcode: "88880002",
            quantity: 4,
            minimumStock: 2
        )

        let store = SupplyStore(
            repository: InMemorySupplyRepository(supplies: [olderDuplicate, newerCanonical, uniqueBrush]),
            defaults: UserDefaults(suiteName: "unique-test-\(UUID().uuidString)")!,
            isPreviewStore: true
        )

        // Load deduplication keeps only unique products (preserving the newest entry)
        #expect(store.supplies.count == 2)
        #expect(store.supply(withID: newerCanonical.id)?.quantity == 5)

        // Direct store.add rejects duplicate name/category/brand/shade or duplicate barcode
        let addedDuplicate = store.add(Supply(
            name: "Acrylic Paint",
            category: .painting,
            storageLocation: "Shelf A2",
            brand: "Liquitex",
            shade: "Cadmium Red",
            quantity: 2
        ))
        #expect(!addedDuplicate)
        #expect(store.supplies.count == 2)

        // Form ViewModel blocks duplicate creation and lets user restock the existing product instead
        let addVM = SupplyFormViewModel(store: store, mode: .add)
        addVM.name = "Different Name"
        addVM.category = .painting
        addVM.storageLocation = "Shelf A1"
        addVM.barcode = "88880001"
        addVM.quantity = 3
        #expect(!addVM.save())
        #expect(addVM.duplicateMatch?.id == newerCanonical.id)
        #expect(addVM.restockExistingDuplicate())
        #expect(store.supply(withID: newerCanonical.id)?.quantity == 8)
        #expect(store.supplies.count == 2)

        // Editing an existing supply cannot collide with another supply's barcode
        let editVM = SupplyFormViewModel(store: store, mode: .edit(uniqueBrush))
        editVM.barcode = "88880001"
        #expect(!editVM.save())
        #expect(editVM.duplicateMatch?.id == newerCanonical.id)
    }

    @MainActor
    @Test("Profile and Settings validation enforce name/studio lengths, password uniqueness, and minimum stock bounds")
    func profileAndSettingsValidationConstraints() {
        #expect(CredentialValidator.validateProfileUpdate(fullName: "   ", studioName: "Studio") == .fullNameRequired)
        #expect(CredentialValidator.validateProfileUpdate(fullName: "A", studioName: "") == .fullNameLengthInvalid)
        #expect(CredentialValidator.validateProfileUpdate(fullName: String(repeating: "A", count: 61), studioName: "") == .fullNameLengthInvalid)
        #expect(CredentialValidator.validateProfileUpdate(fullName: "Alex Rivera", studioName: "X") == .studioNameLengthInvalid)
        #expect(CredentialValidator.validateProfileUpdate(fullName: "Alex\nRivera", studioName: "Studio") == .invalidProfileCharacters)
        #expect(CredentialValidator.validateProfileUpdate(fullName: "Alex Rivera", studioName: "") == nil)
        #expect(CredentialValidator.validateProfileUpdate(fullName: "Alex Rivera", studioName: "Sunlit Atelier") == nil)

        #expect(
            CredentialValidator.validatePasswordChange(
                currentPassword: "Pass123",
                newPassword: "Pass123",
                confirmation: "Pass123"
            ) == .passwordMustDifferFromCurrent
        )
        #expect(
            CredentialValidator.validatePasswordChange(
                currentPassword: "Pass123",
                newPassword: "Pass124",
                confirmation: "Pass124"
            ) == nil
        )

        #expect(SettingsViewModel.normalizedDefaultMinimumStock(0) == SettingsViewModel.fallbackDefaultMinimumStock)
        #expect(SettingsViewModel.normalizedDefaultMinimumStock(-5) == SettingsViewModel.fallbackDefaultMinimumStock)
        #expect(SettingsViewModel.normalizedDefaultMinimumStock(15) == 15)
        #expect(SettingsViewModel.normalizedDefaultMinimumStock(250) == SettingsViewModel.maximumDefaultStockLimit)
    }

    @MainActor
    @Test("Profile image updates persist via SessionManager and decode cleanly from Firestore payloads")
    func profileImageUpdateAndFirestoreRoundTrip() async throws {
        let userService = MockUserManagementService()
        let authService = MockAuthService()
        let sampleUser = AppUser(
            uid: "profile-photo-uid",
            fullName: "Maya Lin",
            email: "maya@craftstock.app",
            role: .user,
            accountStatus: .active,
            studioName: "Crafto Studio"
        )
        userService.profilesByUID[sampleUser.uid] = sampleUser

        let sessionManager = SessionManager(
            authService: authService,
            userService: userService,
            startObserving: false
        )
        sessionManager.setAuthStateForTesting(.authenticated(sampleUser))

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40))
        let uiImage = renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let compressed = try #require(SettingsViewModel.compressedAvatarJPEGData(from: uiImage))

        let viewModel = SettingsViewModel(sessionManager: sessionManager)
        try await viewModel.updateProfileImageData(compressed)

        #expect(sessionManager.currentUser?.profileImageData == compressed)
        #expect(userService.profilesByUID[sampleUser.uid]?.profileImageData == compressed)

        let decoded = try UserManagementService.decodeUser(
            uid: sampleUser.uid,
            data: [
                "fullName": sampleUser.fullName,
                "email": sampleUser.email,
                "role": "user",
                "accountStatus": "active",
                "studioName": sampleUser.studioName,
                "profileImageBase64": compressed.base64EncodedString()
            ],
            claimedRole: nil
        )
        #expect(decoded.profileImageData == compressed)

        await viewModel.removeProfileImage()
        #expect(sessionManager.currentUser?.profileImageData == nil)
        #expect(userService.profilesByUID[sampleUser.uid]?.profileImageData == nil)
    }

    @MainActor
    @Test("Adding a new product preserves attached product image and supports removal on edit")
    func newProductWithImagePersistenceAndEdit() throws {
        let store = SupplyStore(
            repository: InMemorySupplyRepository(),
            defaults: UserDefaults(suiteName: "photo-test-\(UUID().uuidString)")!,
            isPreviewStore: true
        )

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 48, height: 48))
        let image = renderer.image { ctx in
            UIColor.systemPurple.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 48, height: 48))
        }

        let addVM = SupplyFormViewModel(store: store, mode: .add)
        addVM.name = "Quinacridone Magenta"
        addVM.category = .painting
        addVM.storageLocation = "Shelf A1"
        addVM.setPhoto(image: image)

        #expect(addVM.imageData != nil)
        #expect(addVM.hasDisplayedImage == true)
        #expect(addVM.save() == true)

        let saved = try #require(store.supplies.first(where: { $0.name == "Quinacridone Magenta" }))
        #expect(saved.imageData == addVM.imageData)
        #expect(saved.hasProductImage == true)

        let editVM = SupplyFormViewModel(store: store, mode: .edit(saved))
        #expect(editVM.imageData == saved.imageData)
        editVM.removePhoto()
        #expect(editVM.save() == true)

        let updated = try #require(store.supplies.first(where: { $0.id == saved.id }))
        #expect(updated.imageData == nil)
        #expect(updated.hasProductImage == false)

        // SupplyDetailViewModel can also add and remove product images directly for any product
        let detailVM = SupplyDetailViewModel(store: store, supplyID: saved.id)
        detailVM.setPhoto(image: image)
        #expect(detailVM.supply?.imageData != nil)
        #expect(detailVM.supply?.hasProductImage == true)
        #expect(store.supplies.first(where: { $0.id == saved.id })?.imageData != nil)

        detailVM.removePhoto()
        #expect(detailVM.supply?.imageData == nil)
        #expect(detailVM.supply?.hasProductImage == false)
    }

    @MainActor
    @Test("Stock status automatically updates from stock count across add, edit, and Stock In/Out adjustments")
    func stockStatusAutomaticallyFollowsStockCount() throws {
        let store = SupplyStore(
            repository: InMemorySupplyRepository(),
            defaults: UserDefaults(suiteName: "auto-status-\(UUID().uuidString)")!,
            isPreviewStore: true
        )

        let formVM = SupplyFormViewModel(store: store, mode: .add)
        formVM.name = "Cobalt Teal Tube"
        formVM.category = .painting
        formVM.storageLocation = "Shelf A1"
        formVM.minimumStock = 3

        formVM.quantity = 5
        #expect(formVM.stockStatus == .inStock)
        formVM.quantity = 3
        #expect(formVM.stockStatus == .lowStock)
        formVM.quantity = 0
        #expect(formVM.stockStatus == .outOfStock)
        formVM.quantity = 4
        #expect(formVM.stockStatus == .inStock)
        #expect(formVM.save() == true)

        let saved = try #require(store.supplies.first(where: { $0.name == "Cobalt Teal Tube" }))
        #expect(saved.stockStatus == .inStock)

        // Stock Out (-1) moves 4 -> 3 (Low Stock), then 3 -> 0 (Out of Stock)
        store.adjustStock(for: saved.id, delta: -1)
        #expect(store.supply(withID: saved.id)?.quantity == 3)
        #expect(store.supply(withID: saved.id)?.stockStatus == .lowStock)

        store.adjustStock(for: saved.id, delta: -3)
        #expect(store.supply(withID: saved.id)?.quantity == 0)
        #expect(store.supply(withID: saved.id)?.stockStatus == .outOfStock)

        // Stock In (+1) moves 0 -> 1 (still Low Stock because 1 <= min 3), then +3 -> 4 (In Stock)
        store.adjustStock(for: saved.id, delta: 1)
        #expect(store.supply(withID: saved.id)?.quantity == 1)
        #expect(store.supply(withID: saved.id)?.stockStatus == .lowStock)

        store.adjustStock(for: saved.id, delta: 3)
        #expect(store.supply(withID: saved.id)?.quantity == 4)
        #expect(store.supply(withID: saved.id)?.stockStatus == .inStock)

        // Store.update normalizes any mismatched stockStatus to match quantity & minimumStock
        var stale = try #require(store.supply(withID: saved.id))
        stale.quantity = 1
        stale.stockStatus = .inStock
        #expect(store.update(stale) == true)
        #expect(store.supply(withID: saved.id)?.stockStatus == .lowStock)
    }

    @Test("Per-product label exports full details PDF, QR code PNG image, and barcode-only PDF separately")
    func singleProductLabelExportsPDFAndQRImageSeparately() async throws {
        let supply = Supply(
            name: "Watercolor Paint Set",
            category: .painting,
            storageLocation: "Shelf A1",
            brand: "Winsor & Newton",
            shade: "24 Half Pans",
            colorCode: "WC-24",
            barcode: "890102894071",
            supplierName: "Art Supply Co",
            swatchHex: "0F7BFF",
            usageNotes: "Keep palette lid latched",
            stockStatus: .inStock,
            quantity: 10,
            minimumStock: 3,
            unitPrice: 48.50
        )

        // 1. Share Label -> Full Product Details PDF
        let detailsURL = try SupplyCodeService.writeSingleProductPDF(for: supply, kind: .fullDetails)
        defer { try? FileManager.default.removeItem(at: detailsURL) }
        #expect(detailsURL.pathExtension.lowercased() == "pdf")
        let detailsData = try Data(contentsOf: detailsURL)
        let detailsDoc = try #require(PDFDocument(data: detailsData))
        #expect(detailsDoc.pageCount == 1)
        let detailsText = detailsDoc.string ?? ""
        #expect(detailsText.contains("Watercolor Paint Set"))
        #expect(detailsText.contains("Winsor & Newton"))
        #expect(detailsText.contains("Shelf A1"))
        #expect(detailsText.contains("890102894071"))
        #expect(detailsText.contains("WC-24"))
        #expect(detailsText.contains("Art Supply Co"))
        #expect(detailsText.contains("$48.50"))
        #expect(detailsText.contains("Keep palette lid latched"))

        // 2. QR Code -> QR Code Image Only (PNG)
        let qrURL = try SupplyCodeService.writeQRCodeImageFile(for: supply)
        defer { try? FileManager.default.removeItem(at: qrURL) }
        #expect(qrURL.pathExtension.lowercased() == "png")
        let qrData = try Data(contentsOf: qrURL)
        let qrImage = try #require(UIImage(data: qrData))
        let detectedQR = await SupplyCodeService.detectCodes(in: qrImage)
        #expect(detectedQR.contains(SupplyCodeService.qrPayload(for: supply)))

        // 3. Barcode -> Barcode-Only PDF
        let barcodeURL = try SupplyCodeService.writeSingleProductPDF(for: supply, kind: .barcodeOnly)
        defer { try? FileManager.default.removeItem(at: barcodeURL) }
        #expect(barcodeURL.pathExtension.lowercased() == "pdf")
        let barcodeData = try Data(contentsOf: barcodeURL)
        let barcodeDoc = try #require(PDFDocument(data: barcodeData))
        #expect(barcodeDoc.pageCount == 1)
        let barcodeText = barcodeDoc.string ?? ""
        #expect(barcodeText.contains("890102894071"))
        #expect(!barcodeText.contains("Art Supply Co"))
        #expect(!barcodeText.contains("Keep palette lid latched"))
    }

    @Test("Reports Excel exports all existing products while Restock List exports only products needing restock")
    func reportsAllProductsExcelAndRestockOnlyExports() throws {
        let store = SupplyStore(
            repository: InMemorySupplyRepository(),
            cloudSync: nil,
            defaults: UserDefaults(suiteName: "reports-export-\(UUID().uuidString)")!,
            isPreviewStore: false
        )

        let inStockItem = Supply(
            name: "Well-Stocked Canvas Pack",
            category: .paper,
            storageLocation: "Rack C1",
            brand: "Fredrix",
            colorCode: "CNV-10",
            supplierName: "Canvas Warehouse",
            stockStatus: .inStock,
            quantity: 12,
            minimumStock: 3,
            unitPrice: 22.00
        )
        let lowStockItem = Supply(
            name: "Running-Low Acrylic Tube",
            category: .painting,
            storageLocation: "Shelf A2",
            brand: "Liquitex",
            colorCode: "ACR-02",
            supplierName: "Blick Art Materials",
            stockStatus: .lowStock,
            quantity: 2,
            minimumStock: 5,
            unitPrice: 9.50
        )
        let outOfStockItem = Supply(
            name: "Empty Fine Liner Pen",
            category: .drawing,
            storageLocation: "Drawer D4",
            brand: "Sakura",
            colorCode: "MIC-00",
            supplierName: "JetPens",
            stockStatus: .outOfStock,
            quantity: 0,
            minimumStock: 4,
            unitPrice: 3.75
        )

        store.add(inStockItem)
        store.add(lowStockItem)
        store.add(outOfStockItem)

        // 1. Export Excel must include ALL existing products (in-stock + low-stock + out-of-stock)
        let allExcelURL = try ExcelExportService.writeWorkbookFile(
            supplies: store.supplies,
            fileName: "Crafto_All_Products_Report.xlsx"
        )
        defer { try? FileManager.default.removeItem(at: allExcelURL) }
        #expect(allExcelURL.pathExtension == "xlsx")
        let allExcelData = try Data(contentsOf: allExcelURL)
        #expect(allExcelData.starts(with: [0x50, 0x4B, 0x03, 0x04]))
        let allExcelUTF8 = String(decoding: allExcelData, as: UTF8.self)
        #expect(allExcelUTF8.contains("Well-Stocked Canvas Pack"))
        #expect(allExcelUTF8.contains("Running-Low Acrylic Tube"))
        #expect(allExcelUTF8.contains("Empty Fine Liner Pen"))
        #expect(allExcelUTF8.contains("Canvas Warehouse"))

        // 2. Restock List must contain ONLY products needing restock (quantity <= minimumStock)
        let restockOnly = store.restockSupplies
        #expect(restockOnly.count == 2)
        #expect(!restockOnly.contains(where: { $0.id == inStockItem.id }))
        #expect(restockOnly.contains(where: { $0.id == lowStockItem.id }))
        #expect(restockOnly.contains(where: { $0.id == outOfStockItem.id }))

        // 3. Restock Excel (.xlsx) must contain ONLY low-stock / out-of-stock items
        let restockExcelURL = try ExcelExportService.writeRestockWorkbookFile(supplies: store.supplies)
        defer { try? FileManager.default.removeItem(at: restockExcelURL) }
        let restockExcelData = try Data(contentsOf: restockExcelURL)
        #expect(restockExcelData.starts(with: [0x50, 0x4B, 0x03, 0x04]))
        let restockExcelUTF8 = String(decoding: restockExcelData, as: UTF8.self)
        #expect(!restockExcelUTF8.contains("Well-Stocked Canvas Pack"))
        #expect(restockExcelUTF8.contains("Running-Low Acrylic Tube"))
        #expect(restockExcelUTF8.contains("Empty Fine Liner Pen"))

        // 4. Restock PDF (.pdf) must contain ONLY low-stock / out-of-stock items
        let restockPDFURL = try ExcelExportService.writeRestockListPDFFile(for: store.supplies)
        defer { try? FileManager.default.removeItem(at: restockPDFURL) }
        let restockPDFData = try Data(contentsOf: restockPDFURL)
        let restockPDFDoc = try #require(PDFDocument(data: restockPDFData))
        #expect(restockPDFDoc.pageCount >= 1)
        let restockPDFText = restockPDFDoc.string ?? ""
        #expect(!restockPDFText.contains("Well-Stocked Canvas Pack"))
        #expect(restockPDFText.contains("Running-Low Acrylic Tube"))
        #expect(restockPDFText.contains("Empty Fine Liner Pen"))
        #expect(restockPDFText.contains("Blick Art Materials"))

        // 5. Restock summary text excludes in-stock items
        let summaryText = store.restockSummaryText()
        #expect(!summaryText.contains("Well-Stocked Canvas Pack"))
        #expect(summaryText.contains("Running-Low Acrylic Tube"))
        #expect(summaryText.contains("Empty Fine Liner Pen"))
    }

    @Test("Location-scoped label printing exports only that location's products and excludes other locations")
    func locationScopedLabelSheetExcludesOtherLocations() throws {
        let store = SupplyStore(
            repository: InMemorySupplyRepository(),
            cloudSync: nil,
            defaults: UserDefaults(suiteName: "location-print-\(UUID().uuidString)")!,
            isPreviewStore: false
        )

        let binD1Item = Supply(
            name: "Glue Bottles",
            category: .tools,
            storageLocation: "Bin D1",
            brand: "Elmer's",
            colorCode: "GL-01",
            barcode: "790011223344",
            stockStatus: .inStock,
            quantity: 26,
            minimumStock: 4,
            unitPrice: 4.20
        )
        let binD2Item = Supply(
            name: "Cold Press Watercolor Pad",
            category: .paper,
            storageLocation: "Bin D2",
            brand: "Arches",
            colorCode: "CP-12",
            barcode: "790011223399",
            stockStatus: .lowStock,
            quantity: 3,
            minimumStock: 5,
            unitPrice: 24.00
        )

        store.add(binD1Item)
        store.add(binD2Item)

        let viewModel = SupplyListViewModel(store: store)
        let binD1Group = try #require(viewModel.locationGroups.first { $0.locationName == "Bin D1" })
        #expect(binD1Group.supplies.count == 1)
        #expect(binD1Group.supplies.first?.id == binD1Item.id)

        let locationPDFURL = try SupplyCodeService.writeBatchLabelSheetPDF(
            for: binD1Group.supplies,
            fileName: "Crafto_Bin_D1_Labels.pdf"
        )
        defer { try? FileManager.default.removeItem(at: locationPDFURL) }

        let pdfData = try Data(contentsOf: locationPDFURL)
        let pdfDoc = try #require(PDFDocument(data: pdfData))
        #expect(pdfDoc.pageCount == 1)
        let text = pdfDoc.string ?? ""
        #expect(text.contains("Glue Bottles"))
        #expect(text.contains("Bin D1"))
        #expect(!text.contains("Cold Press Watercolor Pad"))
        #expect(!text.contains("Bin D2"))
    }

    @MainActor
    @Test("UserManagementService persists and removes profile photos locally per UID without Firestore rule violations")
    func userManagementServiceLocalProfilePhotoPersistence() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("profile-photo-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let imageStore = ProfileImageFileStore(directoryURL: tempDir)
        let service = UserManagementService(profileImageStore: imageStore)
        let uid = "user-123"
        let sampleData = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])

        try await service.updateOwnProfileImage(uid: uid, imageData: sampleData)
        #expect(imageStore.loadImageData(forUID: uid) == sampleData)
        #expect(imageStore.loadImageData(forUID: "other-user") == nil)

        try await service.updateOwnProfileImage(uid: uid, imageData: nil)
        #expect(imageStore.loadImageData(forUID: uid) == nil)
    }

    @MainActor
    @Test("Product photo compression respects 1x pixel bounds and SupplyDetailViewModel surfaces cloud sync errors")
    func supplyDetailPhotoCompressionAndSyncErrorHandling() async throws {
        // Create a large high-resolution image (> 2000px) and ensure compression stays under 550 KB
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let largeImage = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1800), format: format).image { ctx in
            UIColor.systemPink.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 2400, height: 1800))
            UIColor.systemBlue.setFill()
            for idx in stride(from: 0, to: 2400, by: 24) {
                ctx.fill(CGRect(x: idx, y: 0, width: 12, height: 1800))
            }
        }

        let compressed = try #require(SupplyFormViewModel.compressedJPEGData(from: largeImage))
        #expect(compressed.count <= 550_000)
        let decodedImage = try #require(UIImage(data: compressed))
        #expect(max(decodedImage.size.width * decodedImage.scale, decodedImage.size.height * decodedImage.scale) <= 640)

        let owner = AppUser(
            uid: "user-photo",
            fullName: "Creator",
            email: "creator@example.com",
            role: .user,
            accountStatus: .active
        )
        let existingSupply = Supply(
            ownerUserId: owner.uid,
            name: "Acid-Free Mounting Tape",
            category: .decoration,
            storageLocation: "Shelf A1"
        )
        let cloudSync = MockCloudSupplySync()
        cloudSync.suppliesByOwner[owner.uid] = [existingSupply]

        let store = SupplyStore(cloudSync: cloudSync, isPreviewStore: false)
        store.handleAuthStateChange(.authenticated(owner))

        let detailVM = SupplyDetailViewModel(store: store, supplyID: existingSupply.id)
        await detailVM.uploadPhoto(image: largeImage)
        #expect(detailVM.photoError == nil)
        #expect(detailVM.supply?.imageData != nil)
        #expect(cloudSync.upsertedSupplies.last?.imageData == detailVM.supply?.imageData)

        let payload = FirestoreSupplyMapper.encode(try #require(detailVM.supply))
        let encodedBase64 = payload["imageBase64"] as? String ?? ""
        #expect(!encodedBase64.isEmpty)

        // When cloud upsert fails, SupplyDetailViewModel should surface photoError and revert local state
        cloudSync.upsertError = PermissionError.accountInactive
        await detailVM.deletePhoto()
        #expect(detailVM.photoError == PermissionError.accountInactive.localizedDescription)
        #expect(detailVM.supply?.imageData != nil)
    }

    @MainActor
    @Test("Profile image updates sync in real time to User session, AdminDashboardViewModel, and UserManagementViewModel")
    func liveProfileImageSyncAcrossUserAndAdminDashboards() async throws {
        let userService = MockUserManagementService()
        let adminUser = AppUser(
            uid: "admin-1",
            fullName: "Admin Owner",
            email: "admin@craft.app",
            role: .admin,
            accountStatus: .active
        )
        let regularUser = AppUser(
            uid: "user-1",
            fullName: "Studio Creator",
            email: "creator@craft.app",
            role: .user,
            accountStatus: .active
        )
        userService.profilesByUID = [adminUser.uid: adminUser, regularUser.uid: regularUser]
        userService.allUsers = [adminUser, regularUser]

        let adminAuth = MockAuthService()
        adminAuth.snapshot = AuthUserSnapshot(
            uid: adminUser.uid,
            email: adminUser.email,
            isEmailVerified: true,
            claimedRole: .admin
        )
        let adminSession = SessionManager(
            authService: adminAuth,
            userService: userService,
            defaults: UserDefaults(suiteName: "profile-sync-admin-\(UUID().uuidString)")!,
            startObserving: true
        )
        try await Task.sleep(for: .milliseconds(30))

        let adminDashboardVM = AdminDashboardViewModel(
            sessionManager: adminSession,
            userService: userService,
            adminService: MockAdminService()
        )
        let userManagementVM = UserManagementViewModel(
            sessionManager: adminSession,
            userService: userService
        )

        await adminDashboardVM.loadOverview()
        await userManagementVM.loadUsers()

        #expect(adminDashboardVM.users.first(where: { $0.uid == regularUser.uid })?.profileImageData == nil)
        #expect(userManagementVM.users.first(where: { $0.uid == regularUser.uid })?.profileImageData == nil)

        // Regular user updates their profile photo on their device
        let userAuth = MockAuthService()
        userAuth.snapshot = AuthUserSnapshot(
            uid: regularUser.uid,
            email: regularUser.email,
            isEmailVerified: true,
            claimedRole: .user
        )
        let userSession = SessionManager(
            authService: userAuth,
            userService: userService,
            defaults: UserDefaults(suiteName: "profile-sync-user-\(UUID().uuidString)")!,
            startObserving: true
        )
        try await Task.sleep(for: .milliseconds(30))

        let updatedPhoto = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02])
        try await userSession.updateOwnProfileImage(updatedPhoto)

        #expect(userSession.currentUser?.profileImageData == updatedPhoto)
        #expect(adminDashboardVM.users.first(where: { $0.uid == regularUser.uid })?.profileImageData == updatedPhoto)
        #expect(userManagementVM.users.first(where: { $0.uid == regularUser.uid })?.profileImageData == updatedPhoto)

        // Admin also updates and removes their own photo -> resolvedProfileImageData updates immediately
        let adminPhoto = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x09, 0x08])
        try await adminSession.updateOwnProfileImage(adminPhoto)
        #expect(adminDashboardVM.resolvedProfileImageData(for: adminUser) == adminPhoto)

        try await adminSession.updateOwnProfileImage(nil)
        #expect(adminDashboardVM.resolvedProfileImageData(for: adminUser) == nil)
    }

    @Test("Onboarding intro exposes 4 distinct pages for Dashboard, Inventory, Report, and App Logo")
    func onboardingIntroPagesAndDistinctGradients() {
        let pages = OnboardingIntroPage.allCases
        #expect(pages == [.dashboard, .inventory, .report, .logo])
        #expect(pages.count == 4)
        #expect(pages[0].badgeTitle.contains("DASHBOARD"))
        #expect(pages[1].badgeTitle.contains("INVENTORY"))
        #expect(pages[2].badgeTitle.contains("REPORT"))
        #expect(pages[3].badgeTitle.contains("CRAFTO"))

        let uniqueGradientSets = Set(pages.map { $0.gradientColors.map(\.description) })
        #expect(uniqueGradientSets.count == 4)
    }

    @Test("Appearance mode supports System, Light, and Dark color schemes")
    func appearanceModeColorSchemes() {
        #expect(AppAppearanceMode.system.preferredColorScheme == nil)
        #expect(AppAppearanceMode.light.preferredColorScheme == .light)
        #expect(AppAppearanceMode.dark.preferredColorScheme == .dark)
        #expect(AppAppearanceMode.system.interfaceStyle == .unspecified)
        #expect(AppAppearanceMode.light.interfaceStyle == .light)
        #expect(AppAppearanceMode.dark.interfaceStyle == .dark)
    }
}
