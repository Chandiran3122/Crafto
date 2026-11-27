import Foundation

enum CredentialValidationError: LocalizedError, Equatable {
    case fullNameRequired
    case invalidEmail
    case usernameTooShort
    case passwordTooShort
    case passwordNeedsLetterAndNumber
    case passwordsDoNotMatch
    case incorrectCurrentPassword

    var errorDescription: String? {
        switch self {
        case .fullNameRequired:
            return "Please enter your full name."
        case .invalidEmail:
            return "Please enter a valid email address."
        case .usernameTooShort:
            return "Username must be at least \(CredentialValidator.minimumUsernameLength) characters."
        case .passwordTooShort:
            return "Password must be at least \(CredentialValidator.minimumPasswordLength) characters."
        case .passwordNeedsLetterAndNumber:
            return "Password must include at least one letter and one number."
        case .passwordsDoNotMatch:
            return "Passwords do not match."
        case .incorrectCurrentPassword:
            return "Current password is incorrect."
        }
    }
}

/// Validation rules for CraftStock account registration, login, and password updates.
enum CredentialValidator {
    static let minimumUsernameLength = 3
    static let minimumPasswordLength = 6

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
        if newPassword.count < minimumPasswordLength { return .passwordTooShort }
        let hasLetter = newPassword.contains { $0.isLetter }
        let hasNumber = newPassword.contains { $0.isNumber }
        if !(hasLetter && hasNumber) { return .passwordNeedsLetterAndNumber }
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
