import Foundation
import Combine

@MainActor
final class DashboardViewModel: ObservableObject {
    @Published private(set) var totalProductCount = 0
    @Published private(set) var totalUnits = 0
    @Published private(set) var totalStockValue: Double = 0
    @Published private(set) var inStockCount = 0
    @Published private(set) var lowStockCount = 0
    @Published private(set) var outOfStockCount = 0
    @Published private(set) var monthlyStats: [MonthlyStockStat] = []
    @Published private(set) var lowStockProducts: [Supply] = []
    @Published private(set) var alertItems: [Supply] = []
    @Published private(set) var expiringItems: [Supply] = []
    @Published private(set) var recentItems: [Supply] = []
    @Published private(set) var topSoldProduct: TopSoldProductMetric?

    private let store: SupplyStore
    private var cancellables = Set<AnyCancellable>()

    init(store: SupplyStore) {
        self.store = store
        store.$supplies
            .combineLatest(store.$monthlyStats)
            .sink { [weak self] supplies, stats in
                self?.recalculate(from: supplies, stats: stats)
            }
            .store(in: &cancellables)
    }

    var formattedTotalValue: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = .appEnglish
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: totalStockValue)) ?? "$0"
    }

    private func recalculate(from supplies: [Supply], stats: [MonthlyStockStat]) {
        totalProductCount = supplies.count
        totalUnits = supplies.reduce(0) { $0 + $1.quantity }
        totalStockValue = supplies.reduce(0) { $0 + $1.totalValue }
        inStockCount = supplies.filter { $0.stockStatus == .inStock }.count
        lowStockCount = supplies.filter { $0.stockStatus == .lowStock }.count
        outOfStockCount = supplies.filter { $0.stockStatus == .outOfStock }.count
        monthlyStats = stats

        lowStockProducts = supplies
            .filter { $0.stockStatus == .lowStock }
            .sorted { $0.quantity < $1.quantity }

        alertItems = supplies
            .filter { $0.stockStatus != .inStock }
            .sorted { $0.stockStatus.severity > $1.stockStatus.severity }

        expiringItems = supplies
            .filter { $0.needsExpirationAttention }
            .sorted { ($0.expirationDate ?? .distantFuture) < ($1.expirationDate ?? .distantFuture) }

        recentItems = Array(
            supplies.sorted { $0.createdAt > $1.createdAt }.prefix(4)
        )

        topSoldProduct = InventoryAnalytics.topSoldProduct(from: supplies)
    }
}
