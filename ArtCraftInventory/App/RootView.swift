import SwiftUI

/// Root coordinator view enforcing verified authentication, email verification,
/// active account status, and strict role-separated navigation.
struct RootView: View {
    @ObservedObject var store: SupplyStore
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var coordinator: AppCoordinator
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Group {
                switch coordinator.rootRoute {
                case .loading:
                    loadingView
                        .transition(.opacity)

                case .authentication:
                    AuthView(sessionManager: sessionManager)
                        .transition(.opacity)

                case .emailVerification(let email):
                    EmailVerificationView(email: email, sessionManager: sessionManager)
                        .transition(.opacity)

                case .accountDisabled(let email):
                    AccountDisabledView(email: email, sessionManager: sessionManager)
                        .transition(.opacity)

                case .userFlow:
                    MainTabView(
                        store: store,
                        sessionManager: sessionManager,
                        coordinator: coordinator
                    )
                    .transition(.opacity)

                case .adminFlow:
                    AdminTabView(
                        sessionManager: sessionManager,
                        coordinator: coordinator
                    )
                    .transition(.opacity)
                }
            }

            if sessionManager.authState.isAuthenticated && sessionManager.isPrivacyLocked {
                biometricLockOverlay
            }

            if sessionManager.authState.isAuthenticated && scenePhase != .active {
                privacyShield
            }
        }
        .animation(.easeInOut(duration: 0.25), value: coordinator.rootRoute)
        .tint(Theme.primary)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background && sessionManager.autoLockOnBackground {
                sessionManager.lockForBackground()
            } else if newPhase == .active && sessionManager.authState.isAuthenticated {
                Task { await sessionManager.revalidateSession() }
            }
        }
    }

    private var loadingView: some View {
        ZStack {
            Theme.screenBackground.ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                    .tint(Theme.blueAccent)
                Text("Verifying Session...")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var biometricLockOverlay: some View {
        ZStack {
            Theme.heroGradient.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.white)
                Text("Session Locked")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)

                if sessionManager.biometricsEnabled && sessionManager.canUseBiometrics {
                    Button {
                        Task { _ = await sessionManager.unlockWithBiometrics() }
                    } label: {
                        Label(
                            "Unlock with \(sessionManager.biometricLabel)",
                            systemImage: sessionManager.biometricIcon
                        )
                        .font(.headline)
                        .foregroundStyle(Theme.blueAccent)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(.white, in: Capsule())
                    }
                } else {
                    Button {
                        sessionManager.unlockManually()
                    } label: {
                        Text("Resume Session")
                            .font(.headline)
                            .foregroundStyle(Theme.blueAccent)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(.white, in: Capsule())
                    }
                }

                Button("Sign Out", role: .destructive) {
                    sessionManager.signOut()
                }
                .foregroundStyle(.white.opacity(0.9))
                .font(.subheadline.weight(.medium))
            }
        }
    }

    /// Hides inventory contents in the app switcher snapshot.
    private var privacyShield: some View {
        ZStack {
            Theme.heroGradient.ignoresSafeArea()
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.white)
        }
    }
}
