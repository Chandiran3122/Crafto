import Foundation

/// Availability of a supply before starting a new creative project.
enum StockStatus: String, Codable, CaseIterable, Identifiable {
    case inStock = "In Stock"
    case lowStock = "Low Stock"
    case outOfStock = "Out of Stock"

    var id: String { rawValue }

    /// Higher value means the item needs attention sooner.
    var severity: Int {
        switch self {
        case .inStock: return 0
        case .lowStock: return 1
        case .outOfStock: return 2
        }
    }
}
