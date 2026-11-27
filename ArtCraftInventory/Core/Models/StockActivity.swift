import Foundation

enum StockActivityKind: String, Codable {
    case stockIn = "Stock In"
    case stockOut = "Stock Out"
    case added = "Added"
    case removed = "Removed"
}

/// Audit log entry for inventory stock movements.
struct StockActivity: Identifiable, Codable, Hashable {
    let id: UUID
    let supplyName: String
    let kind: StockActivityKind
    let delta: Int
    let resultingQuantity: Int
    let timestamp: Date

    init(
        id: UUID = UUID(),
        supplyName: String,
        kind: StockActivityKind,
        delta: Int,
        resultingQuantity: Int,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.supplyName = supplyName
        self.kind = kind
        self.delta = delta
        self.resultingQuantity = resultingQuantity
        self.timestamp = timestamp
    }

    var deltaLabel: String {
        switch kind {
        case .stockIn, .added:
            return "+\(abs(delta))"
        case .stockOut:
            return "-\(abs(delta))"
        case .removed:
            return "Deleted"
        }
    }
}
