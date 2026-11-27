import Foundation

/// Monthly stock-in vs stock-out activity point for analytics charts.
struct MonthlyStockStat: Identifiable, Hashable {
    let id = UUID()
    let month: String
    var stockIn: Int
    var stockOut: Int
}

enum MonthlyStockSample {
    static let baseline: [MonthlyStockStat] = [
        MonthlyStockStat(month: "Jan", stockIn: 84, stockOut: 52),
        MonthlyStockStat(month: "Feb", stockIn: 96, stockOut: 68),
        MonthlyStockStat(month: "Mar", stockIn: 72, stockOut: 61),
        MonthlyStockStat(month: "Apr", stockIn: 118, stockOut: 79),
        MonthlyStockStat(month: "May", stockIn: 105, stockOut: 88),
        MonthlyStockStat(month: "Jun", stockIn: 132, stockOut: 94)
    ]
}
