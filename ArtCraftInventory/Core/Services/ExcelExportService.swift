import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let xlsxSpreadsheet = UTType(filenameExtension: "xlsx") ?? .spreadsheet
}

/// Shareable OpenXML Excel (.xlsx) workbook generated lazily when the user initiates export.
struct InventoryExcelDocument: Transferable {
    let supplies: [Supply]
    let fileName: String

    init(supplies: [Supply], fileName: String = "CraftStock_Inventory.xlsx") {
        self.supplies = supplies
        self.fileName = fileName
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .xlsxSpreadsheet) { document in
            let url = try ExcelExportService.writeWorkbookFile(
                supplies: document.supplies,
                fileName: document.fileName
            )
            return SentTransferredFile(url, allowAccessingOriginalFile: true)
        }
    }
}

/// Pure-Foundation OpenXML (.xlsx) workbook builder requiring zero external dependencies.
enum ExcelExportService {
    static func writeWorkbookFile(
        supplies: [Supply],
        fileName: String = "CraftStock_Inventory.xlsx"
    ) throws -> URL {
        let data = buildWorkbookData(supplies: supplies)
        let sanitizedName = fileName.hasSuffix(".xlsx") ? fileName : "\(fileName).xlsx"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(sanitizedName)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func buildWorkbookData(supplies: [Supply]) -> Data {
        let entries: [(path: String, data: Data)] = [
            ("[Content_Types].xml", Data(contentTypesXML.utf8)),
            ("_rels/.rels", Data(rootRelsXML.utf8)),
            ("xl/workbook.xml", Data(workbookXML.utf8)),
            ("xl/_rels/workbook.xml.rels", Data(workbookRelsXML.utf8)),
            ("xl/styles.xml", Data(stylesXML.utf8)),
            ("xl/worksheets/sheet1.xml", Data(inventorySheetXML(supplies: supplies).utf8)),
            ("xl/worksheets/sheet2.xml", Data(summarySheetXML(supplies: supplies).utf8))
        ]
        return ZipArchiveWriter.buildArchive(entries: entries)
    }

    // MARK: - OpenXML Parts

    private static let contentTypesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
      <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
      <Default Extension="xml" ContentType="application/xml"/>
      <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
      <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
      <Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
      <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
    </Types>
    """

    private static let rootRelsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
    </Relationships>
    """

    private static let workbookXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
      <sheets>
        <sheet name="Inventory" sheetId="1" r:id="rId1"/>
        <sheet name="Restock Summary" sheetId="2" r:id="rId2"/>
      </sheets>
    </workbook>
    """

    private static let workbookRelsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
      <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>
      <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
    </Relationships>
    """

    private static let stylesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
      <numFmts count="1">
        <numFmt numFmtId="164" formatCode="&quot;$&quot;#,##0.00"/>
      </numFmts>
      <fonts count="3">
        <font><sz val="11"/><color rgb="FF1F2430"/><name val="Calibri"/></font>
        <font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
        <font><b/><sz val="11"/><color rgb="FF1F2430"/><name val="Calibri"/></font>
      </fonts>
      <fills count="3">
        <fill><patternFill patternType="none"/></fill>
        <fill><patternFill patternType="gray125"/></fill>
        <fill><patternFill patternType="solid"><fgColor rgb="FF4353D8"/></patternFill></fill>
      </fills>
      <borders count="1">
        <border><left/><right/><top/><bottom/><diagonal/></border>
      </borders>
      <cellStyleXfs count="1">
        <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
      </cellStyleXfs>
      <cellXfs count="6">
        <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
        <xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
        <xf numFmtId="1" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
        <xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
        <xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>
        <xf numFmtId="164" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1" applyNumberFormat="1"/>
      </cellXfs>
      <cellStyles count="1">
        <cellStyle name="Normal" xfId="0" builtinId="0"/>
      </cellStyles>
    </styleSheet>
    """

    private static func inventorySheetXML(supplies: [Supply]) -> String {
        let headers = [
            "Name", "Category", "Brand", "Shade", "SKU", "Barcode",
            "Quantity", "Minimum Stock", "Unit Price", "Total Value",
            "Status", "Storage Location", "Purchase Date", "Expiration Date", "Notes"
        ]

        var rowsXML = rowXML(index: 1, cells: headers.enumerated().map { col, title in
            textCell(ref: "\(colName(col))1", value: title, style: 1)
        })

        let formatter = DateFormatter()
        formatter.locale = .appEnglish
        formatter.dateFormat = "yyyy-MM-dd"

        for (offset, item) in supplies.enumerated() {
            let row = offset + 2
            let purchased = formatter.string(from: item.purchaseDate)
            let expires = item.expirationDate.map { formatter.string(from: $0) } ?? ""
            let cells = [
                textCell(ref: "A\(row)", value: item.name, style: 0),
                textCell(ref: "B\(row)", value: item.category.rawValue, style: 0),
                textCell(ref: "C\(row)", value: item.brand, style: 0),
                textCell(ref: "D\(row)", value: item.shade, style: 0),
                textCell(ref: "E\(row)", value: item.colorCode, style: 0),
                textCell(ref: "F\(row)", value: item.barcode, style: 0),
                numberCell(ref: "G\(row)", value: "\(item.quantity)", style: 2),
                numberCell(ref: "H\(row)", value: "\(item.minimumStock)", style: 2),
                numberCell(ref: "I\(row)", value: String(format: "%.2f", item.unitPrice), style: 3),
                numberCell(ref: "J\(row)", value: String(format: "%.2f", item.totalValue), style: 3),
                textCell(ref: "K\(row)", value: item.stockStatus.rawValue, style: 0),
                textCell(ref: "L\(row)", value: item.storageLocation, style: 0),
                textCell(ref: "M\(row)", value: purchased, style: 0),
                textCell(ref: "N\(row)", value: expires, style: 0),
                textCell(ref: "O\(row)", value: item.usageNotes, style: 0)
            ]
            rowsXML += rowXML(index: row, cells: cells)
        }

        if !supplies.isEmpty {
            let totalRow = supplies.count + 2
            let lastDataRow = supplies.count + 1
            let totalCells = [
                textCell(ref: "A\(totalRow)", value: "Total", style: 4),
                formulaCell(ref: "G\(totalRow)", formula: "SUM(G2:G\(lastDataRow))", cached: "\(supplies.reduce(0) { $0 + $1.quantity })", style: 4),
                formulaCell(ref: "J\(totalRow)", formula: "SUM(J2:J\(lastDataRow))", cached: String(format: "%.2f", supplies.reduce(0) { $0 + $1.totalValue }), style: 5)
            ]
            rowsXML += rowXML(index: totalRow, cells: totalCells)
        }

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <cols>
            <col min="1" max="1" width="26" customWidth="1"/>
            <col min="2" max="4" width="16" customWidth="1"/>
            <col min="5" max="6" width="16" customWidth="1"/>
            <col min="7" max="10" width="14" customWidth="1"/>
            <col min="11" max="14" width="18" customWidth="1"/>
            <col min="15" max="15" width="32" customWidth="1"/>
          </cols>
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """
    }

