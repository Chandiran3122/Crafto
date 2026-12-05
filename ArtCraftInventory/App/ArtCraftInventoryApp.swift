import SwiftUI
import FirebaseCore
import FirebaseAuth

@main
struct ArtCraftInventoryApp: App {
    @StateObject private var sessionManager: SessionManager
    @StateObject private var coordinator: AppCoordinator
    @StateObject private var store: SupplyStore
    @StateObject private var networkMonitor = NetworkMonitor()

    init() {
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil,
           FirebaseApp.app() == nil {
            FirebaseApp.configure()
            Auth.auth().languageCode = "en"
        }

        let session = SessionManager()
        let appCoordinator = AppCoordinator(sessionManager: session)
        let supplyStore = SupplyStore()
        supplyStore.bind(to: session)
        _ = InventoryNotificationService.shared

        _sessionManager = StateObject(wrappedValue: session)
        _coordinator = StateObject(wrappedValue: appCoordinator)
        _store = StateObject(wrappedValue: supplyStore)
    }

    var body: some Scene {
        WindowGroup {
            RootView(
                store: store,
                sessionManager: sessionManager,
                coordinator: coordinator,
                networkMonitor: networkMonitor
            )
            .environment(\.locale, Locale(identifier: "en_US"))
            .onOpenURL { url in
                if FirebaseApp.app() != nil {
                    _ = Auth.auth().canHandle(url)
                }
            }
        }
    }
}
