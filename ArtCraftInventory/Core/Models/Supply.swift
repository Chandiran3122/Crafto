import Foundation

/// A single art or craft material tracked in the CraftStock inventory.
struct Supply: Identifiable, Codable, Hashable {
    let id: UUID
    var ownerUserId: String
    var name: String
    var category: SupplyCategory
    var storageLocation: String
    var purchaseDate: Date
    var expirationDate: Date?
    var brand: String
    var shade: String
    var colorCode: String
    var barcode: String
    var supplierName: String
    var reorderURL: String
    /// Hex string (RRGGBB) used to render a colour swatch and thumbnail accent.
    var swatchHex: String
    var usageNotes: String
    var stockStatus: StockStatus
    var quantity: Int
    var minimumStock: Int
    var unitPrice: Double
    var stockInTotal: Int
    var stockOutTotal: Int
    var imageAssetName: String?
    var imageData: Data?
    let createdAt: Date
    var updatedAt: Date

    var supplyId: String { id.uuidString }

    enum CodingKeys: String, CodingKey {
        case id, ownerUserId, name, category, storageLocation, purchaseDate, expirationDate, brand, shade, colorCode, barcode
        case supplierName, reorderURL
        case swatchHex, usageNotes, stockStatus, quantity, minimumStock, unitPrice
        case stockInTotal, stockOutTotal, imageAssetName, imageData, createdAt, updatedAt
    }

    init(
        id: UUID = UUID(),
        ownerUserId: String = "",
        name: String,
        category: SupplyCategory,
        storageLocation: String,
        purchaseDate: Date = Date(),
        expirationDate: Date? = nil,
        brand: String = "",
        shade: String = "",
        colorCode: String = "",
        barcode: String = "",
        supplierName: String = "",
        reorderURL: String = "",
        swatchHex: String = "5B4DF0",
        usageNotes: String = "",
        stockStatus: StockStatus = .inStock,
        quantity: Int = 12,
        minimumStock: Int = 8,
        unitPrice: Double = 12.00,
        stockInTotal: Int = 16,
        stockOutTotal: Int = 4,
        imageAssetName: String? = nil,
        imageData: Data? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.name = name
        self.category = category
        self.storageLocation = storageLocation
        self.purchaseDate = purchaseDate
        self.expirationDate = expirationDate
        self.brand = brand
        self.shade = shade
        self.colorCode = colorCode
        self.barcode = barcode
        self.supplierName = supplierName
        self.reorderURL = reorderURL
        self.swatchHex = swatchHex
        self.usageNotes = usageNotes
        self.stockStatus = stockStatus
        self.quantity = max(0, quantity)
        self.minimumStock = max(0, minimumStock)
        self.unitPrice = max(0, unitPrice)
        self.stockInTotal = max(0, stockInTotal)
        self.stockOutTotal = max(0, stockOutTotal)
        self.imageAssetName = imageAssetName
        self.imageData = imageData
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        ownerUserId = try container.decodeIfPresent(String.self, forKey: .ownerUserId) ?? ""
        name = try container.decode(String.self, forKey: .name)
        category = try container.decode(SupplyCategory.self, forKey: .category)
        storageLocation = try container.decode(String.self, forKey: .storageLocation)
        purchaseDate = try container.decode(Date.self, forKey: .purchaseDate)
        expirationDate = try container.decodeIfPresent(Date.self, forKey: .expirationDate)
        brand = try container.decodeIfPresent(String.self, forKey: .brand) ?? ""
        shade = try container.decodeIfPresent(String.self, forKey: .shade) ?? ""
        colorCode = try container.decodeIfPresent(String.self, forKey: .colorCode) ?? ""
        barcode = try container.decodeIfPresent(String.self, forKey: .barcode) ?? ""
        supplierName = try container.decodeIfPresent(String.self, forKey: .supplierName) ?? ""
        reorderURL = try container.decodeIfPresent(String.self, forKey: .reorderURL) ?? ""
        swatchHex = try container.decodeIfPresent(String.self, forKey: .swatchHex) ?? "5B4DF0"
        usageNotes = try container.decodeIfPresent(String.self, forKey: .usageNotes) ?? ""
        stockStatus = try container.decodeIfPresent(StockStatus.self, forKey: .stockStatus) ?? .inStock
        quantity = try container.decodeIfPresent(Int.self, forKey: .quantity) ?? (stockStatus == .outOfStock ? 0 : (stockStatus == .lowStock ? 4 : 15))
        minimumStock = try container.decodeIfPresent(Int.self, forKey: .minimumStock) ?? 8
        unitPrice = try container.decodeIfPresent(Double.self, forKey: .unitPrice) ?? 12.00
        stockInTotal = try container.decodeIfPresent(Int.self, forKey: .stockInTotal) ?? 16
        stockOutTotal = try container.decodeIfPresent(Int.self, forKey: .stockOutTotal) ?? 4
        imageAssetName = try container.decodeIfPresent(String.self, forKey: .imageAssetName)
        imageData = try container.decodeIfPresent(Data.self, forKey: .imageData)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}

extension Supply {
    var totalValue: Double {
        Double(quantity) * unitPrice
    }

