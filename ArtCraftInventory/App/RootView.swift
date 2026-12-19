import SwiftUI

/// Root coordinator view enforcing verified authentication, email verification,
/// active account status, and strict role-separated navigation.
struct RootView: View {
    @ObservedObject var store: SupplyStore
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var coordinator: AppCoordinator
    @ObservedObject var networkMonitor: NetworkMonitor

    @AppStorage("craftstock_has_seen_intro_v1") private var hasSeenIntro = false
    @AppStorage(SettingsViewModel.appearanceModeKey) private var appearanceModeRaw = AppAppearanceMode.system.rawValue
    @State private var isShowingLoginBuffer = false
    @State private var loginBufferTask: Task<Void, Never>?

    private var appearanceMode: AppAppearanceMode {
        AppAppearanceMode(rawValue: appearanceModeRaw) ?? .system
    }

    var body: some View {
        ZStack {
            Group {
                switch coordinator.rootRoute {
                case .loading:
                    loadingView
                        .transition(.opacity)

                case .authentication:
                    if !hasSeenIntro {
                        OnboardingIntroView {
                            withAnimation(.easeInOut(duration: 0.35)) {
                                hasSeenIntro = true
                            }
                        }
                        .transition(.opacity)
                    } else {
                        AuthView(sessionManager: sessionManager)
                            .transition(.opacity)
                    }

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

            if sessionManager.authState.isAuthenticated && coordinator.scenePhase != .active {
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
        .animation(.easeInOut(duration: 0.35), value: hasSeenIntro)
        .animation(.easeInOut(duration: 0.30), value: isShowingLoginBuffer)
        .animation(.easeInOut(duration: 0.25), value: networkMonitor.isConnected)
        .tint(Theme.primary)
        .preferredColorScheme(appearanceMode.preferredColorScheme)
        .onAppear {
            applyInterfaceStyle(appearanceMode.interfaceStyle)
        }
        .onChange(of: appearanceModeRaw) { _, _ in
            applyInterfaceStyle(appearanceMode.interfaceStyle)
        }
        .onChange(of: coordinator.rootRoute) { oldRoute, newRoute in
            handleRouteTransition(from: oldRoute, to: newRoute)
        }
        .onChange(of: coordinator.scenePhase) { _, newPhase in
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
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .liquidGlassCapsule(tint: Theme.blueAccent, interactive: true)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        sessionManager.unlockManually()
                    } label: {
                        Text("Resume Session")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .liquidGlassCapsule(tint: Theme.blueAccent, interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                Button("Sign Out", role: .destructive) {
                    sessionManager.signOut()
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .liquidGlassCapsule(tint: .red, interactive: true)
                .buttonStyle(.plain)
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

    private func applyInterfaceStyle(_ style: UIUserInterfaceStyle) {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}
