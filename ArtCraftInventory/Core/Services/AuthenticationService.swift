import AuthenticationServices
import Foundation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

struct AuthUserSnapshot: Equatable, Sendable {
    let uid: String
    let email: String
    let isEmailVerified: Bool
    let claimedRole: UserRole?
}

struct AuthSignUpResult: Equatable, Sendable {
    let uid: String
    let email: String
    let isEmailVerified: Bool
}

enum AuthServiceError: LocalizedError, Equatable {
    case firebaseNotConfigured
    case invalidCredentials
    case emailAlreadyInUse
    case accountExistsWithDifferentCredential
    case weakPassword
    case userDisabled
    case userNotFound
    case networkUnavailable
    case requiresRecentLogin
    case verificationSendFailed
    case googleSignInCancelled
    case providerNotEnabled
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .firebaseNotConfigured:
            return "Firebase is not configured yet. Add GoogleService-Info.plist to the ArtCraftInventory target."
        case .invalidCredentials:
            return "Invalid email address or password."
        case .emailAlreadyInUse:
            return "An account with this email address already exists."
        case .accountExistsWithDifferentCredential:
            return "An account already exists with this email using a different sign-in method. Please sign in with your existing method."
        case .weakPassword:
            return "Password is too weak. Use at least 6 characters with letters and numbers."
        case .userDisabled:
            return "This account has been deactivated by an administrator."
        case .userNotFound:
            return "No account found with this email address."
        case .networkUnavailable:
            return "Network connection unavailable. Please check your internet and try again."
        case .requiresRecentLogin:
            return "Please sign out and sign back in before updating your password."
        case .verificationSendFailed:
            return "Could not send verification email right now. Please try again."
        case .googleSignInCancelled:
            return "Google sign-in was cancelled."
        case .providerNotEnabled:
            return "This authentication provider is not enabled in Firebase Authentication."
        case .unknown(let message):
            return message
        }
    }
}

@MainActor
protocol AuthenticationServicing: AnyObject {
    var isFirebaseConfigured: Bool { get }
    var hasPasswordProvider: Bool { get }
    var signInMethodLabel: String { get }
    func currentSnapshot() -> AuthUserSnapshot?
    func observeAuthStateChanges(_ handler: @escaping @MainActor (AuthUserSnapshot?) -> Void) -> AnyObject?
    func removeAuthStateObserver(_ handle: AnyObject?)
    func signUp(fullName: String, email: String, password: String) async throws -> AuthSignUpResult
    func signIn(email: String, password: String) async throws -> AuthUserSnapshot
    func signInWithGoogle() async throws -> AuthUserSnapshot
    func reloadCurrentUser() async throws -> AuthUserSnapshot?
    func sendEmailVerification() async throws
    func sendPasswordReset(email: String) async throws
    func updatePassword(currentPassword: String, newPassword: String) async throws
    func signOut() throws
}

@MainActor
final class AuthenticationService: AuthenticationServicing {
    private var isCompletingInteractiveSignIn = false

    var isFirebaseConfigured: Bool {
        FirebaseApp.app() != nil
    }

    var hasPasswordProvider: Bool {
        guard isFirebaseConfigured, let user = Auth.auth().currentUser else { return false }
        return user.providerData.contains { $0.providerID == EmailAuthProviderID }
    }

    var signInMethodLabel: String {
        guard isFirebaseConfigured, let user = Auth.auth().currentUser else {
            return "Email & Password"
        }
        if user.providerData.contains(where: { $0.providerID == EmailAuthProviderID }) {
            return "Email & Password"
        }
        if user.providerData.contains(where: { $0.providerID == AuthProviderID.google.rawValue }) {
            return "Google"
        }
        return "Email & Password"
    }

    func currentSnapshot() -> AuthUserSnapshot? {
        guard isFirebaseConfigured, let user = Auth.auth().currentUser else { return nil }
        return AuthUserSnapshot(
            uid: user.uid,
            email: user.email ?? "",
            isEmailVerified: user.isEmailVerified,
            claimedRole: nil
        )
    }

