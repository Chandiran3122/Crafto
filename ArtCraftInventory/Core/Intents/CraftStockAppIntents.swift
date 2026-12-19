import Foundation
import AppIntents
import SwiftUI

enum SupplyCategoryAppEnum: String, AppEnum, CaseIterable {
    case painting = "Painting"
    case drawing = "Drawing"
    case paper = "Paper"
    case decoration = "Decoration"
    case tools = "Tools"
    case acrylicPaint = "Acrylic Paint"
    case watercolor = "Watercolor"
    case oilPaint = "Oil Paint"
    case brushes = "Brush"
    case markers = "Marker"
    case pencils = "Pencil"
    case yarn = "Yarn"

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Supply Category")
    }

    static var caseDisplayRepresentations: [SupplyCategoryAppEnum: DisplayRepresentation] {
        [
            .painting: DisplayRepresentation(title: "Painting Supplies", subtitle: "Painting"),
            .drawing: DisplayRepresentation(title: "Drawing Supplies", subtitle: "Drawing"),
            .paper: DisplayRepresentation(title: "Paper Supplies", subtitle: "Paper"),
            .decoration: DisplayRepresentation(title: "Decoration Supplies", subtitle: "Decoration"),
            .tools: DisplayRepresentation(title: "Tools", subtitle: "Tools"),
            .acrylicPaint: DisplayRepresentation(title: "Acrylic Paints", subtitle: "Acrylic Paint"),
            .watercolor: DisplayRepresentation(title: "Watercolors", subtitle: "Watercolor"),
            .oilPaint: DisplayRepresentation(title: "Oil Paints", subtitle: "Oil Paint"),
            .brushes: DisplayRepresentation(title: "Brushes", subtitle: "Brush"),
            .markers: DisplayRepresentation(title: "Markers", subtitle: "Marker"),
            .pencils: DisplayRepresentation(title: "Pencils", subtitle: "Pencil"),
            .yarn: DisplayRepresentation(title: "Yarn", subtitle: "Yarn")
        ]
    }
}

struct SupplyAppEntity: AppEntity, Identifiable, Hashable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Craft Supply")
    }

    static var defaultQuery = SupplyEntityQuery()

    let id: UUID

    @Property(title: "Name")
    var name: String

    @Property(title: "Category")
    var category: String

    @Property(title: "Quantity")
    var quantity: Int

    @Property(title: "Status")
    var stockStatus: String

    @Property(title: "Location")
    var storageLocation: String

    init(item: SnapshotSupplyItem) {
        self.id = item.id
        self.name = item.name
        self.category = item.category
        self.quantity = item.quantity
        self.stockStatus = item.stockStatus
        self.storageLocation = item.storageLocation
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(quantity) pcs • \(stockStatus) • \(storageLocation)"
        )
    }

    static func == (lhs: SupplyAppEntity, rhs: SupplyAppEntity) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct SupplyEntityQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [SupplyAppEntity] {
        guard let snapshot = StudioQuickSnapshotService.load(), snapshot.isSignedIn else { return [] }
        let idSet = Set(identifiers)
        return snapshot.allSupplies
            .filter { idSet.contains($0.id) }
            .map(SupplyAppEntity.init(item:))
    }

    func entities(matching string: String) async throws -> [SupplyAppEntity] {
        let snapshot = StudioQuickSnapshotService.load()
        let result = StudioQuickSnapshotService.querySupplies(matching: string, in: snapshot)
        return result.matches.map(SupplyAppEntity.init(item:))
    }

    func suggestedEntities() async throws -> [SupplyAppEntity] {
        guard let snapshot = StudioQuickSnapshotService.load(), snapshot.isSignedIn else { return [] }
        return snapshot.allSupplies.prefix(12).map(SupplyAppEntity.init(item:))
    }
}

struct CheckSupplyStockIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Supply Stock"
    static var description = IntentDescription("Check how many units of a specific craft supply are left in CraftStock.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Supply", requestValueDialog: IntentDialog("Which supply would you like to check?"))
    var supply: SupplyAppEntity

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let message = "You have \(supply.quantity) pcs of \(supply.name) left in CraftStock (\(supply.stockStatus), stored in \(supply.storageLocation))."
        return .result(
            dialog: IntentDialog(stringLiteral: message),
            view: IntentStockSnippetCard(
                title: supply.name,
                subtitle: "\(supply.category) • \(supply.storageLocation)",
                quantityText: "\(supply.quantity) pcs",
                statusText: supply.stockStatus
            )
        )
    }
}

