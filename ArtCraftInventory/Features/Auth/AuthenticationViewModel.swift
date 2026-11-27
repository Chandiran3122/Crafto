import Foundation
import Combine

@MainActor
final class AuthenticationViewModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case login = "Log In"
        case register = "Sign Up"

        var id: String { rawValue }
    }

    @Published var mode: Mode = .login
    @Published var fullName = ""
    @Published var email = ""
    @Published var password = ""
    @Published var confirmPassword = ""

    @Published var isSubmitting = false
    @Published var errorMessage: String?
    @Published var infoMessage: String?

    private let sessionManager: SessionManager
    private let authService: AuthenticationServicing

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        self.authService = sessionManager.authService
    }

    var isFirebaseConfigured: Bool {
        sessionManager.isFirebaseConfigured
    }

    var isPrimaryActionDisabled: Bool {
        if isSubmitting { return true }
        switch mode {
        case .login:
            return email.trimmed.isEmpty || password.isEmpty
        case .register:
            return fullName.trimmed.isEmpty
                || email.trimmed.isEmpty
                || password.isEmpty
                || confirmPassword.isEmpty
        }
    }

    func switchMode(to newMode: Mode) {
        guard mode != newMode else { return }
        mode = newMode
        errorMessage = nil
        infoMessage = nil
        password = ""
        confirmPassword = ""
    }

    func submit() async {
        errorMessage = nil
        infoMessage = nil

        switch mode {
        case .login:
            await signIn()
        case .register:
            await signUp()
        }
    }

    func signIn() async {
        let cleanedEmail = email.trimmed.lowercased()
        guard CredentialValidator.isValidEmail(cleanedEmail) else {
            errorMessage = CredentialValidationError.invalidEmail.localizedDescription
            return
        }
        guard !password.isEmpty else {
            errorMessage = "Please enter your password."
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let snapshot = try await authService.signIn(email: cleanedEmail, password: password)
            password = ""
            await sessionManager.applyAuthenticatedSnapshot(snapshot)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signInWithGoogle() async {
        errorMessage = nil
        infoMessage = nil

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let snapshot = try await authService.signInWithGoogle()
            password = ""
            confirmPassword = ""
            await sessionManager.applyAuthenticatedSnapshot(snapshot)
        } catch let error as AuthServiceError where error == .googleSignInCancelled {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signUp() async {
        if let validationError = CredentialValidator.validateIndependentSignUp(
            fullName: fullName,
            email: email,
            password: password,
            confirmation: confirmPassword
        ) {
            errorMessage = validationError.localizedDescription
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let result = try await authService.signUp(
                fullName: fullName,
                email: email,
                password: password
            )
            password = ""
            confirmPassword = ""
            infoMessage = "Verification email sent to \(result.email). Please verify your email to continue."
            await sessionManager.revalidateSession()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func sendPasswordReset(to targetEmail: String? = nil) async {
        errorMessage = nil
        infoMessage = nil

        let cleanedEmail = (targetEmail ?? email).trimmed.lowercased()
        guard CredentialValidator.isValidEmail(cleanedEmail) else {
            errorMessage = "Enter your account email address first to reset your password."
            return
        }

        email = cleanedEmail
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await authService.sendPasswordReset(email: cleanedEmail)
            infoMessage = "Password reset email sent to \(cleanedEmail). Check your inbox to verify and set a new password."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