    private static func summarySheetXML(supplies: [Supply]) -> String {
        let totalUnits = supplies.reduce(0) { $0 + $1.quantity }
        let totalValue = supplies.reduce(0) { $0 + $1.totalValue }
        let lowStock = supplies.filter { $0.stockStatus == .lowStock }.count
        let outOfStock = supplies.filter { $0.stockStatus == .outOfStock }.count
        let expiringSoon = supplies.filter { $0.needsExpirationAttention }.count

        var rowsXML = ""
        rowsXML += rowXML(index: 1, cells: [
            textCell(ref: "A1", value: "Metric", style: 1),
            textCell(ref: "B1", value: "Value", style: 1)
        ])
        rowsXML += rowXML(index: 2, cells: [
            textCell(ref: "A2", value: "Total Products", style: 0),
            numberCell(ref: "B2", value: "\(supplies.count)", style: 2)
        ])
        rowsXML += rowXML(index: 3, cells: [
            textCell(ref: "A3", value: "Total Units", style: 0),
            numberCell(ref: "B3", value: "\(totalUnits)", style: 2)
        ])
        rowsXML += rowXML(index: 4, cells: [
            textCell(ref: "A4", value: "Total Inventory Value", style: 0),
            numberCell(ref: "B4", value: String(format: "%.2f", totalValue), style: 3)
        ])
        rowsXML += rowXML(index: 5, cells: [
            textCell(ref: "A5", value: "Low-Stock Items", style: 0),
            numberCell(ref: "B5", value: "\(lowStock)", style: 2)
        ])
        rowsXML += rowXML(index: 6, cells: [
            textCell(ref: "A6", value: "Out-of-Stock Items", style: 0),
            numberCell(ref: "B6", value: "\(outOfStock)", style: 2)
        ])
        rowsXML += rowXML(index: 7, cells: [
            textCell(ref: "A7", value: "Expiring / Expired Items", style: 0),
            numberCell(ref: "B7", value: "\(expiringSoon)", style: 2)
        ])

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <cols>
            <col min="1" max="1" width="28" customWidth="1"/>
            <col min="2" max="2" width="18" customWidth="1"/>
          </cols>
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """
    }

    private static func rowXML(index: Int, cells: [String]) -> String {
        "<row r=\"\(index)\">\(cells.joined())</row>"
    }

    private static func textCell(ref: String, value: String, style: Int) -> String {
        "<c r=\"\(ref)\" s=\"\(style)\" t=\"inlineStr\"><is><t>\(xmlEscape(value))</t></is></c>"
    }

    private static func numberCell(ref: String, value: String, style: Int) -> String {
        "<c r=\"\(ref)\" s=\"\(style)\"><v>\(value)</v></c>"
    }

    private static func formulaCell(ref: String, formula: String, cached: String, style: Int) -> String {
        "<c r=\"\(ref)\" s=\"\(style)\"><f>\(xmlEscape(formula))</f><v>\(cached)</v></c>"
    }

    private static func colName(_ index: Int) -> String {
        let scalar = UnicodeScalar(65 + index)!
        return String(scalar)
    }

    private static func xmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

/// Minimal standard PKZIP archive writer (STORED mode, CRC-32 verified) for packaging .xlsx XML payloads.
private enum ZipArchiveWriter {
    private static let crcTable: [UInt32] = (0..<256).map { index in
        var c = UInt32(index)
        for _ in 0..<8 {
            c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
        }
        return c
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = crcTable[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }

    static func buildArchive(entries: [(path: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDirectory = Data()

        for entry in entries {
            let nameData = Data(entry.path.utf8)
            let payload = entry.data
            let crc = crc32(payload)
            let size = UInt32(payload.count)
            let nameLength = UInt16(nameData.count)
            let localHeaderOffset = UInt32(archive.count)

            // Local file header
            archive.appendLE(UInt32(0x04034B50))
            archive.appendLE(UInt16(20)) // version needed
            archive.appendLE(UInt16(0x0800)) // UTF-8 filename flag
            archive.appendLE(UInt16(0)) // compression: STORED
            archive.appendLE(UInt16(0)) // mod time
            archive.appendLE(UInt16(0x5421)) // mod date
            archive.appendLE(crc)
            archive.appendLE(size)
            archive.appendLE(size)
            archive.appendLE(nameLength)
            archive.appendLE(UInt16(0)) // extra length
            archive.append(nameData)
            archive.append(payload)

            // Central directory header
            centralDirectory.appendLE(UInt32(0x02014B50))
            centralDirectory.appendLE(UInt16(20)) // version made by
            centralDirectory.appendLE(UInt16(20)) // version needed
            centralDirectory.appendLE(UInt16(0x0800)) // UTF-8
            centralDirectory.appendLE(UInt16(0)) // STORED
            centralDirectory.appendLE(UInt16(0)) // mod time
            centralDirectory.appendLE(UInt16(0x5421)) // mod date
            centralDirectory.appendLE(crc)
            centralDirectory.appendLE(size)
            centralDirectory.appendLE(size)
            centralDirectory.appendLE(nameLength)
            centralDirectory.appendLE(UInt16(0)) // extra length
            centralDirectory.appendLE(UInt16(0)) // comment length
            centralDirectory.appendLE(UInt16(0)) // disk number start
            centralDirectory.appendLE(UInt16(0)) // internal attributes
            centralDirectory.appendLE(UInt32(0)) // external attributes
            centralDirectory.appendLE(localHeaderOffset)
            centralDirectory.append(nameData)
        }

        let centralOffset = UInt32(archive.count)
        let centralSize = UInt32(centralDirectory.count)
        archive.append(centralDirectory)

        // End of central directory record
        archive.appendLE(UInt32(0x06054B50))
        archive.appendLE(UInt16(0))
        archive.appendLE(UInt16(0))
        archive.appendLE(UInt16(entries.count))
        archive.appendLE(UInt16(entries.count))
        archive.appendLE(centralSize)
        archive.appendLE(centralOffset)
        archive.appendLE(UInt16(0))

        return archive
    }
}

private extension Data {
    mutating func appendLE(_ value: UInt16) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }

    mutating func appendLE(_ value: UInt32) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}
