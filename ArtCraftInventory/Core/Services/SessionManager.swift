import Foundation
import Combine

/// Central authority for Firebase session restoration, server role verification, and live account-status enforcement.
@MainActor
final class SessionManager: ObservableObject {
    @Published private(set) var authState: AuthenticationState = .loading
    @Published private(set) var isPrivacyLocked = false
    @Published var biometricsEnabled: Bool {
        didSet { defaults.set(biometricsEnabled, forKey: Self.biometricsKey) }
    }
    @Published var autoLockOnBackground: Bool {
        didSet { defaults.set(autoLockOnBackground, forKey: Self.autoLockKey) }
    }
    @Published var statusBannerMessage: String?

    let authService: AuthenticationServicing
    let userService: UserManaging
    let permissionService: PermissionService
    private let biometrics: BiometricAuthenticating
    private let defaults: UserDefaults

    private var authStateHandle: AnyObject?
    private var profileListenerHandle: AnyObject?
    private var currentClaimedRole: UserRole?

    private static let biometricsKey = "craftstock_rbac_biometrics_enabled"
    private static let autoLockKey = "craftstock_rbac_autolock_enabled"

    var isFirebaseConfigured: Bool {
        authService.isFirebaseConfigured
    }

    var currentUser: AppUser? {
        authState.currentUser
    }

    var canChangePassword: Bool {
        authService.hasPasswordProvider
    }

    var signInMethodLabel: String {
        authService.signInMethodLabel
    }

    init(
        authService: AuthenticationServicing? = nil,
        userService: UserManaging? = nil,
        permissionService: PermissionService = PermissionService(),
        biometrics: BiometricAuthenticating = BiometricService(),
        defaults: UserDefaults = .standard,
        startObserving: Bool = true
    ) {
        let resolvedAuth = authService ?? AuthenticationService()
        let resolvedUser = userService ?? UserManagementService(permissionService: permissionService)
        self.authService = resolvedAuth
        self.userService = resolvedUser
        self.permissionService = permissionService
        self.biometrics = biometrics
        self.defaults = defaults
        self.biometricsEnabled = defaults.bool(forKey: Self.biometricsKey)
        self.autoLockOnBackground = defaults.bool(forKey: Self.autoLockKey)

        if startObserving {
            observeAuthentication()
        } else {
            self.authState = .unauthenticated
        }
    }

    deinit {
        let auth = authService
        let user = userService
        let authHandle = authStateHandle
        let profileHandle = profileListenerHandle
        Task { @MainActor in
            auth.removeAuthStateObserver(authHandle)
            user.removeProfileObserver(profileHandle)
        }
    }

    // MARK: - Session Lifecycle

    func observeAuthentication() {
        authService.removeAuthStateObserver(authStateHandle)

        guard authService.isFirebaseConfigured else {
            authState = .unauthenticated
            return
        }

        authState = .loading
        authStateHandle = authService.observeAuthStateChanges { [weak self] snapshot in
            guard let self else { return }
            Task { @MainActor in
                await self.handleAuthSnapshot(snapshot)
            }
        }
    }

    func revalidateSession() async {
        guard authService.isFirebaseConfigured else {
            authState = .unauthenticated
            return
        }
        do {
            let refreshed = try await authService.reloadCurrentUser()
            await handleAuthSnapshot(refreshed)
        } catch {
            statusBannerMessage = error.localizedDescription
            await handleAuthSnapshot(authService.currentSnapshot())
        }
    }

    func applyAuthenticatedSnapshot(_ snapshot: AuthUserSnapshot) async {
        await handleAuthSnapshot(snapshot)
    }

    private func handleAuthSnapshot(_ snapshot: AuthUserSnapshot?) async {
        stopProfileListener()

        guard let snapshot else {
            currentClaimedRole = nil
            isPrivacyLocked = false
            authState = .unauthenticated
            return
        }

        do {
            // Always reload and refresh ID token claims on session restore or login.
            let verifiedSnapshot = try await authService.reloadCurrentUser() ?? snapshot
            currentClaimedRole = verifiedSnapshot.claimedRole

            if !verifiedSnapshot.isEmailVerified {
                authState = .emailVerificationRequired(
                    email: verifiedSnapshot.email,
                    uid: verifiedSnapshot.uid
                )
                return
            }

            let profile = try await userService.fetchUserProfile(
                uid: verifiedSnapshot.uid,
                claimedRole: verifiedSnapshot.claimedRole
            )

            applyVerifiedProfile(profile)
            startProfileListener(uid: verifiedSnapshot.uid, claimedRole: verifiedSnapshot.claimedRole)
        } catch {
            statusBannerMessage = error.localizedDescription
            try? authService.signOut()
            authState = .unauthenticated
        }
    }

