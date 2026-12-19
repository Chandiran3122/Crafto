import Foundation

struct ProjectKitIngredient: Identifiable, Codable, Hashable {
    var id: UUID
    var supplyID: UUID
    var supplyNameSnapshot: String
    var quantityRequired: Int

    init(
        id: UUID = UUID(),
        supplyID: UUID,
        supplyNameSnapshot: String,
        quantityRequired: Int = 1
    ) {
        self.id = id
        self.supplyID = supplyID
        self.supplyNameSnapshot = supplyNameSnapshot
        self.quantityRequired = max(1, quantityRequired)
    }
}

struct ProjectKitMissingItem: Identifiable, Hashable {
    let ingredient: ProjectKitIngredient
    let available: Int
    let shortage: Int

    var id: UUID { ingredient.id }
}

/// Reusable craft project recipe linking multiple inventory supplies with required quantities.
struct ProjectKit: Identifiable, Codable, Hashable {
    var id: UUID
    var ownerUserId: String
    var name: String
    var category: SupplyCategory
    var notes: String
    var estimatedCraftMinutes: Int
    var timesCrafted: Int
    var ingredients: [ProjectKitIngredient]
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        ownerUserId: String = "",
        name: String,
        category: SupplyCategory = .painting,
        notes: String = "",
        estimatedCraftMinutes: Int = 45,
        timesCrafted: Int = 0,
        ingredients: [ProjectKitIngredient] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.name = name
        self.category = category
        self.notes = notes
        self.estimatedCraftMinutes = max(5, estimatedCraftMinutes)
        self.timesCrafted = max(0, timesCrafted)
        self.ingredients = ingredients
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    func availableQuantity(for ingredient: ProjectKitIngredient, in supplies: [Supply]) -> Int {
        supplies.first(where: { $0.id == ingredient.supplyID })?.quantity ?? 0
    }

    func displayName(for ingredient: ProjectKitIngredient, in supplies: [Supply]) -> String {
        supplies.first(where: { $0.id == ingredient.supplyID })?.name ?? ingredient.supplyNameSnapshot
    }

    /// Maximum complete kits that can be crafted with current stock.
    func craftableCount(using supplies: [Supply]) -> Int {
        guard !ingredients.isEmpty else { return 0 }
        return ingredients.map { ingredient in
            let available = availableQuantity(for: ingredient, in: supplies)
            return available / max(1, ingredient.quantityRequired)
        }.min() ?? 0
    }

    func canCraft(count: Int = 1, using supplies: [Supply]) -> Bool {
        count > 0 && craftableCount(using: supplies) >= count
    }

    func missingIngredients(using supplies: [Supply], forKitCount count: Int = 1) -> [ProjectKitMissingItem] {
        let targetCount = max(1, count)
        return ingredients.compactMap { ingredient in
            let required = max(1, ingredient.quantityRequired) * targetCount
            let available = availableQuantity(for: ingredient, in: supplies)
            guard available < required else { return nil }
            return ProjectKitMissingItem(
                ingredient: ingredient,
                available: available,
                shortage: required - available
            )
        }
    }

    func materialCost(using supplies: [Supply]) -> Double {
        ingredients.reduce(0) { total, ingredient in
            let unitPrice = supplies.first(where: { $0.id == ingredient.supplyID })?.unitPrice ?? 0
            return total + (unitPrice * Double(max(1, ingredient.quantityRequired)))
        }
    }

    func shareText(using supplies: [Supply]) -> String {
        let cost = String(format: "$%.2f", materialCost(using: supplies))
        var lines = [
            "Crafto Project Kit: \(name)",
            "Category: \(category.rawValue) • ~\(estimatedCraftMinutes) min • Est. Cost: \(cost)/kit"
        ]
        if ingredients.isEmpty {
            lines.append("Materials: None listed")
        } else {
            lines.append("Materials:")
            for ingredient in ingredients {
                let title = displayName(for: ingredient, in: supplies)
                let available = availableQuantity(for: ingredient, in: supplies)
                lines.append("• \(ingredient.quantityRequired)× \(title) (In stock: \(available))")
            }
        }
        if !notes.trimmed.isEmpty {
            lines.append("Notes: \(notes.trimmed)")
        }
        return lines.joined(separator: "\n")
    }
}
