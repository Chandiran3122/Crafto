import Foundation
import WidgetKit

struct SnapshotSupplyItem: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let category: String
    let quantity: Int
    let minimumStock: Int
    let stockStatus: String
    let storageLocation: String
    let expirationStatus: String?
    let expirationDate: Date?
    let colorCode: String
    let barcode: String
    let swatchHex: String
}

struct WidgetInventorySnapshot: Codable, Equatable, Sendable {
    let generatedAt: Date
    let isSignedIn: Bool
    let totalSuppliesCount: Int
    let lowStockCount: Int
    let outOfStockCount: Int
    let expiringSoonCount: Int
    let expiredCount: Int
    let urgentStockItems: [SnapshotSupplyItem]
    let expiringItems: [SnapshotSupplyItem]
    let allSupplies: [SnapshotSupplyItem]

    var attentionCount: Int {
        lowStockCount + outOfStockCount
    }

    var totalExpiringAlertCount: Int {
        expiringSoonCount + expiredCount
    }

    static let signedOutEmpty = WidgetInventorySnapshot(
        generatedAt: Date(),
        isSignedIn: false,
        totalSuppliesCount: 0,
        lowStockCount: 0,
        outOfStockCount: 0,
        expiringSoonCount: 0,
        expiredCount: 0,
        urgentStockItems: [],
        expiringItems: [],
        allSupplies: []
    )
}

struct SupplyStockQueryResult: Equatable, Sendable {
    let query: String
    let matches: [SnapshotSupplyItem]
    let totalQuantity: Int
    let spokenSummary: String
}

enum StudioQuickSnapshotService {
    static let appGroupID = "group.com.example.artcraft"
    static let snapshotFileName = "craftstock_widget_snapshot.json"
    static let snapshotDefaultsKey = "craftstock.widgetSnapshotData"

    static var defaultContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    static var defaultDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    static func makeSnapshot(
        supplies: [Supply],
        isSignedIn: Bool,
        referenceDate: Date = Date()
    ) -> WidgetInventorySnapshot {
        guard isSignedIn else {
            return WidgetInventorySnapshot(
                generatedAt: referenceDate,
                isSignedIn: false,
                totalSuppliesCount: 0,
                lowStockCount: 0,
                outOfStockCount: 0,
                expiringSoonCount: 0,
                expiredCount: 0,
                urgentStockItems: [],
                expiringItems: [],
                allSupplies: []
            )
        }

        let mapped: [(supply: Supply, item: SnapshotSupplyItem)] = supplies.map { supply in
            let resolvedStatus = Supply.resolvedStatus(quantity: supply.quantity, minimumStock: supply.minimumStock)
            let expStatus = supply.expirationStatus(relativeTo: referenceDate)
            let item = SnapshotSupplyItem(
                id: supply.id,
                name: supply.name,
                category: supply.category.rawValue,
                quantity: supply.quantity,
                minimumStock: supply.minimumStock,
                stockStatus: resolvedStatus.rawValue,
                storageLocation: supply.storageLocation.trimmed.isEmpty ? "Unassigned" : supply.storageLocation.trimmed,
                expirationStatus: expStatus?.badgeTitle,
                expirationDate: supply.expirationDate,
                colorCode: supply.colorCode,
                barcode: supply.barcode,
                swatchHex: supply.swatchHex
            )
            return (supply, item)
        }

        let lowStockCount = mapped.filter { $0.item.stockStatus == StockStatus.lowStock.rawValue }.count
        let outOfStockCount = mapped.filter { $0.item.stockStatus == StockStatus.outOfStock.rawValue }.count
        let expiringSoonCount = mapped.filter { $0.item.expirationStatus == "Expiring Soon" }.count
        let expiredCount = mapped.filter { $0.item.expirationStatus == "Expired" }.count

        let urgentStockItems = mapped
            .filter {
                $0.item.stockStatus == StockStatus.outOfStock.rawValue
                    || $0.item.stockStatus == StockStatus.lowStock.rawValue
            }
            .sorted { lhs, rhs in
                if lhs.item.quantity != rhs.item.quantity {
                    return lhs.item.quantity < rhs.item.quantity
                }
                return lhs.item.name.localizedCaseInsensitiveCompare(rhs.item.name) == .orderedAscending
            }
            .prefix(6)
            .map(\.item)

        let expiringItems = mapped
            .filter {
                $0.item.expirationStatus == "Expired"
                    || $0.item.expirationStatus == "Expiring Soon"
            }
            .sorted { lhs, rhs in
                let lDate = lhs.item.expirationDate ?? .distantFuture
                let rDate = rhs.item.expirationDate ?? .distantFuture
                if lDate != rDate {
                    return lDate < rDate
                }
                return lhs.item.name.localizedCaseInsensitiveCompare(rhs.item.name) == .orderedAscending
            }
            .prefix(6)
            .map(\.item)

        let allSorted = mapped
            .map(\.item)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        return WidgetInventorySnapshot(
            generatedAt: referenceDate,
            isSignedIn: true,
            totalSuppliesCount: mapped.count,
            lowStockCount: lowStockCount,
            outOfStockCount: outOfStockCount,
            expiringSoonCount: expiringSoonCount,
            expiredCount: expiredCount,
            urgentStockItems: Array(urgentStockItems),
            expiringItems: Array(expiringItems),
            allSupplies: allSorted
        )
    }

