import Foundation
import LocalAuthentication

enum BiometricKind: Equatable {
    case unavailable, faceID, touchID, opticID

    var displayName: String {
        switch self {
        case .unavailable: return "Not Available"
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        }
    }

    var symbolName: String {
        switch self {
        case .unavailable: return "lock.fill"
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        }
    }
}

enum BiometricError: LocalizedError, Equatable {
    case unavailable, notEnrolled, lockedOut, cancelled, fallbackRequested, failed

    var errorDescription: String? {
        switch self {
        case .unavailable: return "Biometric authentication is not available on this device."
        case .notEnrolled: return "No biometrics are set up on this device. Use your studio login instead."
        case .lockedOut: return "Biometrics are locked. Use your studio login instead."
        case .cancelled: return "Authentication was cancelled."
        case .fallbackRequested: return "Fallback requested."
        case .failed: return "Biometric authentication failed. Please try again."
        }
    }
}

protocol BiometricAuthenticating {
    var kind: BiometricKind { get }
    func authenticate(reason: String) async throws
}

/// LocalAuthentication-backed Face ID / Touch ID / Optic ID.
final class BiometricService: BiometricAuthenticating {
    var kind: BiometricKind {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return .unavailable
        }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        case .opticID: return .opticID
        default: return .unavailable
        }
    }

    func authenticate(reason: String) async throws {
        let context = LAContext()
        context.localizedFallbackTitle = "Use Studio Login"

        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &policyError) else {
            throw Self.map(policyError)
        }

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: reason
            )
            if !success { throw BiometricError.failed }
        } catch let laError as LAError {
            throw Self.map(laError)
        }
    }

    private static func map(_ error: Error?) -> BiometricError {
        guard let laError = error as? LAError else { return .failed }
        switch laError.code {
        case .userCancel, .appCancel, .systemCancel: return .cancelled
        case .userFallback: return .fallbackRequested
        case .biometryNotEnrolled: return .notEnrolled
        case .biometryLockout: return .lockedOut
        case .biometryNotAvailable: return .unavailable
        default: return .failed
        }
    }
}
