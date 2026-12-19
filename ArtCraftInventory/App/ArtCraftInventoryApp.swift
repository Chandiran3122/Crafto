import SwiftUI
import UIKit
import FirebaseCore
import FirebaseAuth

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    private static var hasConfiguredFirebase = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if !Self.hasConfiguredFirebase,
           Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
            Auth.auth().languageCode = "en"
            Self.hasConfiguredFirebase = true
        }
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: "Default Configuration",
            sessionRole: connectingSceneSession.role
        )
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    private var sessionManager: SessionManager?
    private var coordinator: AppCoordinator?
    private var store: SupplyStore?
    private let networkMonitor = NetworkMonitor()

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let sessionManager = SessionManager()
        let appCoordinator = AppCoordinator(sessionManager: sessionManager)
        if windowScene.activationState == .background {
            appCoordinator.updateScenePhase(.background)
        }
        let supplyStore = SupplyStore()
        supplyStore.bind(to: sessionManager)
        _ = InventoryNotificationService.shared

        self.sessionManager = sessionManager
        self.coordinator = appCoordinator
        self.store = supplyStore

        let rootView = RootView(
            store: supplyStore,
            sessionManager: sessionManager,
            coordinator: appCoordinator,
            networkMonitor: networkMonitor
        )
        .environment(\.locale, Locale(identifier: "en_US"))

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: rootView)
        window.makeKeyAndVisible()
        self.window = window

        for context in connectionOptions.urlContexts {
            if appCoordinator.handleDeepLink(context.url) {
                continue
            }
            if FirebaseApp.app() != nil {
                _ = Auth.auth().canHandle(context.url)
            }
        }
        for activity in connectionOptions.userActivities {
            _ = appCoordinator.handleUserActivity(activity)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts {
            if coordinator?.handleDeepLink(context.url) == true {
                continue
            }
            if FirebaseApp.app() != nil {
                _ = Auth.auth().canHandle(context.url)
            }
        }
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        _ = coordinator?.handleUserActivity(userActivity)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        coordinator?.updateScenePhase(.active)
    }

    func sceneWillResignActive(_ scene: UIScene) {
        coordinator?.updateScenePhase(.inactive)
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        coordinator?.updateScenePhase(.background)
    }
}