    private func startProfileListener(uid: String, claimedRole: UserRole?) {
        stopProfileListener()
        profileListenerHandle = userService.observeUserProfile(
            uid: uid,
            claimedRole: claimedRole
        ) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let user):
                self.applyVerifiedProfile(user)
            case .failure:
                // If user record is deleted by an administrator, immediately revoke access.
                self.statusBannerMessage = "Your session is no longer active."
                self.signOut()
            }
        }
    }

    private func stopProfileListener() {
        userService.removeProfileObserver(profileListenerHandle)
        profileListenerHandle = nil
    }

    private func applyVerifiedProfile(_ user: AppUser) {
        if user.accountStatus != .active {
            // Immediately revoke access when an account is deactivated.
            stopProfileListener()
            try? authService.signOut()
            isPrivacyLocked = false
            authState = .accountDisabled(email: user.email)
            return
        }
        authState = .authenticated(user)
    }

    // MARK: - Profile & Security Actions

    func updateOwnProfile(fullName: String, studioName: String) async throws {
        let user = try permissionService.requireActiveUser(currentUser)
        try await userService.updateOwnProfile(uid: user.uid, fullName: fullName, studioName: studioName)
        var updated = user
        updated.fullName = fullName.trimmed
        updated.studioName = studioName.trimmed
        authState = .authenticated(updated)
    }

    func updateOwnProfileImage(_ imageData: Data?) async throws {
        let user = try permissionService.requireActiveUser(currentUser)
        try await userService.updateOwnProfileImage(uid: user.uid, imageData: imageData)
        var updated = user
        updated.profileImageData = imageData
        authState = .authenticated(updated)
    }

    func updatePassword(currentPassword: String, newPassword: String) async throws {
        _ = try permissionService.requireActiveUser(currentUser)
        try await authService.updatePassword(currentPassword: currentPassword, newPassword: newPassword)
    }

    func sendPasswordResetForCurrentUser() async throws -> String {
        let user = try permissionService.requireActiveUser(currentUser)
        let targetEmail = user.email.trimmed.lowercased()
        guard CredentialValidator.isValidEmail(targetEmail) else {
            throw CredentialValidationError.invalidEmail
        }
        try await authService.sendPasswordReset(email: targetEmail)
        return targetEmail
    }

    func signOut() {
        stopProfileListener()
        currentClaimedRole = nil
        isPrivacyLocked = false
        try? authService.signOut()
        authState = .unauthenticated
    }

    // MARK: - Optional Biometric Privacy Lock

    var biometricLabel: String {
        biometrics.kind.displayName
    }

    var biometricIcon: String {
        biometrics.kind.symbolName
    }

    var canUseBiometrics: Bool {
        biometrics.kind != .unavailable
    }

    func lockForBackground() {
        guard authState.isAuthenticated else { return }
        isPrivacyLocked = true
    }

    func unlockWithBiometrics() async -> Bool {
        do {
            try await biometrics.authenticate(reason: "Unlock Crafto session")
            isPrivacyLocked = false
            return true
        } catch {
            return false
        }
    }

    func unlockManually() {
        isPrivacyLocked = false
    }

    // MARK: - Testing & Preview Helper

    func setAuthStateForTesting(_ state: AuthenticationState) {
        authState = state
    }

    static func preview(role: UserRole = .user) -> SessionManager {
        let manager = SessionManager(startObserving: false)
        manager.setAuthStateForTesting(
            .authenticated(
                AppUser(
                    uid: "preview-\(role.rawValue)",
                    fullName: role == .admin ? "Studio Admin" : "Maya Lin",
                    email: role == .admin ? "admin@craftstock.app" : "maya@craftstock.app",
                    role: role,
                    accountStatus: .active,
                    studioName: "Crafto Studio"
                )
            )
        )
        return manager
    }
}
