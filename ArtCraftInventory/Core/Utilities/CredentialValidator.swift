import Foundation

enum CredentialValidationError: LocalizedError, Equatable {
    case fullNameRequired
    case fullNameLengthInvalid
    case studioNameLengthInvalid
    case invalidProfileCharacters
    case invalidEmail
    case usernameTooShort
    case passwordTooShort
    case passwordTooLong
    case passwordNeedsLetterAndNumber
    case passwordMustDifferFromCurrent
    case passwordsDoNotMatch
    case incorrectCurrentPassword

    var errorDescription: String? {
        switch self {
        case .fullNameRequired:
            return "Please enter your full name."
        case .fullNameLengthInvalid:
            return "Full name must be between \(CredentialValidator.minimumFullNameLength) and \(CredentialValidator.maximumFullNameLength) characters."
        case .studioNameLengthInvalid:
            return "Studio name must be between \(CredentialValidator.minimumStudioNameLength) and \(CredentialValidator.maximumStudioNameLength) characters, or left blank."
        case .invalidProfileCharacters:
            return "Profile fields cannot contain line breaks or control characters."
        case .invalidEmail:
            return "Please enter a valid email address."
        case .usernameTooShort:
            return "Username must be at least \(CredentialValidator.minimumUsernameLength) characters."
        case .passwordTooShort:
            return "Password must be at least \(CredentialValidator.minimumPasswordLength) characters."
        case .passwordTooLong:
            return "Password cannot exceed \(CredentialValidator.maximumPasswordLength) characters."
        case .passwordNeedsLetterAndNumber:
            return "Password must include at least one letter and one number."
        case .passwordMustDifferFromCurrent:
            return "New password must be different from your current password."
        case .passwordsDoNotMatch:
            return "Passwords do not match."
        case .incorrectCurrentPassword:
            return "Current password is incorrect."
        }
    }
}

/// Validation rules for CraftStock account registration, login, profile updates, and password updates.
enum CredentialValidator {
    static let minimumUsernameLength = 3
    static let minimumFullNameLength = 2
    static let maximumFullNameLength = 60
    static let minimumStudioNameLength = 2
    static let maximumStudioNameLength = 60
    static let minimumPasswordLength = 6
    static let maximumPasswordLength = 128

    static func validateProfileUpdate(fullName: String, studioName: String) -> CredentialValidationError? {
        let trimmedName = fullName.trimmed
        let trimmedStudio = studioName.trimmed
        if trimmedName.isEmpty { return .fullNameRequired }
        if trimmedName.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) ||
            trimmedStudio.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
            return .invalidProfileCharacters
        }
        if trimmedName.count < minimumFullNameLength || trimmedName.count > maximumFullNameLength {
            return .fullNameLengthInvalid
        }
        if !trimmedStudio.isEmpty &&
            (trimmedStudio.count < minimumStudioNameLength || trimmedStudio.count > maximumStudioNameLength) {
            return .studioNameLengthInvalid
        }
        return nil
    }

    static func validate(username: String, password: String, confirmation: String) -> CredentialValidationError? {
        if username.trimmed.count < minimumUsernameLength { return .usernameTooShort }
        if password.count < minimumPasswordLength { return .passwordTooShort }
        let hasLetter = password.contains { $0.isLetter }
        let hasNumber = password.contains { $0.isNumber }
        if !(hasLetter && hasNumber) { return .passwordNeedsLetterAndNumber }
        if password != confirmation { return .passwordsDoNotMatch }
        return nil
    }

    static func validateSignUp(
        fullName: String,
        email: String,
        username: String,
        password: String,
        confirmation: String
    ) -> CredentialValidationError? {
        if fullName.trimmed.isEmpty { return .fullNameRequired }
        if !isValidEmail(email.trimmed) { return .invalidEmail }
        return validate(username: username, password: password, confirmation: confirmation)
    }

    /// Validation for Independent User registration (Full Name, Email, Password, Confirm Password).
    static func validateIndependentSignUp(
        fullName: String,
        email: String,
        password: String,
        confirmation: String
    ) -> CredentialValidationError? {
        if fullName.trimmed.isEmpty { return .fullNameRequired }
        if !isValidEmail(email.trimmed) { return .invalidEmail }
        return validatePasswordChange(newPassword: password, confirmation: confirmation)
    }

    static func validatePasswordChange(
        newPassword: String,
        confirmation: String
    ) -> CredentialValidationError? {
        validatePasswordChange(currentPassword: nil, newPassword: newPassword, confirmation: confirmation)
    }

    static func validatePasswordChange(
        currentPassword: String?,
        newPassword: String,
        confirmation: String
    ) -> CredentialValidationError? {
        if newPassword.count < minimumPasswordLength { return .passwordTooShort }
        if newPassword.count > maximumPasswordLength { return .passwordTooLong }
        let hasLetter = newPassword.contains { $0.isLetter }
        let hasNumber = newPassword.contains { $0.isNumber }
        if !(hasLetter && hasNumber) { return .passwordNeedsLetterAndNumber }
        if let currentPassword, !currentPassword.isEmpty, newPassword == currentPassword {
            return .passwordMustDifferFromCurrent
        }
        if newPassword != confirmation { return .passwordsDoNotMatch }
        return nil
    }

    static func isValidEmail(_ value: String) -> Bool {
        let parts = value.split(separator: "@")
        guard parts.count == 2, !parts[0].isEmpty else { return false }
        let domainParts = parts[1].split(separator: ".")
        return domainParts.count >= 2 && domainParts.allSatisfy { !$0.isEmpty }
    }
}
