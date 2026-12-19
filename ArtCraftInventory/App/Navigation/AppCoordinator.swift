import Foundation
import Combine
import SwiftUI
import CoreSpotlight

enum InventoryDeepLinkFilter: String, Equatable {
    case lowStock
    case expiring
}

enum AppDeepLink: Equatable {
    case scanner
    case inventory(filter: InventoryDeepLinkFilter?)
    case supplyDetail(UUID)

    static let urlScheme = "craftstock"

    static let scannerURL = URL(string: "\(urlScheme)://scanner")!
    static let lowStockURL = URL(string: "\(urlScheme)://inventory?filter=lowStock")!
    static let expiringURL = URL(string: "\(urlScheme)://inventory?filter=expiring")!

    static func supplyURL(for id: UUID) -> URL {
        URL(string: "\(urlScheme)://supply/\(id.uuidString)")!
    }

    static func parse(url: URL) -> AppDeepLink? {
        guard url.scheme?.lowercased() == urlScheme else { return nil }
        let host = (url.host ?? "").lowercased()

        switch host {
        case "scanner":
            return .scanner
        case "inventory":
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let filterRaw = components?.queryItems?.first(where: { $0.name == "filter" })?.value
            let filter = filterRaw.flatMap(InventoryDeepLinkFilter.init(rawValue:))
            return .inventory(filter: filter)
        case "supply":
            let pathID = url.pathComponents.first(where: { $0 != "/" }) ?? ""
            if let uuid = UUID(uuidString: pathID) {
                return .supplyDetail(uuid)
            }
            return nil
        default:
            return nil
        }
    }

    static func parse(userActivity: NSUserActivity) -> AppDeepLink? {
        if userActivity.activityType == CSSearchableItemActionType,
           let identifier = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
           let supplyID = SupplySpotlightIndexer.supplyID(fromUniqueIdentifier: identifier) {
            return .supplyDetail(supplyID)
        }
        if let url = userActivity.webpageURL {
            return parse(url: url)
        }
        return nil
    }
}

@MainActor
final class DeepLinkBridge {
    static let shared = DeepLinkBridge()
    static let didEnqueueNotification = Notification.Name("craftstock.deepLinkEnqueued")

    private var queuedDeepLink: AppDeepLink?

    private init() {}

    func enqueue(_ deepLink: AppDeepLink) {
        queuedDeepLink = deepLink
        NotificationCenter.default.post(name: Self.didEnqueueNotification, object: nil)
    }

    func drain() -> AppDeepLink? {
        defer { queuedDeepLink = nil }
        return queuedDeepLink
    }
}

enum AdminTab: String, CaseIterable, Identifiable {
    case dashboard
    case users
    case inventory
    case logs
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .users: return "Users"
        case .inventory: return "Inventory"
        case .logs: return "Logs"
        case .profile: return "Profile"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "shield.checkered"
        case .users: return "person.2.fill"
        case .inventory: return "shippingbox.fill"
        case .logs: return "list.bullet.rectangle"
        case .profile: return "person.crop.circle.fill"
        }
    }

    var outlineIcon: String {
        switch self {
        case .dashboard: return "shield.checkered"
        case .users: return "person.2"
        case .inventory: return "shippingbox"
        case .logs: return "list.bullet.rectangle"
        case .profile: return "person.crop.circle"
        }
    }
}

/// Centralized navigation coordinator that strictly binds routes to verified `AuthenticationState` and `UserRole`.
@MainActor
final class AppCoordinator: ObservableObject {
    enum RootRoute: Equatable {
        case loading
        case authentication
        case emailVerification(email: String)
        case accountDisabled(email: String)
        case userFlow(AppUser)
        case adminFlow(AppUser)
    }

    @Published private(set) var rootRoute: RootRoute = .loading
    @Published private(set) var scenePhase: ScenePhase = .active
    @Published var selectedUserTab: AppTab = .home
    @Published var selectedAdminTab: AdminTab = .dashboard
    @Published var accessDeniedAlertMessage: String?
    @Published var pendingDeepLink: AppDeepLink?

    private let sessionManager: SessionManager
    private let permissionService: PermissionService
    private var cancellables = Set<AnyCancellable>()

    init(
        sessionManager: SessionManager,
        permissionService: PermissionService = PermissionService()
    ) {
        self.sessionManager = sessionManager
        self.permissionService = permissionService

        sessionManager.$authState
            .sink { [weak self] state in
                self?.syncRoute(with: state)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: DeepLinkBridge.didEnqueueNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                if let link = DeepLinkBridge.shared.drain() {
                    self?.pendingDeepLink = link
                }
            }
            .store(in: &cancellables)

        if let queued = DeepLinkBridge.shared.drain() {
            pendingDeepLink = queued
        }

        syncRoute(with: sessionManager.authState)
    }

    @discardableResult
    func handleDeepLink(_ url: URL) -> Bool {
        guard let deepLink = AppDeepLink.parse(url: url) else { return false }
        pendingDeepLink = deepLink
        return true
    }

    @discardableResult
    func handleUserActivity(_ userActivity: NSUserActivity) -> Bool {
        guard let deepLink = AppDeepLink.parse(userActivity: userActivity) else { return false }
        pendingDeepLink = deepLink
        return true
    }

    func consumePendingDeepLink() -> AppDeepLink? {
        defer { pendingDeepLink = nil }
        return pendingDeepLink
    }

    func updateScenePhase(_ phase: ScenePhase) {
        guard scenePhase != phase else { return }
        scenePhase = phase
    }

    func syncRoute(with state: AuthenticationState) {
        switch state {
        case .loading:
            rootRoute = .loading
        case .unauthenticated:
            selectedUserTab = .home
            selectedAdminTab = .dashboard
            rootRoute = .authentication
        case .emailVerificationRequired(let email, _):
            rootRoute = .emailVerification(email: email)
        case .accountDisabled(let email):
            rootRoute = .accountDisabled(email: email)
        case .authenticated(let user):
            guard user.isActive else {
                rootRoute = .accountDisabled(email: user.email)
                return
            }
            switch user.role {
            case .admin:
                if permissionService.canAccessAdminDashboard(for: user) {
                    rootRoute = .adminFlow(user)
                } else {
                    rootRoute = .accountDisabled(email: user.email)
                }
            case .user:
                rootRoute = .userFlow(user)
            }
        }
    }

    /// Role-guarded Admin navigation; denies any non-admin user from entering Admin destinations.
    @discardableResult
    func navigateToAdminTab(_ tab: AdminTab) -> Bool {
        guard permissionService.canAccessAdminDashboard(for: sessionManager.currentUser) else {
            accessDeniedAlertMessage = PermissionError.adminRequired.localizedDescription
            return false
        }
        selectedAdminTab = tab
        return true
    }

    @discardableResult
    func navigateToUserTab(_ tab: AppTab) -> Bool {
        guard let user = sessionManager.currentUser, user.isActive else {
            accessDeniedAlertMessage = PermissionError.unauthenticated.localizedDescription
            return false
        }
        selectedUserTab = tab
        return true
    }
}
