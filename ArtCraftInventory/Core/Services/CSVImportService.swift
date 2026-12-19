import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Shareable CSV template so users can populate bulk inventory rows in Excel or Numbers and import them back.
struct InventoryCSVTemplateDocument: Transferable {
    let fileName: String

    init(fileName: String = "CraftStock_Import_Template.csv") {
        self.fileName = fileName
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { document in
            let url = try CSVImportService.writeTemplateFile(fileName: document.fileName)
            return SentTransferredFile(url, allowAccessingOriginalFile: true)
        }
    }
}

/// Pure-Foundation CSV parser and importer for bulk-onboarding art & craft supplies.
enum CSVImportService {
    struct ImportResult: Equatable {
        let supplies: [Supply]
        let skippedRows: Int
        let duplicateRows: Int
        let warnings: [String]
    }

    enum ImportError: LocalizedError {
        case emptyFile
        case missingNameColumn
        case unreadableEncoding

        var errorDescription: String? {
            switch self {
            case .emptyFile:
                return "The selected CSV file is empty."
            case .missingNameColumn:
                return "The CSV header must include a Name (or Product Name) column."
            case .unreadableEncoding:
                return "Unable to read the file as UTF-8 text."
            }
        }
    }

    static let sampleCSVTemplate = """
    Name,Category,Storage Location,Quantity,Min Stock,Unit Price,Brand,Shade,SKU,Barcode,Supplier,Reorder URL,Usage Notes
    "Cadmium Yellow Acrylic",Painting,"Shelf A1",10,4,14.50,"Golden","Heavy Body 60ml","CY-060","012345678905","Blick Art Materials","https://www.dickblick.com","Great opaque coverage"
    "300gsm Cold Press Pad",Paper,"Bin D1",6,3,18.99,"Arches","9x12 Block","AR-300","","Amazon","https://www.amazon.com","Tape edges before wash"
    """

    static func writeTemplateFile(fileName: String = "CraftStock_Import_Template.csv") throws -> URL {
        let sanitizedName = fileName.hasSuffix(".csv") ? fileName : "\(fileName).csv"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(sanitizedName)
        try Data(sampleCSVTemplate.utf8).write(to: url, options: .atomic)
        return url
    }

    static func parseSupplies(fromFileAt url: URL) throws -> ImportResult {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try Data(contentsOf: url)
        return try parseSupplies(from: data)
    }

