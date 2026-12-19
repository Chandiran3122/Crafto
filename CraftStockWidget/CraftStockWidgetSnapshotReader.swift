import Foundation

struct WidgetSupplyItem: Codable, Equatable, Hashable, Identifiable {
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

struct CraftStockWidgetSnapshot: Codable, Equatable {
    let generatedAt: Date
    let isSignedIn: Bool
    let totalSuppliesCount: Int
    let lowStockCount: Int
    let outOfStockCount: Int
    let expiringSoonCount: Int
    let expiredCount: Int
    let urgentStockItems: [WidgetSupplyItem]
    let expiringItems: [WidgetSupplyItem]

    var attentionCount: Int {
        lowStockCount + outOfStockCount
    }

    var totalExpiringAlertCount: Int {
        expiringSoonCount + expiredCount
    }

    static let appGroupID = "group.com.example.artcraft"
    static let snapshotFileName = "craftstock_widget_snapshot.json"
    static let snapshotDefaultsKey = "craftstock.widgetSnapshotData"

    static func load() -> CraftStockWidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            let fileURL = containerURL.appendingPathComponent(snapshotFileName)
            if let data = try? Data(contentsOf: fileURL),
               let decoded = try? decoder.decode(CraftStockWidgetSnapshot.self, from: data) {
                return decoded
            }
        }

        if let defaults = UserDefaults(suiteName: appGroupID),
           let data = defaults.data(forKey: snapshotDefaultsKey),
           let decoded = try? decoder.decode(CraftStockWidgetSnapshot.self, from: data) {
            return decoded
        }

        return nil
    }

    static let previewPlaceholder = CraftStockWidgetSnapshot(
        generatedAt: Date(),
        isSignedIn: true,
        totalSuppliesCount: 18,
        lowStockCount: 3,
        outOfStockCount: 1,
        expiringSoonCount: 2,
        expiredCount: 0,
        urgentStockItems: [
            WidgetSupplyItem(
                id: UUID(),
                name: "Titanium White Acrylic",
                category: "Acrylic Paint",
                quantity: 2,
                minimumStock: 6,
                stockStatus: "Low Stock",
                storageLocation: "Shelf A2",
                expirationStatus: "Expiring Soon",
                expirationDate: Calendar.current.date(byAdding: .day, value: 9, to: Date()),
                colorCode: "ACR-001",
                barcode: "",
                swatchHex: "#F5F7FA"
            ),
            WidgetSupplyItem(
                id: UUID(),
                name: "Clear Pouring Resin",
                category: "Resin",
                quantity: 0,
                minimumStock: 3,
                stockStatus: "Out of Stock",
                storageLocation: "Cabinet B",
                expirationStatus: nil,
                expirationDate: nil,
                colorCode: "RES-004",
                barcode: "",
                swatchHex: "#5AC8FA"
            )
        ],
        expiringItems: [
            WidgetSupplyItem(
                id: UUID(),
                name: "Matte Mod Podge",
                category: "Adhesives",
                quantity: 4,
                minimumStock: 2,
                stockStatus: "In Stock",
                storageLocation: "Drawer 3",
                expirationStatus: "Expiring Soon",
                expirationDate: Calendar.current.date(byAdding: .day, value: 5, to: Date()),
                colorCode: "ADH-010",
                barcode: "",
                swatchHex: "#FFD166"
            ),
            WidgetSupplyItem(
                id: UUID(),
                name: "Titanium White Acrylic",
                category: "Acrylic Paint",
                quantity: 2,
                minimumStock: 6,
                stockStatus: "Low Stock",
                storageLocation: "Shelf A2",
                expirationStatus: "Expiring Soon",
                expirationDate: Calendar.current.date(byAdding: .day, value: 9, to: Date()),
                colorCode: "ACR-001",
                barcode: "",
                swatchHex: "#F5F7FA"
            )
        ]
    )
}