struct CheckCategoryStockIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Category Stock"
    static var description = IntentDescription("Ask how many units of a supply category are left in CraftStock.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Category", requestValueDialog: IntentDialog("Which supply category would you like to check?"))
    var category: SupplyCategoryAppEnum

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let snapshot = StudioQuickSnapshotService.load()
        let result = StudioQuickSnapshotService.querySupplies(matching: category.rawValue, in: snapshot)
        return .result(
            dialog: IntentDialog(stringLiteral: result.spokenSummary),
            view: IntentStockSnippetCard(
                title: category.rawValue,
                subtitle: "\(result.matches.count) matching items",
                quantityText: "\(result.totalQuantity) pcs",
                statusText: result.matches.isEmpty ? "No Matches" : "In Studio"
            )
        )
    }
}

struct SearchSupplyStockIntent: AppIntent {
    static var title: LocalizedStringResource = "Search Supply Stock"
    static var description = IntentDescription("Search your CraftStock inventory by product name, category, or SKU.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Supply or Category", requestValueDialog: IntentDialog("What supply or category are you looking for?"))
    var query: String

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let snapshot = StudioQuickSnapshotService.load()
        let result = StudioQuickSnapshotService.querySupplies(matching: query, in: snapshot)
        return .result(
            dialog: IntentDialog(stringLiteral: result.spokenSummary),
            view: IntentStockSnippetCard(
                title: query.isEmpty ? "All Supplies" : query,
                subtitle: "\(result.matches.count) matching items",
                quantityText: "\(result.totalQuantity) pcs",
                statusText: result.matches.first?.stockStatus ?? "CraftStock"
            )
        )
    }
}

struct CheckInventoryAlertsIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Low Stock & Expiring Supplies"
    static var description = IntentDescription("Check how many supplies are low on stock, out of stock, or expiring soon in CraftStock.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        guard let snapshot = StudioQuickSnapshotService.load(), snapshot.isSignedIn else {
            return .result(
                dialog: "Sign in to CraftStock first to check low stock and expiration alerts.",
                view: IntentStockSnippetCard(
                    title: "CraftStock Alerts",
                    subtitle: "Sign in required",
                    quantityText: "--",
                    statusText: "Signed Out"
                )
            )
        }

        let urgent = snapshot.urgentStockItems.prefix(3).map(\.name).joined(separator: ", ")
        let urgentSuffix = urgent.isEmpty ? "" : " Top items: \(urgent)."
        let dialogText = "In CraftStock you have \(snapshot.lowStockCount) low stock, \(snapshot.outOfStockCount) out of stock, and \(snapshot.totalExpiringAlertCount) expiring soon or expired supplies.\(urgentSuffix)"

        return .result(
            dialog: IntentDialog(stringLiteral: dialogText),
            view: IntentStockSnippetCard(
                title: "Studio Alerts",
                subtitle: "\(snapshot.totalExpiringAlertCount) expiring soon or expired",
                quantityText: "\(snapshot.attentionCount)",
                statusText: "Low / Out"
            )
        )
    }
}

struct OpenBarcodeScannerIntent: AppIntent {
    static var title: LocalizedStringResource = "Scan Barcode in CraftStock"
    static var description = IntentDescription("Open Crafto straight to the barcode and QR scanner.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        DeepLinkBridge.shared.enqueue(.scanner)
        return .result(dialog: "Opening the barcode scanner in CraftStock.")
    }
}

struct CraftStockShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckCategoryStockIntent(),
            phrases: [
                "How many \(\.$category) are left in \(.applicationName)",
                "How many \(\.$category) do I have in \(.applicationName)",
                "Check \(\.$category) stock in \(.applicationName)"
            ],
            shortTitle: "Check Category Stock",
            systemImageName: "paintpalette.fill"
        )
        AppShortcut(
            intent: CheckSupplyStockIntent(),
            phrases: [
                "How much \(\.$supply) is left in \(.applicationName)",
                "Check \(\.$supply) in \(.applicationName)"
            ],
            shortTitle: "Check Supply Stock",
            systemImageName: "shippingbox.fill"
        )
        AppShortcut(
            intent: CheckInventoryAlertsIntent(),
            phrases: [
                "Check low stock in \(.applicationName)",
                "What supplies are expiring soon in \(.applicationName)"
            ],
            shortTitle: "Low Stock & Expiring",
            systemImageName: "exclamationmark.triangle.fill"
        )
        AppShortcut(
            intent: OpenBarcodeScannerIntent(),
            phrases: [
                "Scan a barcode in \(.applicationName)",
                "Open barcode scanner in \(.applicationName)"
            ],
            shortTitle: "Scan Barcode",
            systemImageName: "qrcode.viewfinder"
        )
    }
}

private struct IntentStockSnippetCard: View {
    let title: String
    let subtitle: String
    let quantityText: String
    let statusText: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(statusText)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.blue.opacity(0.14), in: Capsule())
            }

            Spacer()

            Text(quantityText)
                .font(.title2.bold())
                .foregroundStyle(.primary)
        }
        .padding(14)
    }
}
