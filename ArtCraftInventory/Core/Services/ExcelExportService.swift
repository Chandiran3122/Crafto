import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension UTType {
    static let xlsxSpreadsheet = UTType("org.openxmlformats.spreadsheetml.sheet")
        ?? UTType(filenameExtension: "xlsx")
        ?? .spreadsheet
}

/// Shareable OpenXML Excel (.xlsx) workbook generated lazily when the user initiates export.
struct InventoryExcelDocument: Transferable {
    let supplies: [Supply]
    let fileName: String

    init(supplies: [Supply], fileName: String = "CraftStock_All_Products_Report.xlsx") {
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

/// Pure-Foundation OpenXML (.xlsx) workbook & PDF restock report builder requiring zero external dependencies.
enum ExcelExportService {
    /// Returns ONLY products whose stock count is at or below minimum threshold (Out of Stock or Low Stock).
    static func restockNeededSupplies(from supplies: [Supply]) -> [Supply] {
        supplies
            .filter { $0.quantity <= $0.minimumStock }
            .sorted { lhs, rhs in
                if lhs.quantity != rhs.quantity {
                    return lhs.quantity < rhs.quantity
                }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    static func writeWorkbookFile(
        supplies: [Supply],
        fileName: String = "CraftStock_All_Products_Report.xlsx"
    ) throws -> URL {
        let data = buildWorkbookData(supplies: supplies)
        let sanitizedName = fileName.hasSuffix(".xlsx") ? fileName : "\(fileName).xlsx"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(sanitizedName)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func writeRestockWorkbookFile(
        supplies: [Supply],
        fileName: String = "CraftStock_Restock_List.xlsx"
    ) throws -> URL {
        let data = buildRestockWorkbookData(supplies: supplies)
        let sanitizedName = fileName.hasSuffix(".xlsx") ? fileName : "\(fileName).xlsx"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(sanitizedName)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func writeRestockListPDFFile(
        for supplies: [Supply],
        fileName: String = "CraftStock_Restock_List.pdf"
    ) throws -> URL {
        let data = generateRestockListPDFData(for: supplies)
        let sanitizedName = fileName.hasSuffix(".pdf") ? fileName : "\(fileName).pdf"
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

    static func buildRestockWorkbookData(supplies: [Supply]) -> Data {
        let restockItems = restockNeededSupplies(from: supplies)
        let entries: [(path: String, data: Data)] = [
            ("[Content_Types].xml", Data(restockContentTypesXML.utf8)),
            ("_rels/.rels", Data(rootRelsXML.utf8)),
            ("xl/workbook.xml", Data(restockWorkbookXML.utf8)),
            ("xl/_rels/workbook.xml.rels", Data(restockWorkbookRelsXML.utf8)),
            ("xl/styles.xml", Data(stylesXML.utf8)),
            ("xl/worksheets/sheet1.xml", Data(restockSheetXML(supplies: restockItems).utf8))
        ]
        return ZipArchiveWriter.buildArchive(entries: entries)
    }

    // MARK: - Admin Audit & Global Inventory Exports (.xlsx)

    static func writeActivityLogsWorkbookFile(
        logs: [ActivityLog],
        fileName: String = "CraftStock_Activity_Logs.xlsx"
    ) throws -> URL {
        let data = buildActivityLogsWorkbookData(logs: logs)
        let sanitizedName = fileName.hasSuffix(".xlsx") ? fileName : "\(fileName).xlsx"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(sanitizedName)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func buildActivityLogsWorkbookData(logs: [ActivityLog]) -> Data {
        let entries: [(path: String, data: Data)] = [
            ("[Content_Types].xml", Data(contentTypesXML.utf8)),
            ("_rels/.rels", Data(rootRelsXML.utf8)),
            ("xl/workbook.xml", Data(twoSheetWorkbookXML(sheet1Name: "Activity Logs", sheet2Name: "Audit Summary").utf8)),
            ("xl/_rels/workbook.xml.rels", Data(workbookRelsXML.utf8)),
            ("xl/styles.xml", Data(stylesXML.utf8)),
            ("xl/worksheets/sheet1.xml", Data(activityLogsSheetXML(logs: logs).utf8)),
            ("xl/worksheets/sheet2.xml", Data(activitySummarySheetXML(logs: logs).utf8))
        ]
        return ZipArchiveWriter.buildArchive(entries: entries)
    }

    static func writeGlobalInventoryWorkbookFile(
        supplies: [Supply],
        userLookup: [String: AppUser] = [:],
        fileName: String = "CraftStock_Global_Inventory.xlsx"
    ) throws -> URL {
        let data = buildGlobalInventoryWorkbookData(supplies: supplies, userLookup: userLookup)
        let sanitizedName = fileName.hasSuffix(".xlsx") ? fileName : "\(fileName).xlsx"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(sanitizedName)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func buildGlobalInventoryWorkbookData(
        supplies: [Supply],
        userLookup: [String: AppUser] = [:]
    ) -> Data {
        let entries: [(path: String, data: Data)] = [
            ("[Content_Types].xml", Data(contentTypesXML.utf8)),
            ("_rels/.rels", Data(rootRelsXML.utf8)),
            ("xl/workbook.xml", Data(twoSheetWorkbookXML(sheet1Name: "Global Inventory", sheet2Name: "Global Summary").utf8)),
            ("xl/_rels/workbook.xml.rels", Data(workbookRelsXML.utf8)),
            ("xl/styles.xml", Data(stylesXML.utf8)),
            ("xl/worksheets/sheet1.xml", Data(globalInventorySheetXML(supplies: supplies, userLookup: userLookup).utf8)),
            ("xl/worksheets/sheet2.xml", Data(globalSummarySheetXML(supplies: supplies, userLookup: userLookup).utf8))
        ]
        return ZipArchiveWriter.buildArchive(entries: entries)
    }

    private static func twoSheetWorkbookXML(sheet1Name: String, sheet2Name: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>
            <sheet name="\(xmlEscape(sheet1Name))" sheetId="1" r:id="rId1"/>
            <sheet name="\(xmlEscape(sheet2Name))" sheetId="2" r:id="rId2"/>
          </sheets>
        </workbook>
        """
    }

    private static func activityLogsSheetXML(logs: [ActivityLog]) -> String {
        let headers = [
            "Timestamp", "Action", "Performed By Email", "Actor UID",
            "Affected User ID", "Affected Record ID", "Details"
        ]
        var rowsXML = rowXML(index: 1, cells: headers.enumerated().map { col, title in
            textCell(ref: "\(colName(col))1", value: title, style: 1)
        })

        let formatter = DateFormatter()
        formatter.locale = .appEnglish
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"

        let sortedLogs = logs.sorted { $0.timestamp > $1.timestamp }
        for (offset, log) in sortedLogs.enumerated() {
            let row = offset + 2
            let cells = [
                textCell(ref: "A\(row)", value: formatter.string(from: log.timestamp), style: 0),
                textCell(ref: "B\(row)", value: log.action, style: 0),
                textCell(ref: "C\(row)", value: log.performedByEmail ?? "", style: 0),
                textCell(ref: "D\(row)", value: log.performedBy, style: 0),
                textCell(ref: "E\(row)", value: log.affectedUserId ?? "", style: 0),
                textCell(ref: "F\(row)", value: log.affectedRecordId ?? "", style: 0),
                textCell(ref: "G\(row)", value: log.details ?? "", style: 0)
            ]
            rowsXML += rowXML(index: row, cells: cells)
        }

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <cols>
            <col min="1" max="1" width="20" customWidth="1"/>
            <col min="2" max="3" width="24" customWidth="1"/>
            <col min="4" max="6" width="22" customWidth="1"/>
            <col min="7" max="7" width="44" customWidth="1"/>
          </cols>
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """
    }

    private static func activitySummarySheetXML(logs: [ActivityLog]) -> String {
        let uniqueActions = Set(logs.map(\.action)).count
        let uniqueActors = Set(logs.map { $0.performedByEmail ?? $0.performedBy }).count
        let formatter = DateFormatter()
        formatter.locale = .appEnglish
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        let earliest = logs.map(\.timestamp).min().map { formatter.string(from: $0) } ?? "N/A"
        let latest = logs.map(\.timestamp).max().map { formatter.string(from: $0) } ?? "N/A"

        var rowsXML = rowXML(index: 1, cells: [
            textCell(ref: "A1", value: "Audit Metric", style: 1),
            textCell(ref: "B1", value: "Value", style: 1)
        ])
        rowsXML += rowXML(index: 2, cells: [
            textCell(ref: "A2", value: "Total Exported Events", style: 0),
            numberCell(ref: "B2", value: "\(logs.count)", style: 2)
        ])
        rowsXML += rowXML(index: 3, cells: [
            textCell(ref: "A3", value: "Unique Action Types", style: 0),
            numberCell(ref: "B3", value: "\(uniqueActions)", style: 2)
        ])
        rowsXML += rowXML(index: 4, cells: [
            textCell(ref: "A4", value: "Unique Actors", style: 0),
            numberCell(ref: "B4", value: "\(uniqueActors)", style: 2)
        ])
        rowsXML += rowXML(index: 5, cells: [
            textCell(ref: "A5", value: "Earliest Event", style: 0),
            textCell(ref: "B5", value: earliest, style: 0)
        ])
        rowsXML += rowXML(index: 6, cells: [
            textCell(ref: "A6", value: "Latest Event", style: 0),
            textCell(ref: "B6", value: latest, style: 0)
        ])

        let actionCounts = Dictionary(grouping: logs, by: \.action)
            .mapValues(\.count)
            .sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.key.localizedCaseInsensitiveCompare(rhs.key) == .orderedAscending
            }

        if !actionCounts.isEmpty {
            rowsXML += rowXML(index: 8, cells: [
                textCell(ref: "A8", value: "Action Type", style: 1),
                textCell(ref: "B8", value: "Event Count", style: 1)
            ])
            for (offset, pair) in actionCounts.enumerated() {
                let row = offset + 9
                rowsXML += rowXML(index: row, cells: [
                    textCell(ref: "A\(row)", value: pair.key, style: 0),
                    numberCell(ref: "B\(row)", value: "\(pair.value)", style: 2)
                ])
            }
        }

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <cols>
            <col min="1" max="1" width="28" customWidth="1"/>
            <col min="2" max="2" width="22" customWidth="1"/>
          </cols>
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """
    }

    private static func globalInventorySheetXML(
        supplies: [Supply],
        userLookup: [String: AppUser]
    ) -> String {
        let headers = [
            "Owner", "Owner UID", "Name", "Category", "SKU", "Barcode",
            "Quantity", "Minimum Stock", "Unit Price", "Total Value",
            "Status", "Storage Location", "Expiration Date", "Updated At"
        ]
        var rowsXML = rowXML(index: 1, cells: headers.enumerated().map { col, title in
            textCell(ref: "\(colName(col))1", value: title, style: 1)
        })

        let dateFormatter = DateFormatter()
        dateFormatter.locale = .appEnglish
        dateFormatter.dateFormat = "yyyy-MM-dd"

        let sorted = supplies.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }

        for (offset, item) in sorted.enumerated() {
            let row = offset + 2
            let owner = userLookup[item.ownerUserId]
            let ownerLabel = owner.map { "\($0.fullName) (\($0.email))" }
                ?? (item.ownerUserId.isEmpty ? "Unassigned" : item.ownerUserId)
            let expires = item.expirationDate.map { dateFormatter.string(from: $0) } ?? ""
            let updated = dateFormatter.string(from: item.updatedAt)
            let resolvedStatus = Supply.resolvedStatus(quantity: item.quantity, minimumStock: item.minimumStock)
            let cells = [
                textCell(ref: "A\(row)", value: ownerLabel, style: 0),
                textCell(ref: "B\(row)", value: item.ownerUserId, style: 0),
                textCell(ref: "C\(row)", value: item.name, style: 0),
                textCell(ref: "D\(row)", value: item.category.rawValue, style: 0),
                textCell(ref: "E\(row)", value: item.colorCode, style: 0),
                textCell(ref: "F\(row)", value: item.barcode, style: 0),
                numberCell(ref: "G\(row)", value: "\(item.quantity)", style: 2),
                numberCell(ref: "H\(row)", value: "\(item.minimumStock)", style: 2),
                numberCell(ref: "I\(row)", value: String(format: "%.2f", item.unitPrice), style: 3),
                numberCell(ref: "J\(row)", value: String(format: "%.2f", item.totalValue), style: 3),
                textCell(ref: "K\(row)", value: resolvedStatus.rawValue, style: 0),
                textCell(ref: "L\(row)", value: item.storageLocation, style: 0),
                textCell(ref: "M\(row)", value: expires, style: 0),
                textCell(ref: "N\(row)", value: updated, style: 0)
            ]
            rowsXML += rowXML(index: row, cells: cells)
        }

        if !sorted.isEmpty {
            let totalRow = sorted.count + 2
            let lastDataRow = sorted.count + 1
            let totalUnits = sorted.reduce(0) { $0 + $1.quantity }
            let totalValue = sorted.reduce(0.0) { $0 + $1.totalValue }
            rowsXML += rowXML(index: totalRow, cells: [
                textCell(ref: "A\(totalRow)", value: "Total", style: 4),
                formulaCell(ref: "G\(totalRow)", formula: "SUM(G2:G\(lastDataRow))", cached: "\(totalUnits)", style: 4),
                formulaCell(ref: "J\(totalRow)", formula: "SUM(J2:J\(lastDataRow))", cached: String(format: "%.2f", totalValue), style: 5)
            ])
        }

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <cols>
            <col min="1" max="1" width="28" customWidth="1"/>
            <col min="2" max="2" width="18" customWidth="1"/>
            <col min="3" max="3" width="26" customWidth="1"/>
            <col min="4" max="6" width="16" customWidth="1"/>
            <col min="7" max="10" width="14" customWidth="1"/>
            <col min="11" max="14" width="18" customWidth="1"/>
          </cols>
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """
    }

    private static func globalSummarySheetXML(
        supplies: [Supply],
        userLookup: [String: AppUser]
    ) -> String {
        let totalUnits = supplies.reduce(0) { $0 + $1.quantity }
        let totalValue = supplies.reduce(0.0) { $0 + $1.totalValue }
        let lowStock = supplies.filter { Supply.resolvedStatus(quantity: $0.quantity, minimumStock: $0.minimumStock) == .lowStock }.count
        let outOfStock = supplies.filter { Supply.resolvedStatus(quantity: $0.quantity, minimumStock: $0.minimumStock) == .outOfStock }.count
        let expiring = supplies.filter { $0.needsExpirationAttention }.count
        let uniqueOwners = Set(supplies.map(\.ownerUserId).filter { !$0.isEmpty }).count
        let activeAccounts = userLookup.values.filter(\.isActive).count

        var rowsXML = rowXML(index: 1, cells: [
            textCell(ref: "A1", value: "Global Analytics Metric", style: 1),
            textCell(ref: "B1", value: "Value", style: 1)
        ])
        rowsXML += rowXML(index: 2, cells: [
            textCell(ref: "A2", value: "Total Global Products", style: 0),
            numberCell(ref: "B2", value: "\(supplies.count)", style: 2)
        ])
        rowsXML += rowXML(index: 3, cells: [
            textCell(ref: "A3", value: "Total Global Units", style: 0),
            numberCell(ref: "B3", value: "\(totalUnits)", style: 2)
        ])
        rowsXML += rowXML(index: 4, cells: [
            textCell(ref: "A4", value: "Total Global Valuation", style: 0),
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
            numberCell(ref: "B7", value: "\(expiring)", style: 2)
        ])
        rowsXML += rowXML(index: 8, cells: [
            textCell(ref: "A8", value: "Inventory Owners Represented", style: 0),
            numberCell(ref: "B8", value: "\(uniqueOwners)", style: 2)
        ])
        rowsXML += rowXML(index: 9, cells: [
            textCell(ref: "A9", value: "Known Active Users", style: 0),
            numberCell(ref: "B9", value: "\(activeAccounts)", style: 2)
        ])

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <cols>
            <col min="1" max="1" width="30" customWidth="1"/>
            <col min="2" max="2" width="18" customWidth="1"/>
          </cols>
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """
    }

    static func generateRestockListPDFData(for supplies: [Supply]) -> Data {
        let restockItems = restockNeededSupplies(from: supplies)
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let totalOrderUnits = restockItems.reduce(0) { $0 + $1.suggestedReorderQuantity }
        let totalBudget = restockItems.reduce(0.0) { $0 + (Double($1.suggestedReorderQuantity) * $1.unitPrice) }

        return renderer.pdfData { context in
            let marginX: CGFloat = 36
            let contentWidth = pageRect.width - marginX * 2
            var cursorY: CGFloat = 36

            func drawHeader(pageNumber: Int) {
                let cg = context.cgContext
                UIColor.white.setFill()
                cg.fill(pageRect)

                let titleAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 18, weight: .bold),
                    .foregroundColor: UIColor.label
                ]
                ("CraftStock Restock Order List" as NSString).draw(
                    at: CGPoint(x: marginX, y: cursorY),
                    withAttributes: titleAttr
                )

                let metaAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 10, weight: .medium),
                    .foregroundColor: UIColor.secondaryLabel
                ]
                let dateText = "Generated \(Date().englishFormatted(date: .abbreviated, time: .shortened)) • Page \(pageNumber)"
                let dateSize = (dateText as NSString).size(withAttributes: metaAttr)
                (dateText as NSString).draw(
                    at: CGPoint(x: pageRect.width - marginX - dateSize.width, y: cursorY + 5),
                    withAttributes: metaAttr
                )

                cursorY += 26
                let summaryText = "\(restockItems.count) products needing restock • Order +\(totalOrderUnits) pcs • Est. budget $\(String(format: "%.2f", totalBudget))"
                let summaryAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 11.5, weight: .semibold),
                    .foregroundColor: UIColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1)
                ]
                (summaryText as NSString).draw(
                    at: CGPoint(x: marginX, y: cursorY),
                    withAttributes: summaryAttr
                )

                cursorY += 22
                cg.setStrokeColor(UIColor.systemGray4.cgColor)
                cg.setLineWidth(0.75)
                cg.move(to: CGPoint(x: marginX, y: cursorY))
                cg.addLine(to: CGPoint(x: pageRect.width - marginX, y: cursorY))
                cg.strokePath()
                cursorY += 14
            }

            var pageNumber = 1
            context.beginPage()
            drawHeader(pageNumber: pageNumber)

            if restockItems.isEmpty {
                let emptyAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 13, weight: .medium),
                    .foregroundColor: UIColor.secondaryLabel
                ]
                ("All existing products are currently above their minimum stock threshold." as NSString).draw(
                    in: CGRect(x: marginX, y: cursorY + 12, width: contentWidth, height: 24),
                    withAttributes: emptyAttr
                )
                return
            }

            for item in restockItems {
                let hasSupplierOrURL = !item.supplierName.trimmed.isEmpty || item.resolvedReorderURL != nil
                let rowHeight: CGFloat = hasSupplierOrURL ? 78 : 62
                if cursorY + rowHeight > pageRect.height - 36 {
                    pageNumber += 1
                    context.beginPage()
                    cursorY = 36
                    drawHeader(pageNumber: pageNumber)
                }

                let cg = context.cgContext
                let cardRect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: rowHeight)
                UIColor(white: 0.985, alpha: 1).setFill()
                UIBezierPath(roundedRect: cardRect, cornerRadius: 10).fill()
                cg.setStrokeColor(UIColor.systemGray4.cgColor)
                cg.setLineWidth(0.75)
                cg.addPath(UIBezierPath(roundedRect: cardRect, cornerRadius: 10).cgPath)
                cg.strokePath()

                // Color swatch circle
                let swatchColor = UIColor(Color(hex: item.swatchHex))
                let swatchRect = CGRect(x: cardRect.minX + 12, y: cardRect.minY + 14, width: 16, height: 16)
                swatchColor.setFill()
                UIBezierPath(ovalIn: swatchRect).fill()

                let resolvedStatus = Supply.resolvedStatus(quantity: item.quantity, minimumStock: item.minimumStock)
                let statusText = resolvedStatus.rawValue
                let statusColor: UIColor = resolvedStatus == .outOfStock
                    ? UIColor.systemRed
                    : UIColor.systemOrange
                let statusBg = statusColor.withAlphaComponent(0.14)
                let statusAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 9.5, weight: .bold),
                    .foregroundColor: statusColor
                ]
                let statusSize = (statusText as NSString).size(withAttributes: statusAttr)
                let statusPillRect = CGRect(
                    x: cardRect.maxX - 12 - (statusSize.width + 16),
                    y: cardRect.minY + 11,
                    width: statusSize.width + 16,
                    height: 19
                )
                statusBg.setFill()
                UIBezierPath(roundedRect: statusPillRect, cornerRadius: 9.5).fill()
                (statusText as NSString).draw(
                    in: CGRect(x: statusPillRect.minX + 8, y: statusPillRect.minY + 3.5, width: statusSize.width, height: 13),
                    withAttributes: statusAttr
                )

                let nameX = swatchRect.maxX + 10
                let nameWidth = statusPillRect.minX - 10 - nameX
                let nameAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 13, weight: .bold),
                    .foregroundColor: UIColor.label
                ]
                (item.name as NSString).draw(
                    in: CGRect(x: nameX, y: cardRect.minY + 11, width: max(120, nameWidth), height: 18),
                    withAttributes: nameAttr
                )

                let orderQty = item.suggestedReorderQuantity
                let lineCost = Double(orderQty) * item.unitPrice
                let location = item.storageLocation.trimmed.isEmpty ? "Unassigned" : item.storageLocation.trimmed
                let detailLine = "Stock: \(item.quantity) pcs (Min \(item.minimumStock))  •  Order +\(orderQty) pcs  •  Est. $\(String(format: "%.2f", lineCost))  •  \(location)"
                let detailAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 10.5, weight: .medium),
                    .foregroundColor: UIColor.darkGray
                ]
                (detailLine as NSString).draw(
                    in: CGRect(x: nameX, y: cardRect.minY + 34, width: cardRect.width - 24 - (nameX - cardRect.minX), height: 16),
                    withAttributes: detailAttr
                )

                if hasSupplierOrURL {
                    var parts: [String] = []
                    if !item.supplierName.trimmed.isEmpty {
                        parts.append("Supplier: \(item.supplierName.trimmed)")
                    }
                    if !item.colorCode.trimmed.isEmpty {
                        parts.append("SKU: \(item.colorCode.trimmed)")
                    }
                    if let url = item.resolvedReorderURL {
                        parts.append(url.absoluteString)
                    }
                    let extraAttr: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 9.5, weight: .regular),
                        .foregroundColor: UIColor.secondaryLabel
                    ]
                    (parts.joined(separator: "  •  ") as NSString).draw(
                        in: CGRect(x: nameX, y: cardRect.minY + 53, width: cardRect.width - 24 - (nameX - cardRect.minX), height: 15),
                        withAttributes: extraAttr
                    )
                }

                cursorY += rowHeight + 10
            }
        }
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

    private static let restockContentTypesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
      <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
      <Default Extension="xml" ContentType="application/xml"/>
      <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
      <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
      <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
    </Types>
    """

    private static let restockWorkbookXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
      <sheets>
        <sheet name="Restock List" sheetId="1" r:id="rId1"/>
      </sheets>
    </workbook>
    """

    private static let restockWorkbookRelsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
      <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
    </Relationships>
    """

    private static func inventorySheetXML(supplies: [Supply]) -> String {
        let headers = [
            "Name", "Category", "Brand", "Shade", "SKU", "Barcode",
            "Quantity", "Minimum Stock", "Unit Price", "Total Value",
            "Status", "Storage Location", "Supplier", "Reorder Link",
            "Purchase Date", "Expiration Date", "Notes"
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
            let resolvedStatus = Supply.resolvedStatus(quantity: item.quantity, minimumStock: item.minimumStock)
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
                textCell(ref: "K\(row)", value: resolvedStatus.rawValue, style: 0),
                textCell(ref: "L\(row)", value: item.storageLocation, style: 0),
                textCell(ref: "M\(row)", value: item.supplierName, style: 0),
                textCell(ref: "N\(row)", value: item.resolvedReorderURL?.absoluteString ?? item.reorderURL, style: 0),
                textCell(ref: "O\(row)", value: purchased, style: 0),
                textCell(ref: "P\(row)", value: expires, style: 0),
                textCell(ref: "Q\(row)", value: item.usageNotes, style: 0)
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
            <col min="11" max="16" width="18" customWidth="1"/>
            <col min="17" max="17" width="32" customWidth="1"/>
          </cols>
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """
    }

    private static func restockSheetXML(supplies: [Supply]) -> String {
        let headers = [
            "Name", "Category", "Brand", "Shade", "SKU", "Status",
            "Current Qty", "Min Stock", "Order Qty", "Unit Price",
            "Est. Restock Cost", "Storage Location", "Supplier", "Reorder Link"
        ]

        var rowsXML = rowXML(index: 1, cells: headers.enumerated().map { col, title in
            textCell(ref: "\(colName(col))1", value: title, style: 1)
        })

        for (offset, item) in supplies.enumerated() {
            let row = offset + 2
            let resolvedStatus = Supply.resolvedStatus(quantity: item.quantity, minimumStock: item.minimumStock)
            let orderQty = item.suggestedReorderQuantity
            let lineCost = Double(orderQty) * item.unitPrice
            let cells = [
                textCell(ref: "A\(row)", value: item.name, style: 0),
                textCell(ref: "B\(row)", value: item.category.rawValue, style: 0),
                textCell(ref: "C\(row)", value: item.brand, style: 0),
                textCell(ref: "D\(row)", value: item.shade, style: 0),
                textCell(ref: "E\(row)", value: item.colorCode, style: 0),
                textCell(ref: "F\(row)", value: resolvedStatus.rawValue, style: 0),
                numberCell(ref: "G\(row)", value: "\(item.quantity)", style: 2),
                numberCell(ref: "H\(row)", value: "\(item.minimumStock)", style: 2),
                numberCell(ref: "I\(row)", value: "\(orderQty)", style: 2),
                numberCell(ref: "J\(row)", value: String(format: "%.2f", item.unitPrice), style: 3),
                numberCell(ref: "K\(row)", value: String(format: "%.2f", lineCost), style: 3),
                textCell(ref: "L\(row)", value: item.storageLocation, style: 0),
                textCell(ref: "M\(row)", value: item.supplierName, style: 0),
                textCell(ref: "N\(row)", value: item.resolvedReorderURL?.absoluteString ?? item.reorderURL, style: 0)
            ]
            rowsXML += rowXML(index: row, cells: cells)
        }

        if !supplies.isEmpty {
            let totalRow = supplies.count + 2
            let lastDataRow = supplies.count + 1
            let totalOrderUnits = supplies.reduce(0) { $0 + $1.suggestedReorderQuantity }
            let totalBudget = supplies.reduce(0.0) { $0 + (Double($1.suggestedReorderQuantity) * $1.unitPrice) }
            let totalCells = [
                textCell(ref: "A\(totalRow)", value: "Total", style: 4),
                formulaCell(ref: "I\(totalRow)", formula: "SUM(I2:I\(lastDataRow))", cached: "\(totalOrderUnits)", style: 4),
                formulaCell(ref: "K\(totalRow)", formula: "SUM(K2:K\(lastDataRow))", cached: String(format: "%.2f", totalBudget), style: 5)
            ]
            rowsXML += rowXML(index: totalRow, cells: totalCells)
        }

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <cols>
            <col min="1" max="1" width="26" customWidth="1"/>
            <col min="2" max="5" width="16" customWidth="1"/>
            <col min="6" max="11" width="15" customWidth="1"/>
            <col min="12" max="14" width="22" customWidth="1"/>
          </cols>
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """
    }

    private static func summarySheetXML(supplies: [Supply]) -> String {
        let totalUnits = supplies.reduce(0) { $0 + $1.quantity }
        let totalValue = supplies.reduce(0) { $0 + $1.totalValue }
        let lowStock = supplies.filter { Supply.resolvedStatus(quantity: $0.quantity, minimumStock: $0.minimumStock) == .lowStock }.count
        let outOfStock = supplies.filter { Supply.resolvedStatus(quantity: $0.quantity, minimumStock: $0.minimumStock) == .outOfStock }.count
        let expiringSoon = supplies.filter { $0.needsExpirationAttention }.count
        let restockItems = restockNeededSupplies(from: supplies)
        let restockBudget = restockItems.reduce(0.0) { $0 + (Double($1.suggestedReorderQuantity) * $1.unitPrice) }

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
        rowsXML += rowXML(index: 8, cells: [
            textCell(ref: "A8", value: "Products Needing Restock", style: 0),
            numberCell(ref: "B8", value: "\(restockItems.count)", style: 2)
        ])
        rowsXML += rowXML(index: 9, cells: [
            textCell(ref: "A9", value: "Est. Restock Budget", style: 0),
            numberCell(ref: "B9", value: String(format: "%.2f", restockBudget), style: 3)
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
        let validXMLScalars = value.unicodeScalars.filter { scalar in
            let v = scalar.value
            return v == 0x09 || v == 0x0A || v == 0x0D || (v >= 0x20 && v <= 0xD7FF) || (v >= 0xE000 && v <= 0xFFFD) || (v >= 0x10000 && v <= 0x10FFFF)
        }
        return String(String.UnicodeScalarView(validXMLScalars))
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
