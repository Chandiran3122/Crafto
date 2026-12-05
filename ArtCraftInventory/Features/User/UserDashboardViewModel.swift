import Foundation
import Combine

/// ViewModel for the Independent User Dashboard, composing `DashboardViewModel`
/// and `SessionManager` so supply metrics stay owner-isolated without duplicating logic.
@MainActor
final class UserDashboardViewModel: ObservableObject {
    @Published private(set) var currentUser: AppUser?
    @Published private(set) var isSyncing = false

    let metrics: DashboardViewModel
    private let store: SupplyStore
    private let sessionManager: SessionManager
    private var cancellables = Set<AnyCancellable>()

    init(store: SupplyStore, sessionManager: SessionManager) {
        self.store = store
        self.sessionManager = sessionManager
        self.metrics = DashboardViewModel(store: store)
        self.currentUser = sessionManager.currentUser
        self.isSyncing = store.isSyncing

        sessionManager.$authState
            .sink { [weak self] state in
                self?.currentUser = state.currentUser
            }
            .store(in: &cancellables)

        store.$isSyncing
            .sink { [weak self] syncing in
                self?.isSyncing = syncing
            }
            .store(in: &cancellables)

        metrics.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    var greetingName: String {
        currentUser?.fullName.split(separator: " ").first.map(String.init) ?? "Artist"
    }

    var totalPersonalSupplies: Int { metrics.totalProductCount }
    var inStockCount: Int { metrics.inStockCount }
    var lowStockCount: Int { metrics.lowStockCount }
    var outOfStockCount: Int { metrics.outOfStockCount }
    var recentSupplies: [Supply] { metrics.recentItems }
    var alertItems: [Supply] { metrics.alertItems }
    var expiringItems: [Supply] { metrics.expiringItems }
    var topSoldProduct: TopSoldProductMetric? { metrics.topSoldProduct }
}
