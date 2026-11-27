import Foundation

struct StockStatusMetric: Identifiable, Equatable {
    let status: StockStatus
    let productCount: Int
    let totalUnits: Int

    var id: String { status.rawValue }
}

struct StorageStatusBreakdown: Identifiable, Equatable {
    let storageLocation: String
    let status: StockStatus
    let productCount: Int
    let totalUnits: Int

    var id: String { "\(storageLocation)-\(status.rawValue)" }
}

struct StorageLocationSummary: Identifiable, Equatable {
    let storageLocation: String
    let productCount: Int
    let totalUnits: Int
    let inStockUnits: Int
    let lowStockUnits: Int
    let outOfStockCount: Int

    var id: String { storageLocation }
}

struct CategoryStorageMetric: Identifiable, Equatable {
    let category: SupplyCategory
    let inStockUnits: Int
    let lowStockUnits: Int
    let totalUnits: Int
    let capacity: Int

    var id: String { category.rawValue }

    var utilizationPercent: Int {
        guard capacity > 0 else { return 0 }
        return min(100, Int((Double(totalUnits) / Double(capacity) * 100).rounded()))
    }
}

struct TopSoldProductMetric: Identifiable, Equatable {
    let supply: Supply

    var id: UUID { supply.id }
    var unitsSold: Int { supply.stockOutTotal }
    var revenue: Double { supply.estimatedRevenue }
}

enum InventoryAnalytics {
    static func stockStatusMetrics(from supplies: [Supply]) -> [StockStatusMetric] {
        StockStatus.allCases.map { status in
            let matching = supplies.filter { $0.stockStatus == status }
            return StockStatusMetric(
                status: status,
                productCount: matching.count,
                totalUnits: matching.reduce(0) { $0 + $1.quantity }
            )
        }
    }

    static func storageLocationSummaries(from supplies: [Supply]) -> [StorageLocationSummary] {
        let grouped = Dictionary(grouping: supplies) { supply in
            let trimmed = supply.storageLocation.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "Unassigned" : trimmed
        }

        return grouped.map { location, items in
            let inStockUnits = items.filter { $0.stockStatus == .inStock }.reduce(0) { $0 + $1.quantity }
            let lowStockUnits = items.filter { $0.stockStatus == .lowStock }.reduce(0) { $0 + $1.quantity }
            let outOfStockCount = items.filter { $0.stockStatus == .outOfStock }.count
            let totalUnits = items.reduce(0) { $0 + $1.quantity }

            return StorageLocationSummary(
                storageLocation: location,
                productCount: items.count,
                totalUnits: totalUnits,
                inStockUnits: inStockUnits,
                lowStockUnits: lowStockUnits,
                outOfStockCount: outOfStockCount
            )
        }
        .sorted {
            if $0.totalUnits != $1.totalUnits {
                return $0.totalUnits > $1.totalUnits
            }
            return $0.storageLocation < $1.storageLocation
        }
    }

    static func storageStatusBreakdowns(from supplies: [Supply]) -> [StorageStatusBreakdown] {
        let summaries = storageLocationSummaries(from: supplies)
        var result: [StorageStatusBreakdown] = []

        for summary in summaries {
            let locationItems = supplies.filter {
                let trimmed = $0.storageLocation.trimmingCharacters(in: .whitespacesAndNewlines)
                return (trimmed.isEmpty ? "Unassigned" : trimmed) == summary.storageLocation
            }
            for status in [StockStatus.inStock, .lowStock, .outOfStock] {
                let matching = locationItems.filter { $0.stockStatus == status }
                guard !matching.isEmpty else { continue }
                result.append(
                    StorageStatusBreakdown(
                        storageLocation: summary.storageLocation,
                        status: status,
                        productCount: matching.count,
                        totalUnits: matching.reduce(0) { $0 + $1.quantity }
                    )
                )
            }
        }
        return result
    }

    static func categoryStorageMetrics(from supplies: [Supply]) -> [CategoryStorageMetric] {
        SupplyCategory.allCases.map { category in
            let items = supplies.filter { $0.category == category }
            let inStockUnits = items.filter { $0.stockStatus == .inStock }.reduce(0) { $0 + $1.quantity }
            let lowStockUnits = items.filter { $0.stockStatus == .lowStock }.reduce(0) { $0 + $1.quantity }
            let totalUnits = items.reduce(0) { $0 + $1.quantity }

            return CategoryStorageMetric(
                category: category,
                inStockUnits: inStockUnits,
                lowStockUnits: lowStockUnits,
                totalUnits: totalUnits,
                capacity: category.storageCapacity
            )
        }
        .sorted { $0.totalUnits > $1.totalUnits }
    }

    static func mostSoldProducts(from supplies: [Supply], limit: Int = 5) -> [TopSoldProductMetric] {
        let ranked = supplies
            .filter { $0.stockOutTotal > 0 }
            .sorted {
                if $0.stockOutTotal != $1.stockOutTotal {
                    return $0.stockOutTotal > $1.stockOutTotal
                }
                if $0.estimatedRevenue != $1.estimatedRevenue {
                    return $0.estimatedRevenue > $1.estimatedRevenue
                }
                return $0.name < $1.name
            }
            .prefix(max(0, limit))
        return ranked.map { TopSoldProductMetric(supply: $0) }
    }

    static func topSoldProduct(from supplies: [Supply]) -> TopSoldProductMetric? {
        mostSoldProducts(from: supplies, limit: 1).first
    }
}
