import Foundation
import CoreSpotlight
import UniformTypeIdentifiers

enum SupplySpotlightIndexer {
    static let domainIdentifier = "com.example.artcraft.supplies"
    static let uniqueIdentifierPrefix = "craftstock-supply:"

    static func uniqueIdentifier(for supplyID: UUID) -> String {
        "\(uniqueIdentifierPrefix)\(supplyID.uuidString)"
    }

    static func supplyID(fromUniqueIdentifier identifier: String) -> UUID? {
        guard identifier.hasPrefix(uniqueIdentifierPrefix) else { return nil }
        let uuidString = String(identifier.dropFirst(uniqueIdentifierPrefix.count))
        return UUID(uuidString: uuidString)
    }

    static func searchableItem(for supply: Supply, referenceDate: Date = Date()) -> CSSearchableItem {
        let attributeSet = CSSearchableItemAttributeSet(contentType: UTType.content)
        let resolvedStatus = Supply.resolvedStatus(quantity: supply.quantity, minimumStock: supply.minimumStock)
        let location = supply.storageLocation.trimmed.isEmpty ? "Unassigned" : supply.storageLocation.trimmed

        attributeSet.title = supply.name
        attributeSet.displayName = supply.name

        var descriptionParts: [String] = [
            "\(supply.quantity) pcs",
            resolvedStatus.rawValue,
            supply.category.rawValue,
            location
        ]
        if let expStatus = supply.expirationStatus(relativeTo: referenceDate), expStatus.needsAttention {
            descriptionParts.append(expStatus.badgeTitle)
        }
        attributeSet.contentDescription = descriptionParts.joined(separator: " • ")

        var keywords = [
            supply.name,
            supply.category.rawValue,
            location,
            resolvedStatus.rawValue,
            "CraftStock",
            "Crafto"
        ]
        for extra in [supply.brand, supply.shade, supply.colorCode, supply.barcode, supply.supplierName] {
            let trimmed = extra.trimmed
            if !trimmed.isEmpty {
                keywords.append(trimmed)
            }
        }
        attributeSet.keywords = keywords
        attributeSet.identifier = supply.id.uuidString

        return CSSearchableItem(
            uniqueIdentifier: uniqueIdentifier(for: supply.id),
            domainIdentifier: domainIdentifier,
            attributeSet: attributeSet
        )
    }

    static func syncIndex(
        for supplies: [Supply],
        isSignedIn: Bool,
        index: CSSearchableIndex = .default()
    ) async {
        do {
            try await index.deleteSearchableItems(withDomainIdentifiers: [domainIdentifier])
            guard isSignedIn, !supplies.isEmpty else { return }
            let items = supplies.map { searchableItem(for: $0) }
            try await index.indexSearchableItems(items)
        } catch {
            // Spotlight indexing is best-effort and should never block app UX.
        }
    }
}
