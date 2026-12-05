import PhotosUI
import SwiftUI
import UIKit

/// Backs both the Add and Edit screens so validation and mapping live in one place.
@MainActor
final class SupplyFormViewModel: ObservableObject {
    enum Mode {
        case add
        case edit(Supply)
    }

    @Published var name = ""
    @Published var category: SupplyCategory = .painting
    @Published var storageLocation = ""
    @Published var purchaseDate = Date()
    @Published var hasExpirationDate = false
    @Published var expirationDate = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()
    @Published var brand = ""
    @Published var shade = ""
    @Published var colorCode = ""
    @Published var barcode = ""
    @Published var swatchColor = Color(hex: "3B82F6")
    @Published var usageNotes = ""
    @Published var quantity = 12
    @Published var minimumStock = 8
    @Published var unitPriceText = "12.00"
    @Published var stockStatus: StockStatus = .inStock
    @Published var imageAssetName: String?
    @Published var imageData: Data?
    @Published private(set) var isLoadingPhoto = false
    @Published private(set) var hasAttemptedSave = false

    let mode: Mode
    let storageSuggestions: [String]
    let swatchPresets: [String] = ["3B82F6", "8B5CF6", "EF4444", "F97316", "F59E0B", "10B981", "06B6D4", "EC4899", "6366F1", "8B5E3C", "9AA5B1", "222222"]
    private let store: SupplyStore

    init(store: SupplyStore, mode: Mode, initialBarcode: String = "") {
        self.store = store
        self.mode = mode

        let existingZones = Set(store.supplies.map { $0.storageLocation.trimmed }).filter { !$0.isEmpty }
        let defaults: Set<String> = ["Shelf A1", "Drawer A2", "Drawer B1", "Flat File C1", "Bin D1"]
        self.storageSuggestions = Array(existingZones.union(defaults)).sorted()

        switch mode {
        case .add:
            barcode = initialBarcode.trimmed
        case .edit(let supply):
            name = supply.name
            category = supply.category
            storageLocation = supply.storageLocation
            purchaseDate = supply.purchaseDate
            if let expiry = supply.expirationDate {
                hasExpirationDate = true
                expirationDate = expiry
            }
            brand = supply.brand
            shade = supply.shade
            colorCode = supply.colorCode
            barcode = supply.barcode
            swatchColor = Color(hex: supply.swatchHex)
            usageNotes = supply.usageNotes
            quantity = supply.quantity
            minimumStock = supply.minimumStock
            unitPriceText = String(format: "%.2f", supply.unitPrice)
            stockStatus = supply.stockStatus
            imageAssetName = supply.imageAssetName
            imageData = supply.imageData
        }
    }

    func generateStudioBarcode() {
        let prefix = "CS"
        let digits = String(format: "%08d", Int.random(in: 10_000_000...99_999_999))
        barcode = "\(prefix)-\(digits)"
    }

    var previewSupply: Supply {
        Supply(
            name: name.trimmed.isEmpty ? "New Supply" : name.trimmed,
            category: category,
            storageLocation: storageLocation.trimmed,
            swatchHex: swatchColor.hexString,
            stockStatus: stockStatus,
            quantity: quantity,
            minimumStock: minimumStock,
            unitPrice: parsedUnitPrice,
            imageAssetName: imageAssetName,
            imageData: imageData
        )
    }

    var hasDisplayedImage: Bool {
        previewSupply.hasProductImage
    }

    var title: String {
        switch mode {
        case .add: return "New Product"
        case .edit: return "Edit Product"
        }
    }

    var saveButtonTitle: String {
        switch mode {
        case .add: return "Add"
        case .edit: return "Save"
        }
    }

    var nameError: String? {
        hasAttemptedSave && name.trimmed.isEmpty ? "Give your product a name." : nil
    }

    var storageError: String? {
        hasAttemptedSave && storageLocation.trimmed.isEmpty ? "Choose where this supply is stored." : nil
    }

    var parsedUnitPrice: Double {
        max(0, Double(unitPriceText.replacingOccurrences(of: ",", with: ".")) ?? 0)
    }

    var isValid: Bool {
        !name.trimmed.isEmpty && !storageLocation.trimmed.isEmpty
    }

    func syncStatusWithQuantity() {
        stockStatus = Supply.resolvedStatus(quantity: quantity, minimumStock: minimumStock)
    }

    func loadPhoto(from item: PhotosPickerItem?) async {
        guard let item else { return }
        isLoadingPhoto = true
        defer { isLoadingPhoto = false }

        do {
            guard let rawData = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: rawData) else { return }
            imageData = Self.compressedJPEGData(from: image)
            imageAssetName = nil
        } catch {
            // Keep existing image if photo transfer fails.
        }
    }

    func removePhoto() {
        imageData = nil
        imageAssetName = ""
    }

    private static func compressedJPEGData(from image: UIImage, maxDimension: CGFloat = 640) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image.jpegData(compressionQuality: 0.75) }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.76)
    }

    /// Validates and persists. Returns `true` when the sheet can be dismissed.
    func save() -> Bool {
        hasAttemptedSave = true
        guard isValid else { return false }

        switch mode {
        case .add:
            store.add(
                Supply(
                    ownerUserId: store.activeOwnerUserId ?? "",
                    name: name.trimmed,
                    category: category,
                    storageLocation: storageLocation.trimmed,
                    purchaseDate: purchaseDate,
                    expirationDate: hasExpirationDate ? expirationDate : nil,
                    brand: brand.trimmed,
                    shade: shade.trimmed,
                    colorCode: colorCode.trimmed,
                    barcode: barcode.trimmed,
                    swatchHex: swatchColor.hexString,
                    usageNotes: usageNotes.trimmed,
                    stockStatus: stockStatus,
                    quantity: quantity,
                    minimumStock: minimumStock,
                    unitPrice: parsedUnitPrice,
                    stockInTotal: quantity,
                    stockOutTotal: 0,
                    imageAssetName: imageAssetName,
                    imageData: imageData
                )
            )
        case .edit(var supply):
            let quantityDelta = quantity - supply.quantity
            if quantityDelta > 0 {
                supply.stockInTotal += quantityDelta
            } else if quantityDelta < 0 {
                supply.stockOutTotal += abs(quantityDelta)
            }
            supply.name = name.trimmed
            supply.category = category
            supply.storageLocation = storageLocation.trimmed
            supply.purchaseDate = purchaseDate
            supply.expirationDate = hasExpirationDate ? expirationDate : nil
            supply.brand = brand.trimmed
            supply.shade = shade.trimmed
            supply.colorCode = colorCode.trimmed
            supply.barcode = barcode.trimmed
            supply.swatchHex = swatchColor.hexString
            supply.usageNotes = usageNotes.trimmed
            supply.quantity = quantity
            supply.minimumStock = minimumStock
            supply.unitPrice = parsedUnitPrice
            supply.stockStatus = stockStatus
            supply.imageAssetName = imageAssetName
            supply.imageData = imageData
            store.update(supply)
        }
        return true
    }
}
