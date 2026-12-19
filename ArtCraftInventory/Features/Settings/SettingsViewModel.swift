import Foundation
import PhotosUI
import SwiftUI
import UIKit

enum AppAppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
final class SettingsViewModel: ObservableObject {
    static let appearanceModeKey = "craftstock.appearanceMode"
    private let sessionManager: SessionManager

    @Published var isUpdatingProfileImage = false
    @Published var profileImageError: String?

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
        currentUser?.fullName ?? "Crafto User"
    }

    var studioName: String {
        let name = currentUser?.studioName ?? ""
        return name.isEmpty ? "Personal Workspace" : name
    }

    var email: String {
        currentUser?.email ?? ""
    }

    var accountStatusLabel: String {
        currentUser?.accountStatus.displayName ?? AccountStatus.active.displayName
    }

    var signInMethodLabel: String {
        sessionManager.signInMethodLabel
    }

    var memberSinceText: String {
        guard let createdAt = currentUser?.createdAt else { return "—" }
        return createdAt.englishFormatted(date: .abbreviated, time: .omitted)
    }

    var initials: String {
        currentUser?.initials ?? "CS"
    }

    var profileImageData: Data? {
        currentUser?.profileImageData
    }

    var isAdmin: Bool {
        currentUser?.isAdmin == true
    }

    var canChangePassword: Bool {
        sessionManager.canChangePassword
    }

    static let defaultMinimumStockKey = "craftstock.defaultMinimumStock"
    static let minimumDefaultStockLimit = 1
    static let maximumDefaultStockLimit = 100
    static let fallbackDefaultMinimumStock = 8

    static func normalizedDefaultMinimumStock(_ value: Int) -> Int {
        guard value > 0 else { return fallbackDefaultMinimumStock }
        return min(max(value, minimumDefaultStockLimit), maximumDefaultStockLimit)
    }

    var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }

    func updateProfile(fullName: String, studioName: String) async throws {
        if let validationError = CredentialValidator.validateProfileUpdate(
            fullName: fullName,
            studioName: studioName
        ) {
            throw validationError
        }
        try await sessionManager.updateOwnProfile(fullName: fullName, studioName: studioName)
    }

    func updateProfileImage(from item: PhotosPickerItem?) async {
        guard let item else { return }
        isUpdatingProfileImage = true
        profileImageError = nil
        defer { isUpdatingProfileImage = false }

        do {
            guard let rawData = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: rawData),
                  let compressed = Self.compressedAvatarJPEGData(from: image) else {
                profileImageError = "Unable to load the selected image."
                return
            }
            try await sessionManager.updateOwnProfileImage(compressed)
        } catch {
            profileImageError = error.localizedDescription
        }
    }

    func updateProfileImageData(_ imageData: Data?) async throws {
        isUpdatingProfileImage = true
        profileImageError = nil
        defer { isUpdatingProfileImage = false }
        do {
            try await sessionManager.updateOwnProfileImage(imageData)
        } catch {
            profileImageError = error.localizedDescription
            throw error
        }
    }

    func removeProfileImage() async {
        try? await updateProfileImageData(nil)
    }

    static func compressedAvatarJPEGData(from image: UIImage, maxDimension: CGFloat = 320) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else {
            return image.jpegData(compressionQuality: 0.72)
        }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.72)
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
            currentPassword: currentPassword,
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
