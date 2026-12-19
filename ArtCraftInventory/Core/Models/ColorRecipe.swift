import Foundation

enum ColorFinish: String, Codable, CaseIterable, Identifiable {
    case matte = "Matte"
    case satin = "Satin"
    case gloss = "Gloss"
    case metallic = "Metallic"
    case watercolor = "Watercolor"
    case pastel = "Pastel"

    var id: String { rawValue }
}

struct ColorMixComponent: Identifiable, Codable, Hashable {
    var id: UUID
    var supplyID: UUID?
    var pigmentName: String
    var hexSwatch: String
    var parts: Int

    init(
        id: UUID = UUID(),
        supplyID: UUID? = nil,
        pigmentName: String,
        hexSwatch: String = "3569E6",
        parts: Int = 1
    ) {
        self.id = id
        self.supplyID = supplyID
        self.pigmentName = pigmentName
        self.hexSwatch = Self.normalizedHex(hexSwatch)
        self.parts = max(1, parts)
    }

    static func normalizedHex(_ raw: String) -> String {
        let cleaned = raw.trimmingCharacters(in: CharacterSet.alphanumerics.inverted).uppercased()
        if cleaned.count == 6, cleaned.allSatisfy(\.isHexDigit) {
            return cleaned
        }
        return "6E4FDB"
    }
}

/// Custom pigment mixing formula for artists to record ratios and match inventory pigments.
struct ColorRecipe: Identifiable, Codable, Hashable {
    var id: UUID
    var ownerUserId: String
    var name: String
    var finish: ColorFinish
    var mixedHex: String
    var surfaceNotes: String
    var components: [ColorMixComponent]
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        ownerUserId: String = "",
        name: String,
        finish: ColorFinish = .matte,
        mixedHex: String? = nil,
        surfaceNotes: String = "",
        components: [ColorMixComponent] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.name = name
        self.finish = finish
        self.components = components
        let resolvedHex = mixedHex ?? Self.blendHex(from: components)
        self.mixedHex = ColorMixComponent.normalizedHex(resolvedHex)
        self.surfaceNotes = surfaceNotes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var totalParts: Int {
        components.reduce(0) { $0 + max(1, $1.parts) }
    }

    var ratioSummary: String {
        components
            .map { "\($0.parts) pt\($0.parts == 1 ? "" : "s") \($0.pigmentName)" }
            .joined(separator: " • ")
    }

    func allPigmentsInStock(using supplies: [Supply]) -> Bool {
        let linked = components.compactMap(\.supplyID)
        guard !linked.isEmpty else { return true }
        return linked.allSatisfy { id in
            (supplies.first(where: { $0.id == id })?.quantity ?? 0) > 0
        }
    }

    var shareText: String {
        var lines = [
            "Crafto Color Recipe: \(name)",
            "Finish: \(finish.rawValue) • Hex: #\(mixedHex)",
            "Formula: \(ratioSummary.isEmpty ? "Custom mix" : ratioSummary)"
        ]
        if !surfaceNotes.trimmed.isEmpty {
            lines.append("Notes: \(surfaceNotes.trimmed)")
        }
        return lines.joined(separator: "\n")
    }

    /// Weighted sRGB blend across all pigment parts to preview mixed paint color.
    static func blendHex(from components: [ColorMixComponent]) -> String {
        guard !components.isEmpty else { return "6E4FDB" }
        var totalWeight = 0.0
        var rSum = 0.0
        var gSum = 0.0
        var bSum = 0.0

        for component in components {
            let weight = Double(max(1, component.parts))
            let hex = ColorMixComponent.normalizedHex(component.hexSwatch)
            let value = UInt64(hex, radix: 16) ?? 0x6E4FDB
            let r = Double((value >> 16) & 0xFF)
            let g = Double((value >> 8) & 0xFF)
            let b = Double(value & 0xFF)
            rSum += r * weight
            gSum += g * weight
            bSum += b * weight
            totalWeight += weight
        }

        guard totalWeight > 0 else { return "6E4FDB" }
        let r = min(255, max(0, Int((rSum / totalWeight).rounded())))
        let g = min(255, max(0, Int((gSum / totalWeight).rounded())))
        let b = min(255, max(0, Int((bSum / totalWeight).rounded())))
        return String(format: "%02X%02X%02X", r, g, b)
    }
}
