import Foundation

@MainActor
final class SettingsViewModel: ObservableObject {
    private let sessionManager: SessionManager

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
    }

    var currentUser: AppUser? {
        sessionManager.currentUser
    }

    var biometricName: String { sessionManager.biometricLabel }
    var biometricIcon: String { sessionManager.biometricIcon }
    var isBiometricAvailable: Bool { sessionManager.canUseBiometrics }

    var displayName: String {
        currentUser?.fullName ?? "CraftStock User"
    }

    var roleTag: String {
        guard let user = currentUser else { return "Member" }
        return "\(user.role.displayName) • \(user.accountStatus.displayName)"
    }

    var studioName: String {
        let name = currentUser?.studioName ?? ""
        return name.isEmpty ? "Personal Workspace" : name
    }

    var email: String {
        currentUser?.email ?? ""
    }

    var initials: String {
        currentUser?.initials ?? "CS"
    }

    var isAdmin: Bool {
        currentUser?.isAdmin == true
    }

    var canChangePassword: Bool {
        sessionManager.canChangePassword
    }

    var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }

    func updateProfile(fullName: String, studioName: String) async throws {
        guard !fullName.trimmed.isEmpty else {
            throw CredentialValidationError.fullNameRequired
        }
        try await sessionManager.updateOwnProfile(fullName: fullName, studioName: studioName)
    }

    func changePassword(
        currentPassword: String,
        newPassword: String,
        confirmation: String
    ) async throws {
        guard !currentPassword.isEmpty else {
            throw CredentialValidationError.incorrectCurrentPassword
        }
        if let validationError = CredentialValidator.validatePasswordChange(
            newPassword: newPassword,
            confirmation: confirmation
        ) {
            throw validationError
        }
        try await sessionManager.updatePassword(currentPassword: currentPassword, newPassword: newPassword)
    }

    func sendPasswordResetEmail() async throws -> String {
        try await sessionManager.sendPasswordResetForCurrentUser()
    }

    func lockNow() {
        sessionManager.lockForBackground()
    }

    func logout() {
        sessionManager.signOut()
    }
}
