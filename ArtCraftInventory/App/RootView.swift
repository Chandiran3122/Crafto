import SwiftUI

/// Root coordinator view enforcing verified authentication, email verification,
/// active account status, and strict role-separated navigation.
struct RootView: View {
    @ObservedObject var store: SupplyStore
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var coordinator: AppCoordinator
    @ObservedObject var networkMonitor: NetworkMonitor
    @Environment(\.scenePhase) private var scenePhase

    @State private var isShowingLoginBuffer = false
    @State private var loginBufferTask: Task<Void, Never>?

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

            if isShowingLoginBuffer {
                LoginPaintBufferingView(duration: 5.0)
                    .transition(.opacity)
                    .zIndex(10)
            }

            if sessionManager.authState.isAuthenticated && sessionManager.isPrivacyLocked {
                biometricLockOverlay
                    .zIndex(20)
            }

            if sessionManager.authState.isAuthenticated && scenePhase != .active {
                privacyShield
                    .zIndex(30)
            }

            if !networkMonitor.isConnected {
                NetworkOfflineOverlayView {
                    networkMonitor.refreshStatus()
                }
                .transition(.opacity)
                .zIndex(40)
            }
        }
        .animation(.easeInOut(duration: 0.28), value: coordinator.rootRoute)
        .animation(.easeInOut(duration: 0.30), value: isShowingLoginBuffer)
        .animation(.easeInOut(duration: 0.25), value: networkMonitor.isConnected)
        .tint(Theme.primary)
        .onChange(of: coordinator.rootRoute) { oldRoute, newRoute in
            handleRouteTransition(from: oldRoute, to: newRoute)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background && sessionManager.autoLockOnBackground {
                sessionManager.lockForBackground()
            } else if newPhase == .active && sessionManager.authState.isAuthenticated {
                Task { await sessionManager.revalidateSession() }
            }
        }
    }

    private func handleRouteTransition(from oldRoute: AppCoordinator.RootRoute, to newRoute: AppCoordinator.RootRoute) {
        let cameFromLoginFlow: Bool
        switch oldRoute {
        case .authentication, .emailVerification:
            cameFromLoginFlow = true
        default:
            cameFromLoginFlow = false
        }

        let enteredWorkspace: Bool
        switch newRoute {
        case .userFlow, .adminFlow:
            enteredWorkspace = true
        default:
            enteredWorkspace = false
        }

        if cameFromLoginFlow && enteredWorkspace {
            loginBufferTask?.cancel()
            isShowingLoginBuffer = true
            loginBufferTask = Task {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    withAnimation(.easeOut(duration: 0.35)) {
                        isShowingLoginBuffer = false
                    }
                }
            }
        } else if !enteredWorkspace {
            loginBufferTask?.cancel()
            isShowingLoginBuffer = false
        }
    }

    private var loadingView: some View {
        ZStack {
            GlassBackdropView()
            VStack(spacing: 16) {
                CraftStockLogoView(badgeSize: 72, showTitle: false)
                ProgressView()
                    .controlSize(.regular)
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