    static func save(
        _ snapshot: WidgetInventorySnapshot,
        containerURL: URL? = defaultContainerURL,
        defaults: UserDefaults? = defaultDefaults,
        reloadWidgets: Bool = true
    ) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }

        if let containerURL {
            let fileURL = containerURL.appendingPathComponent(snapshotFileName)
            try? FileManager.default.createDirectory(at: containerURL, withIntermediateDirectories: true)
            try? data.write(to: fileURL, options: .atomic)
        }

        defaults?.set(data, forKey: snapshotDefaultsKey)

        if reloadWidgets {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func load(
        containerURL: URL? = defaultContainerURL,
        defaults: UserDefaults? = defaultDefaults
    ) -> WidgetInventorySnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let containerURL {
            let fileURL = containerURL.appendingPathComponent(snapshotFileName)
            if let data = try? Data(contentsOf: fileURL),
               let decoded = try? decoder.decode(WidgetInventorySnapshot.self, from: data) {
                return decoded
            }
        }

        if let data = defaults?.data(forKey: snapshotDefaultsKey),
           let decoded = try? decoder.decode(WidgetInventorySnapshot.self, from: data) {
            return decoded
        }

        return nil
    }

    static func querySupplies(
        matching rawQuery: String,
        in snapshot: WidgetInventorySnapshot?
    ) -> SupplyStockQueryResult {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let snapshot, snapshot.isSignedIn else {
            return SupplyStockQueryResult(
                query: query,
                matches: [],
                totalQuantity: 0,
                spokenSummary: "Sign in to CraftStock first so I can check your studio inventory."
            )
        }

        guard !query.isEmpty else {
            let totalUnits = snapshot.allSupplies.reduce(0) { $0 + $1.quantity }
            return SupplyStockQueryResult(
                query: query,
                matches: snapshot.allSupplies,
                totalQuantity: totalUnits,
                spokenSummary: "You have \(snapshot.totalSuppliesCount) supplies totaling \(totalUnits) pcs in CraftStock, with \(snapshot.attentionCount) low or out of stock."
            )
        }

        let tokens = normalizedSearchTokens(from: query)
        let matches = snapshot.allSupplies.filter { item in
            matchesItem(item, rawQuery: query, tokens: tokens)
        }

        let totalQuantity = matches.reduce(0) { $0 + $1.quantity }

        guard !matches.isEmpty else {
            return SupplyStockQueryResult(
                query: query,
                matches: [],
                totalQuantity: 0,
                spokenSummary: "I could not find any supplies matching \(query) in CraftStock."
            )
        }

        if matches.count == 1, let item = matches.first {
            return SupplyStockQueryResult(
                query: query,
                matches: matches,
                totalQuantity: totalQuantity,
                spokenSummary: "You have \(item.quantity) pcs of \(item.name) left in CraftStock (\(item.stockStatus), stored in \(item.storageLocation))."
            )
        }

        let previewList = matches
            .prefix(3)
            .map { "\($0.name) (\($0.quantity) pcs)" }
            .joined(separator: ", ")
        let remainingSuffix = matches.count > 3 ? ", plus \(matches.count - 3) more" : ""
        return SupplyStockQueryResult(
            query: query,
            matches: matches,
            totalQuantity: totalQuantity,
            spokenSummary: "You have \(totalQuantity) pcs across \(matches.count) \(query) supplies in CraftStock: \(previewList)\(remainingSuffix)."
        )
    }

    private static func normalizedSearchTokens(from query: String) -> [String] {
        let stopWords: Set<String> = ["in", "craftstock", "crafto", "the", "a", "an", "my", "supply", "supplies", "left"]
        return query
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .map { token in
                if token.count > 3 && token.hasSuffix("s") {
                    return String(token.dropLast())
                }
                return token
            }
            .filter { !$0.isEmpty && !stopWords.contains($0) }
    }

    private static func matchesItem(
        _ item: SnapshotSupplyItem,
        rawQuery: String,
        tokens: [String]
    ) -> Bool {
        if item.name.localizedCaseInsensitiveContains(rawQuery)
            || item.category.localizedCaseInsensitiveContains(rawQuery)
            || (!item.colorCode.isEmpty && item.colorCode.localizedCaseInsensitiveContains(rawQuery))
            || (!item.barcode.isEmpty && item.barcode.localizedCaseInsensitiveContains(rawQuery)) {
            return true
        }

        guard !tokens.isEmpty else { return false }
        let searchableText = "\(item.name) \(item.category) \(item.colorCode) \(item.barcode) \(item.storageLocation)".lowercased()
        return tokens.allSatisfy { searchableText.contains($0) }
    }
}
