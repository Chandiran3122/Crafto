import Foundation
import Combine
import SwiftUI

struct CategoryCapacityMetric: Identifiable {
    let category: SupplyCategory
    let title: String
    let currentUnits: Int
    let capacity: Int
    let stockInUnits: Int
    let stockOutUnits: Int
    let minimumStockTotal: Int
    let itemCount: Int

    var id: String { category.rawValue }

    var fillRatio: Double {
        guard capacity > 0 else { return 0 }
        return min(1.0, Double(currentUnits) / Double(capacity))
    }

    var percentage: Int {
        Int((fillRatio * 100).rounded())
    }

    var barColor: Color {
        switch percentage {
        case 75...100: return Color(red: 0.14, green: 0.69, blue: 0.48)
        case 45..<75: return Theme.blueAccent
        default: return Theme.amber
        }
    }
}

@MainActor
final class StockManagementViewModel: ObservableObject {
    @Published private(set) var categoryMetrics: [CategoryCapacityMetric] = []
    @Published private(set) var totalUnits = 0
    @Published private(set) var totalCapacity = 0
    @Published private(set) var totalStockIn = 0
    @Published private(set) var totalStockOut = 0
    @Published private(set) var supplies: [Supply] = []

    private let store: SupplyStore
    private var cancellables = Set<AnyCancellable>()

    /// Ordered to highlight Painting Supplies, Drawing Materials, Paper Products, Craft Materials, Decoration Supplies.
    private let warehouseOrder: [SupplyCategory] = [
        .painting, .drawing, .paper, .tools, .decoration
    ]

    init(store: SupplyStore) {
        self.store = store
        store.$supplies
            .sink { [weak self] supplies in
                self?.recalculate(from: supplies)
            }
            .store(in: &cancellables)
    }

    var overallCapacityPercentage: Int {
        guard totalCapacity > 0 else { return 0 }
        return min(100, Int((Double(totalUnits) / Double(totalCapacity) * 100).rounded()))
    }

    private func recalculate(from supplies: [Supply]) {
        self.supplies = supplies.sorted { $0.stockStatus.severity > $1.stockStatus.severity }
        totalUnits = supplies.reduce(0) { $0 + $1.quantity }
        totalStockIn = supplies.reduce(0) { $0 + $1.stockInTotal }
        totalStockOut = supplies.reduce(0) { $0 + $1.stockOutTotal }

        categoryMetrics = warehouseOrder.map { category in
            let items = supplies.filter { $0.category == category }
            return CategoryCapacityMetric(
                category: category,
                title: category.warehouseTitle,
                currentUnits: items.reduce(0) { $0 + $1.quantity },
                capacity: category.storageCapacity,
                stockInUnits: items.reduce(0) { $0 + $1.stockInTotal },
                stockOutUnits: items.reduce(0) { $0 + $1.stockOutTotal },
                minimumStockTotal: items.reduce(0) { $0 + $1.minimumStock },
                itemCount: items.count
            )
        }

        totalCapacity = categoryMetrics.reduce(0) { $0 + $1.capacity }
    }
}