    static func parseSupplies(from data: Data) throws -> ImportResult {
        guard let rawText = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .utf16)
                ?? String(data: data, encoding: .ascii) else {
            throw ImportError.unreadableEncoding
        }
        return try parseSupplies(fromCSVString: rawText)
    }

    static func parseSupplies(fromCSVString csvText: String) throws -> ImportResult {
        let cleanedText = csvText.replacingOccurrences(of: "\u{FEFF}", with: "")
        let rows = parseCSVRows(cleanedText).filter { row in
            row.contains { !$0.trimmed.isEmpty }
        }
        guard let headerRow = rows.first, !headerRow.isEmpty else {
            throw ImportError.emptyFile
        }

        let headers = headerRow.map { normalizeHeader($0) }
        guard let nameCol = columnIndex(in: headers, matching: ["name", "productname", "supplyname", "item", "itemname", "title"]) else {
            throw ImportError.missingNameColumn
        }

        let categoryCol = columnIndex(in: headers, matching: ["category", "type", "group"])
        let locationCol = columnIndex(in: headers, matching: ["storagelocation", "location", "storage", "drawer", "shelf", "bin"])
        let qtyCol = columnIndex(in: headers, matching: ["quantity", "qty", "stock", "available", "count"])
        let minCol = columnIndex(in: headers, matching: ["minstock", "minimumstock", "minimum", "min", "reorderpoint"])
        let priceCol = columnIndex(in: headers, matching: ["unitprice", "price", "cost", "unitcost"])
        let brandCol = columnIndex(in: headers, matching: ["brand", "manufacturer", "maker"])
        let shadeCol = columnIndex(in: headers, matching: ["shade", "variant", "size", "color"])
        let skuCol = columnIndex(in: headers, matching: ["sku", "colorcode", "itemcode", "code"])
        let barcodeCol = columnIndex(in: headers, matching: ["barcode", "upc", "ean", "gtin"])
        let supplierCol = columnIndex(in: headers, matching: ["supplier", "suppliername", "vendor", "store"])
        let reorderURLCol = columnIndex(in: headers, matching: ["reorderurl", "url", "link", "purchaselink", "storeurl"])
        let notesCol = columnIndex(in: headers, matching: ["usagenotes", "notes", "note", "description"])
        let swatchCol = columnIndex(in: headers, matching: ["swatch", "swatchhex", "hex", "colorhex"])
        let expirationCol = columnIndex(in: headers, matching: ["expiration", "expirationdate", "expiry", "expires"])

        var imported: [Supply] = []
        var skipped = 0
        var duplicateRows = 0
        var warnings: [String] = []

        for (offset, row) in rows.dropFirst().enumerated() {
            let rowNumber = offset + 2
            let name = cell(in: row, at: nameCol).trimmed
            guard !name.isEmpty else {
                skipped += 1
                warnings.append("Row \(rowNumber) skipped: missing product name.")
                continue
            }

            let category = parseCategory(cell(in: row, at: categoryCol))
            let rawLocation = cell(in: row, at: locationCol).trimmed
            let location = rawLocation.isEmpty ? "Studio Shelf" : rawLocation
            let quantity = max(0, parseInt(cell(in: row, at: qtyCol)) ?? 1)
            let minimumStock = max(0, parseInt(cell(in: row, at: minCol)) ?? 4)
            let unitPrice = max(0, parseDouble(cell(in: row, at: priceCol)) ?? 0)
            let brand = cell(in: row, at: brandCol).trimmed
            let shade = cell(in: row, at: shadeCol).trimmed
            let sku = cell(in: row, at: skuCol).trimmed
            let barcode = cell(in: row, at: barcodeCol).trimmed
            let supplier = cell(in: row, at: supplierCol).trimmed
            let reorderURL = cell(in: row, at: reorderURLCol).trimmed
            let notes = cell(in: row, at: notesCol).trimmed
            let rawHex = cell(in: row, at: swatchCol).trimmed.replacingOccurrences(of: "#", with: "")
            let swatchHex = (rawHex.count == 6 && rawHex.allSatisfy(\.isHexDigit)) ? rawHex.uppercased() : defaultHex(for: category)
            let expiration = parseDate(cell(in: row, at: expirationCol))

            let status: StockStatus
            if quantity == 0 {
                status = .outOfStock
            } else if quantity <= minimumStock {
                status = .lowStock
            } else {
                status = .inStock
            }

            let supply = Supply(
                name: name,
                category: category,
                storageLocation: location,
                expirationDate: expiration,
                brand: brand,
                shade: shade,
                colorCode: sku,
                barcode: barcode,
                supplierName: supplier,
                reorderURL: reorderURL,
                swatchHex: swatchHex,
                usageNotes: notes,
                stockStatus: status,
                quantity: quantity,
                minimumStock: minimumStock,
                unitPrice: unitPrice,
                stockInTotal: quantity,
                stockOutTotal: 0
            )

            if imported.contains(where: { isDuplicate(supply, of: $0) }) {
                skipped += 1
                duplicateRows += 1
                warnings.append("Row \(rowNumber) skipped: duplicate product '\(name)'.")
                continue
            }

            imported.append(supply)
        }

        return ImportResult(
            supplies: imported,
            skippedRows: skipped,
            duplicateRows: duplicateRows,
            warnings: warnings
        )
    }

    /// Canonical duplicate check matching by barcode, SKU+name, or normalized name+category+brand+shade.
    static func isDuplicate(_ candidate: Supply, of existing: Supply) -> Bool {
        let candidateBarcode = normalizedToken(candidate.barcode)
        let existingBarcode = normalizedToken(existing.barcode)
        if !candidateBarcode.isEmpty, !existingBarcode.isEmpty, candidateBarcode == existingBarcode {
            return true
        }

        let candidateName = normalizedToken(candidate.name)
        let existingName = normalizedToken(existing.name)
        guard !candidateName.isEmpty, candidateName == existingName else { return false }

        let candidateSKU = normalizedToken(candidate.colorCode)
        let existingSKU = normalizedToken(existing.colorCode)
        if !candidateSKU.isEmpty, !existingSKU.isEmpty, candidateSKU == existingSKU {
            return true
        }

        let candidateBrand = normalizedToken(candidate.brand)
        let existingBrand = normalizedToken(existing.brand)
        let brandsMatch = candidateBrand == existingBrand || candidateBrand.isEmpty || existingBrand.isEmpty

        let candidateShade = normalizedToken(candidate.shade)
        let existingShade = normalizedToken(existing.shade)
        let shadesMatch = candidateShade == existingShade || candidateShade.isEmpty || existingShade.isEmpty

        return candidate.category == existing.category && brandsMatch && shadesMatch
    }

    private static func normalizedToken(_ value: String) -> String {
        value.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    // MARK: - RFC-4180 CSV Tokenizer

    static func parseCSVRows(_ input: String) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false

        var index = input.startIndex
        while index < input.endIndex {
            let ch = input[index]
            if inQuotes {
                if ch == "\"" {
                    let nextIndex = input.index(after: index)
                    if nextIndex < input.endIndex && input[nextIndex] == "\"" {
                        currentField.append("\"")
                        index = input.index(after: nextIndex)
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                switch ch {
                case "\"":
                    inQuotes = true
                case ",":
                    currentRow.append(currentField)
                    currentField = ""
                case "\r":
                    let nextIndex = input.index(after: index)
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                    if nextIndex < input.endIndex && input[nextIndex] == "\n" {
                        index = nextIndex
                    }
                case "\n":
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                default:
                    currentField.append(ch)
                }
            }
            index = input.index(after: index)
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }

        return rows
    }

    // MARK: - Field Helpers

    private static func normalizeHeader(_ raw: String) -> String {
        raw.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func columnIndex(in headers: [String], matching candidates: [String]) -> Int? {
        for candidate in candidates {
            if let idx = headers.firstIndex(of: candidate) {
                return idx
            }
        }
        return nil
    }

    private static func cell(in row: [String], at index: Int?) -> String {
        guard let index, index >= 0, index < row.count else { return "" }
        return row[index]
    }

    private static func parseCategory(_ raw: String) -> SupplyCategory {
        let lower = raw.trimmed.lowercased()
        switch lower {
        case "painting", "paint", "paints", "acrylic", "watercolor", "oil":
            return .painting
        case "drawing", "draw", "pencil", "pencils", "marker", "markers", "ink":
            return .drawing
        case "paper", "cardstock", "sketchbook", "canvas":
            return .paper
        case "decoration", "decor", "resin", "bead", "beads", "clay", "glitter":
            return .decoration
        case "tools", "tool", "brush", "brushes", "scissors", "cutter":
            return .tools
        default:
            return SupplyCategory(rawValue: raw.trimmed) ?? .tools
        }
    }

    private static func parseInt(_ raw: String) -> Int? {
        let cleaned = raw.trimmed.replacingOccurrences(of: ",", with: "")
        if let intVal = Int(cleaned) { return intVal }
        if let doubleVal = Double(cleaned) { return Int(doubleVal.rounded()) }
        return nil
    }

    private static func parseDouble(_ raw: String) -> Double? {
        let allowed = raw.trimmed.filter { $0.isNumber || $0 == "." || $0 == "-" }
        return Double(allowed)
    }

    private static func parseDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmed
        guard !trimmed.isEmpty else { return nil }
        let formats = ["yyyy-MM-dd", "MM/dd/yyyy", "M/d/yyyy", "yyyy/MM/dd"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    private static func defaultHex(for category: SupplyCategory) -> String {
        switch category {
        case .painting: return "3B82F6"
        case .drawing: return "8B5CF6"
        case .paper: return "F59E0B"
        case .decoration: return "EC4899"
        case .tools: return "10B981"
        }
    }
}
