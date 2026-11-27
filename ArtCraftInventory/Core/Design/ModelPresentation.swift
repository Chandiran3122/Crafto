import SwiftUI

/// UI-only presentation details for domain models. Keeps the models free of SwiftUI.
extension SupplyCategory {
    var icon: String {
        switch self {
        case .painting: return "paintpalette.fill"
        case .drawing: return "pencil.and.outline"
        case .paper: return "doc.on.doc.fill"
        case .decoration: return "sparkles"
        case .tools: return "scissors"
        }
    }

    var warehouseTitle: String {
        switch self {
        case .painting: return "Painting Supplies"
        case .drawing: return "Drawing Materials"
        case .paper: return "Paper Products"
        case .decoration: return "Decoration Supplies"
        case .tools: return "Craft Materials"
        }
    }

    var storageCapacity: Int {
        switch self {
        case .painting: return 80
        case .drawing: return 60
        case .paper: return 70
        case .decoration: return 50
        case .tools: return 50
        }
    }

    var tint: Color {
        switch self {
        case .painting: return Theme.blueAccent
        case .drawing: return Theme.purpleAccent
        case .paper: return Theme.amber
        case .decoration: return Color(red: 0.88, green: 0.34, blue: 0.66)
        case .tools: return Color(red: 0.14, green: 0.68, blue: 0.56)
        }
    }
}

extension StockStatus {
    var icon: String {
        switch self {
        case .inStock: return "checkmark.circle.fill"
        case .lowStock: return "exclamationmark.triangle.fill"
        case .outOfStock: return "xmark.octagon.fill"
        }
    }

    var tint: Color {
        switch self {
        case .inStock: return Color(red: 0.11, green: 0.69, blue: 0.45)
        case .lowStock: return Color(red: 0.96, green: 0.53, blue: 0.12)
        case .outOfStock: return Color(red: 0.92, green: 0.25, blue: 0.30)
        }
    }
}

extension Supply {
    /// Product-aware SF Symbol used for product thumbnails.
    var thumbnailSymbol: String {
        let lower = name.lowercased()
        if lower.contains("watercolor") { return "drop.halffull" }
        if lower.contains("acrylic") { return "paintbrush.fill" }
        if lower.contains("brush") { return "paintbrush.pointed.fill" }
        if lower.contains("pen") { return "highlighter" }
        if lower.contains("pencil") { return "pencil.tip" }
        if lower.contains("canvas") { return "photo.artframe" }
        if lower.contains("paper") { return "doc.richtext.fill" }
        if lower.contains("glue") { return "eyedropper.halffull" }
        if lower.contains("scissor") { return "scissors" }
        if lower.contains("glitter") || lower.contains("foil") { return "sparkles" }
        return category.icon
    }
}