    func observeAuthStateChanges(_ handler: @escaping @MainActor (AuthUserSnapshot?) -> Void) -> AnyObject? {
        guard isFirebaseConfigured else {
            handler(nil)
            return nil
        }
        return Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let snapshot = user.map {
                AuthUserSnapshot(
                    uid: $0.uid,
                    email: $0.email ?? "",
                    isEmailVerified: $0.isEmailVerified,
                    claimedRole: nil
                )
            }
            Task { @MainActor [weak self] in
                guard let self, !self.isCompletingInteractiveSignIn else { return }
                handler(snapshot)
            }
        }
    }

    func removeAuthStateObserver(_ handle: AnyObject?) {
        guard isFirebaseConfigured, let listenerHandle = handle as? AuthStateDidChangeListenerHandle else { return }
        Auth.auth().removeStateDidChangeListener(listenerHandle)
    }

    func signUp(fullName: String, email: String, password: String) async throws -> AuthSignUpResult {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }

        let normalizedEmail = email.trimmed.lowercased()
        let cleanedName = fullName.trimmed

        do {
            let result = try await Auth.auth().createUser(withEmail: normalizedEmail, password: password)
            let user = result.user

            let profileChange = user.createProfileChangeRequest()
            profileChange.displayName = cleanedName
            try? await profileChange.commitChanges()

            // Send the verification email as soon as the Auth account exists so a
            // downstream Firestore rules failure never skips email delivery.
            try await user.sendEmailVerification()

            // Strictly assign default Independent User role and active status.
            // Never accept role or status from client UI inputs.
            let db = Firestore.firestore()
            try await db.collection("users").document(user.uid).setData([
                "uid": user.uid,
                "fullName": cleanedName,
                "email": normalizedEmail,
                "role": UserRole.user.rawValue,
                "accountStatus": AccountStatus.active.rawValue,
                "studioName": "",
                "createdAt": FieldValue.serverTimestamp()
            ])

            return AuthSignUpResult(
                uid: user.uid,
                email: normalizedEmail,
                isEmailVerified: user.isEmailVerified
            )
        } catch let error as AuthServiceError {
            throw error
        } catch {
            throw mapAuthError(error)
        }
    }

    func signIn(email: String, password: String) async throws -> AuthUserSnapshot {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }

        let normalizedEmail = email.trimmed.lowercased()
        do {
            let result = try await Auth.auth().signIn(withEmail: normalizedEmail, password: password)
            let user = result.user
            let tokenResult = try await user.getIDTokenResult(forcingRefresh: true)
            return AuthUserSnapshot(
                uid: user.uid,
                email: user.email ?? normalizedEmail,
                isEmailVerified: user.isEmailVerified,
                claimedRole: Self.parseRole(from: tokenResult.claims)
            )
        } catch {
            throw mapAuthError(error)
        }
    }

    func signInWithGoogle() async throws -> AuthUserSnapshot {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }

        isCompletingInteractiveSignIn = true
        defer { isCompletingInteractiveSignIn = false }

        do {
            let provider = OAuthProvider(providerID: .google)
            provider.scopes = ["email", "profile"]
            provider.customParameters = ["prompt": "select_account"]

            let credential = try await provider.credential(with: nil)
            let result = try await Auth.auth().signIn(with: credential)
            let user = result.user

            do {
                try await ensureUserProfileExists(for: user)
            } catch {
                try? Auth.auth().signOut()
                throw error
            }

            let tokenResult = try await user.getIDTokenResult(forcingRefresh: true)
            return AuthUserSnapshot(
                uid: user.uid,
                email: user.email ?? "",
                isEmailVerified: user.isEmailVerified,
                claimedRole: Self.parseRole(from: tokenResult.claims)
            )
        } catch let error as AuthServiceError {
            throw error
        } catch {
            throw mapAuthError(error)
        }
    }

    func reloadCurrentUser() async throws -> AuthUserSnapshot? {
        guard isFirebaseConfigured else { return nil }
        guard let user = Auth.auth().currentUser else { return nil }

        do {
            try await user.reload()
            let tokenResult = try await user.getIDTokenResult(forcingRefresh: true)
            return AuthUserSnapshot(
                uid: user.uid,
                email: user.email ?? "",
                isEmailVerified: user.isEmailVerified,
                claimedRole: Self.parseRole(from: tokenResult.claims)
            )
        } catch {
            throw mapAuthError(error)
        }
    }

    func sendEmailVerification() async throws {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }
        guard let user = Auth.auth().currentUser else { throw AuthServiceError.userNotFound }
        do {
            try await user.sendEmailVerification()
        } catch {
            throw mapAuthError(error)
        }
    }

    func sendPasswordReset(email: String) async throws {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }
        do {
            try await Auth.auth().sendPasswordReset(withEmail: email.trimmed.lowercased())
        } catch {
            throw mapAuthError(error)
        }
    }

    func updatePassword(currentPassword: String, newPassword: String) async throws {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }
        guard let user = Auth.auth().currentUser, let email = user.email else {
            throw AuthServiceError.userNotFound
        }
        do {
            let credential = EmailAuthProvider.credential(withEmail: email, password: currentPassword)
            try await user.reauthenticate(with: credential)
            try await user.updatePassword(to: newPassword)
        } catch {
            throw mapAuthError(error)
        }
    }

    func signOut() throws {
        guard isFirebaseConfigured else { return }
        try Auth.auth().signOut()
    }

    private func ensureUserProfileExists(for user: FirebaseAuth.User) async throws {
        let userRef = Firestore.firestore().collection("users").document(user.uid)
        let snapshot = try await userRef.getDocument()
        guard !snapshot.exists else { return }

        let normalizedEmail = (user.email ?? "").trimmed.lowercased()
        let emailLocalPart = normalizedEmail.split(separator: "@").first.map(String.init) ?? ""
        let rawName = (user.displayName ?? "").trimmed
        let resolvedName: String
        if !rawName.isEmpty {
            resolvedName = rawName
        } else if !emailLocalPart.isEmpty {
            resolvedName = emailLocalPart
        } else {
            resolvedName = "Crafto User"
        }

        // Strictly assign default Independent User role and active status.
        try await userRef.setData([
            "uid": user.uid,
            "fullName": resolvedName,
            "email": normalizedEmail,
            "role": UserRole.user.rawValue,
            "accountStatus": AccountStatus.active.rawValue,
            "studioName": "",
            "createdAt": FieldValue.serverTimestamp()
        ])
    }

    private static func parseRole(from claims: [String: Any]) -> UserRole? {
        if let isAdmin = claims["admin"] as? Bool, isAdmin {
            return .admin
        }
        if let rawRole = claims["role"] as? String {
            switch rawRole.lowercased() {
            case "admin": return .admin
            case "user": return .user
            default: return nil
            }
        }
        return nil
    }

    private func mapAuthError(_ error: Error) -> AuthServiceError {
        let nsError = error as NSError
        if nsError.domain == ASWebAuthenticationSessionError.errorDomain,
           nsError.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
            return .googleSignInCancelled
        }

        guard nsError.domain == AuthErrorDomain,
              let code = AuthErrorCode(rawValue: nsError.code) else {
            return .unknown(error.localizedDescription)
        }

        switch code {
        case .emailAlreadyInUse:
            return .emailAlreadyInUse
        case .accountExistsWithDifferentCredential, .credentialAlreadyInUse:
            return .accountExistsWithDifferentCredential
        case .wrongPassword, .invalidCredential, .invalidEmail:
            return .invalidCredentials
        case .userDisabled:
            return .userDisabled
        case .userNotFound:
            return .userNotFound
        case .weakPassword:
            return .weakPassword
        case .networkError:
            return .networkUnavailable
        case .requiresRecentLogin:
            return .requiresRecentLogin
        case .webContextCancelled:
            return .googleSignInCancelled
        case .operationNotAllowed:
            return .providerNotEnabled
        default:
            return .unknown(error.localizedDescription)
        }
    }
}
