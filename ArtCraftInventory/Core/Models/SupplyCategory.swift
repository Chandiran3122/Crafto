import Foundation

/// Art & craft categories supported by CraftStock.
enum SupplyCategory: String, Codable, CaseIterable, Identifiable {
    case painting = "Painting"
    case drawing = "Drawing"
    case paper = "Paper"
    case decoration = "Decoration"
    case tools = "Tools"

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if let exact = SupplyCategory(rawValue: raw) {
            self = exact
            return
        }
        switch raw.lowercased() {
        case "paints", "brushes":
            self = .painting
        case "yarn":
            self = .decoration
        default:
            self = .tools
        }
    }
}
