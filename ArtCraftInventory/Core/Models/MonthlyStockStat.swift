import Foundation

/// Monthly stock-in vs stock-out activity point for analytics charts.
struct MonthlyStockStat: Identifiable, Hashable {
    let id = UUID()
    let month: String
    var stockIn: Int
    var stockOut: Int

    /// Trailing 6-month zeroed baseline computed in English so new users start with an empty chart.
    static func emptyBaseline(endingAt referenceDate: Date = Date(), monthsCount: Int = 6) -> [MonthlyStockStat] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .appEnglish
        let formatter = DateFormatter()
        formatter.locale = .appEnglish
        formatter.dateFormat = "MMM"

        return (0..<monthsCount).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .month, value: -offset, to: referenceDate) else {
                return nil
            }
            return MonthlyStockStat(month: formatter.string(from: date), stockIn: 0, stockOut: 0)
        }
    }
}

#if DEBUG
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
#endif
