import Foundation
import FirebaseCore
import FirebaseFirestore

enum FirestoreSupplyMapper {
    static func encode(_ supply: Supply) -> [String: Any] {
        var payload: [String: Any] = [
            "supplyId": supply.supplyId,
            "ownerUserId": supply.ownerUserId,
            "supplyName": supply.name,
            "name": supply.name,
            "category": supply.category.rawValue,
            "brand": supply.brand,
            "shade": supply.shade,
            "colorCode": supply.colorCode,
            "barcode": supply.barcode,
            "supplierName": supply.supplierName,
            "reorderURL": supply.reorderURL,
            "swatchHex": supply.swatchHex,
            "usageNotes": supply.usageNotes,
            "quantity": supply.quantity,
            "minimumStock": supply.minimumStock,
            "unitPrice": supply.unitPrice,
            "stockInTotal": supply.stockInTotal,
            "stockOutTotal": supply.stockOutTotal,
            "storageLocation": supply.storageLocation,
            "purchaseDate": Timestamp(date: supply.purchaseDate),
            "stockStatus": supply.stockStatus.rawValue,
            "createdAt": Timestamp(date: supply.createdAt),
            "updatedAt": Timestamp(date: supply.updatedAt)
        ]

        if let imageAssetName = supply.imageAssetName {
            payload["imageAssetName"] = imageAssetName
        }
        if let expirationDate = supply.expirationDate {
            payload["expirationDate"] = Timestamp(date: expirationDate)
        } else {
            payload["expirationDate"] = FieldValue.delete()
        }
        if let imageData = supply.imageData, imageData.count <= 700_000 {
            payload["imageBase64"] = imageData.base64EncodedString()
        } else {
            payload["imageBase64"] = ""
        }

        return payload
    }

    static func decode(documentID: String, data: [String: Any]) -> Supply? {
        let id = UUID(uuidString: (data["supplyId"] as? String) ?? documentID) ?? UUID()
        guard let ownerUserId = data["ownerUserId"] as? String else { return nil }
        let name = (data["supplyName"] as? String) ?? (data["name"] as? String) ?? ""
        guard !name.isEmpty else { return nil }

        let categoryRaw = data["category"] as? String ?? SupplyCategory.tools.rawValue
        let category = SupplyCategory(rawValue: categoryRaw) ?? .tools

        let storageLocation = data["storageLocation"] as? String ?? ""
        let purchaseDate = (data["purchaseDate"] as? Timestamp)?.dateValue() ?? Date()
        let expirationDate = (data["expirationDate"] as? Timestamp)?.dateValue()
        let brand = data["brand"] as? String ?? ""
        let shade = data["shade"] as? String ?? ""
        let colorCode = data["colorCode"] as? String ?? ""
        let barcode = data["barcode"] as? String ?? ""
        let supplierName = data["supplierName"] as? String ?? ""
        let reorderURL = data["reorderURL"] as? String ?? ""
        let swatchHex = data["swatchHex"] as? String ?? "5B4DF0"
        let usageNotes = data["usageNotes"] as? String ?? ""

        let quantity = data["quantity"] as? Int ?? 0
        let minimumStock = data["minimumStock"] as? Int ?? 8
        let unitPrice = data["unitPrice"] as? Double ?? 0
        let stockInTotal = data["stockInTotal"] as? Int ?? quantity
        let stockOutTotal = data["stockOutTotal"] as? Int ?? 0

        let statusRaw = data["stockStatus"] as? String ?? StockStatus.inStock.rawValue
        let stockStatus = StockStatus(rawValue: statusRaw) ?? Supply.resolvedStatus(quantity: quantity, minimumStock: minimumStock)

        let imageAssetName = data["imageAssetName"] as? String
        let imageData = (data["imageBase64"] as? String).flatMap { $0.isEmpty ? nil : Data(base64Encoded: $0) }

        let createdAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? Date()
        let updatedAt = (data["updatedAt"] as? Timestamp)?.dateValue() ?? createdAt

        return Supply(
            id: id,
            ownerUserId: ownerUserId,
            name: name,
            category: category,
            storageLocation: storageLocation,
            purchaseDate: purchaseDate,
            expirationDate: expirationDate,
            brand: brand,
            shade: shade,
            colorCode: colorCode,
            barcode: barcode,
            supplierName: supplierName,
            reorderURL: reorderURL,
            swatchHex: swatchHex,
            usageNotes: usageNotes,
            stockStatus: stockStatus,
            quantity: quantity,
            minimumStock: minimumStock,
            unitPrice: unitPrice,
            stockInTotal: stockInTotal,
            stockOutTotal: stockOutTotal,
            imageAssetName: imageAssetName,
            imageData: imageData,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

@MainActor
protocol UserSupplySyncing: AnyObject {
    func observeSupplies(
        forOwnerUID uid: String,
        onChange: @escaping @MainActor (Result<[Supply], Error>) -> Void
    ) -> AnyObject?
    func stopObserving(_ handle: AnyObject?)
    func upsert(_ supply: Supply) async throws
    func delete(supplyID: UUID) async throws
}

/// Firestore repository that strictly isolates supply queries to `ownerUserId == uid`.
@MainActor
final class FirestoreSupplyRepository: UserSupplySyncing {
    private var collection: CollectionReference {
        Firestore.firestore().collection("supplies")
    }

    func observeSupplies(
        forOwnerUID uid: String,
        onChange: @escaping @MainActor (Result<[Supply], Error>) -> Void
    ) -> AnyObject? {
        guard FirebaseApp.app() != nil, !uid.isEmpty else { return nil }

        return collection
            .whereField("ownerUserId", isEqualTo: uid)
            .addSnapshotListener { snapshot, error in
                if let error {
                    Task { @MainActor in onChange(.failure(error)) }
                    return
                }
                guard let snapshot else { return }
                let items = snapshot.documents
                    .compactMap { FirestoreSupplyMapper.decode(documentID: $0.documentID, data: $0.data()) }
                    .sorted { $0.createdAt > $1.createdAt }
                Task { @MainActor in onChange(.success(items)) }
            }
    }

    func stopObserving(_ handle: AnyObject?) {
        (handle as? ListenerRegistration)?.remove()
    }

    func upsert(_ supply: Supply) async throws {
        guard FirebaseApp.app() != nil else { return }
        guard !supply.ownerUserId.isEmpty else {
            throw PermissionError.ownershipRequired
        }
        let payload = FirestoreSupplyMapper.encode(supply)
        try await collection.document(supply.supplyId).setData(payload, merge: true)
    }

    func delete(supplyID: UUID) async throws {
        guard FirebaseApp.app() != nil else { return }
        try await collection.document(supplyID.uuidString).delete()
    }
}