    var estimatedRevenue: Double {
        Double(stockOutTotal) * unitPrice
    }

    /// Resolves the catalog asset name unless explicitly cleared (`""`).
    var effectiveImageAssetName: String? {
        if let imageAssetName {
            return imageAssetName.isEmpty ? nil : imageAssetName
        }
        return Self.defaultImageAssetName(for: name)
    }

    var hasProductImage: Bool {
        imageData != nil || effectiveImageAssetName != nil
    }

    static func defaultImageAssetName(for productName: String) -> String? {
        switch productName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "watercolor paint set": return "product_watercolor_paint"
        case "acrylic paint": return "product_acrylic_paint"
        case "paint brushes": return "product_paint_brushes"
        case "sketch pens": return "product_sketch_pens"
        case "color pencils": return "product_color_pencils"
        case "canvas sheets": return "product_canvas_sheets"
        case "craft paper": return "product_craft_paper"
        case "glue bottles": return "product_glue_bottles"
        case "scissors": return "product_scissors"
        case "glitter": return "product_glitter"
        case "metallic foil flakes": return "product_metallic_foil"
        default: return nil
        }
    }

    /// Computes consistent status from numeric quantity & minimum threshold.
    static func resolvedStatus(quantity: Int, minimumStock: Int) -> StockStatus {
        if quantity <= 0 { return .outOfStock }
        if quantity <= minimumStock { return .lowStock }
        return .inStock
    }

    /// Value encoded into a Code 128 linear barcode label (prefers explicit barcode, then SKU, then short ID).
    var preferredLinearBarcodeValue: String {
        let trimmedBarcode = barcode.trimmed
        if !trimmedBarcode.isEmpty { return trimmedBarcode }
        let trimmedSKU = colorCode.trimmed
        if !trimmedSKU.isEmpty { return trimmedSKU }
        return String(supplyId.prefix(8)).uppercased()
    }

    /// Suggested restock quantity to bring inventory back to 2x minimum threshold.
    var suggestedReorderQuantity: Int {
        max(1, minimumStock * 2 - quantity)
    }

    /// Validated HTTP(S) purchase link for one-tap restocking.
    var resolvedReorderURL: URL? {
        let trimmed = reorderURL.trimmed
        guard !trimmed.isEmpty, !trimmed.contains(where: { $0.isWhitespace }) else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : (trimmed.contains(".") ? "https://\(trimmed)" : trimmed)
        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }

    /// Case-insensitive match against name, shade, brand, category, colour code, barcode, storage, and supplier.
    func matches(searchQuery query: String) -> Bool {
        [name, shade, brand, colorCode, barcode, storageLocation, supplierName, category.rawValue].contains {
            $0.localizedCaseInsensitiveContains(query)
        }
    }

    /// Formatted English summary used when sharing an existing product from inventory.
    var shareSummaryText: String {
        var lines: [String] = [
            "Crafto Product: \(name)",
            "Category: \(category.rawValue)"
        ]
        if !brand.trimmed.isEmpty {
            lines.append("Brand: \(brand.trimmed)")
        }
        if !shade.trimmed.isEmpty {
            lines.append("Shade: \(shade.trimmed)")
        }
        if !colorCode.trimmed.isEmpty {
            lines.append("SKU: \(colorCode.trimmed)")
        }
        if !barcode.trimmed.isEmpty {
            lines.append("Barcode: \(barcode.trimmed)")
        }
        lines.append("Quantity: \(quantity) pcs (\(stockStatus.rawValue))")
        lines.append("Unit Price: $\(String(format: "%.2f", unitPrice))")
        lines.append("Total Value: $\(String(format: "%.2f", totalValue))")
        if !storageLocation.trimmed.isEmpty {
            lines.append("Storage Location: \(storageLocation.trimmed)")
        }
        if !supplierName.trimmed.isEmpty {
            lines.append("Supplier: \(supplierName.trimmed)")
        }
        if let url = resolvedReorderURL {
            lines.append("Reorder Link: \(url.absoluteString)")
        }
        if let expirationDate {
            lines.append("Expires: \(expirationDate.englishFormatted(date: .abbreviated, time: .omitted))")
        }
        if !usageNotes.trimmed.isEmpty {
            lines.append("Notes: \(usageNotes.trimmed)")
        }
        return lines.joined(separator: "\n")
    }
}
