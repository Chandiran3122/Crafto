import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Vision

/// Shareable multi-tag printable PDF sheet generated lazily when the user exports shelf labels.
struct InventoryLabelSheetPDFDocument: Transferable {
    let supplies: [Supply]
    let fileName: String

    init(supplies: [Supply], fileName: String = "Crafto_ShelfLabels.pdf") {
        self.supplies = supplies
        self.fileName = fileName
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { document in
            let url = try SupplyCodeService.writeBatchLabelSheetPDF(
                for: document.supplies,
                fileName: document.fileName
            )
            return SentTransferredFile(url, allowAccessingOriginalFile: true)
        }
    }
}

/// Shareable single-product PDF (either full product details + codes, or barcode-only).
struct SingleProductLabelPDFDocument: Transferable {
    enum Kind {
        case fullDetails
        case barcodeOnly
    }

    let supply: Supply
    let kind: Kind

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { document in
            let url = try SupplyCodeService.writeSingleProductPDF(
                for: document.supply,
                kind: document.kind
            )
            return SentTransferredFile(url, allowAccessingOriginalFile: true)
        }
    }
}

/// Shareable QR-code-only PNG image exported when the user shares from the QR Code tab.
struct QRCodeImageDocument: Transferable {
    let supply: Supply

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { document in
            let url = try SupplyCodeService.writeQRCodeImageFile(for: document.supply)
            return SentTransferredFile(url, allowAccessingOriginalFile: true)
        }
    }
}

/// Encodes, decodes, matches, and generates QR codes & Code 128 barcodes for Crafto supplies.
enum SupplyCodeService {
    enum ParsedScanCode: Equatable {
        case supplyUUID(UUID)
        case code(String)
    }

    static let qrScheme = "craftstock"
    private static let ciContext = CIContext()

    /// Deep-link QR payload uniquely identifying a supply record.
    static func qrPayload(for supply: Supply) -> String {
        "\(qrScheme)://supply/\(supply.id.uuidString)"
    }

    /// Parses a scanned string into either a Crafto supply UUID or a raw barcode/SKU string.
    static func parseScannedPayload(_ rawValue: String) -> ParsedScanCode {
        let trimmed = rawValue.trimmed
        guard !trimmed.isEmpty else { return .code("") }

        if let url = URL(string: trimmed),
           url.scheme?.lowercased() == qrScheme,
           url.host?.lowercased() == "supply" {
            let candidate = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if let uuid = UUID(uuidString: candidate) {
                return .supplyUUID(uuid)
            }
        }

        if let uuid = UUID(uuidString: trimmed) {
            return .supplyUUID(uuid)
        }

        return .code(trimmed)
    }

    /// Matches a scanned QR payload, barcode, or SKU code against the provided supply list.
    static func findSupply(forScannedCode rawValue: String, in supplies: [Supply]) -> Supply? {
        let trimmed = rawValue.trimmed
        guard !trimmed.isEmpty else { return nil }

        switch parseScannedPayload(trimmed) {
        case .supplyUUID(let id):
            return supplies.first { $0.id == id }
        case .code(let code):
            if let barcodeMatch = supplies.first(where: {
                let candidate = $0.barcode.trimmed
                return !candidate.isEmpty && candidate.compare(code, options: .caseInsensitive) == .orderedSame
            }) {
                return barcodeMatch
            }

            if let skuMatch = supplies.first(where: {
                let candidate = $0.colorCode.trimmed
                return !candidate.isEmpty && candidate.compare(code, options: .caseInsensitive) == .orderedSame
            }) {
                return skuMatch
            }

            // Normalize EAN-13 / UPC-A leading zero differences (e.g. 012345678905 vs 12345678905).
            let normalizedDigits = normalizedNumericBarcode(code)
            if let normalizedDigits {
                if let normalizedMatch = supplies.first(where: {
                    let storedDigits = normalizedNumericBarcode($0.barcode.trimmed)
                    return storedDigits == normalizedDigits
                }) {
                    return normalizedMatch
                }
            }

            // Fallback: match auto-generated 8-character short ID barcodes when barcode & SKU are blank.
            if code.count == 8,
               let fallbackMatch = supplies.first(where: {
                   $0.barcode.trimmed.isEmpty &&
                   $0.colorCode.trimmed.isEmpty &&
                   $0.preferredLinearBarcodeValue.compare(code, options: .caseInsensitive) == .orderedSame
               }) {
                return fallbackMatch
            }

            return nil
        }
    }

    /// Generates a crisp QR code `UIImage` with a white quiet-zone border for reliable scanning.
    static func generateQRCodeImage(from payload: String, scale: CGFloat = 10) -> UIImage? {
        let trimmed = payload.trimmed
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return nil }

        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let transformed = outputImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = ciContext.createCGImage(transformed, from: transformed.extent) else { return nil }

        let quietMargin = max(16, scale * 2)
        let canvasSize = CGSize(
            width: CGFloat(cgImage.width) + quietMargin * 2,
            height: CGFloat(cgImage.height) + quietMargin * 2
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: canvasSize, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))
            ctx.cgContext.interpolationQuality = .none
            UIImage(cgImage: cgImage).draw(
                in: CGRect(
                    x: quietMargin,
                    y: quietMargin,
                    width: CGFloat(cgImage.width),
                    height: CGFloat(cgImage.height)
                )
            )
        }
    }

    /// Generates a crisp Code 128 linear barcode `UIImage` for ASCII barcode/SKU strings.
    static func generateBarcodeImage(from code: String, scaleX: CGFloat = 3, scaleY: CGFloat = 3) -> UIImage? {
        let trimmed = code.trimmed
        guard !trimmed.isEmpty, let asciiData = trimmed.data(using: .ascii) else { return nil }

        let filter = CIFilter.code128BarcodeGenerator()
        filter.message = asciiData
        filter.quietSpace = 10
        filter.barcodeHeight = 56

        guard let outputImage = filter.outputImage else { return nil }
        let transformed = outputImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        guard let cgImage = ciContext.createCGImage(transformed, from: transformed.extent) else { return nil }

        let verticalPadding: CGFloat = 10
        let horizontalPadding: CGFloat = 10
        let canvasSize = CGSize(
            width: CGFloat(cgImage.width) + horizontalPadding * 2,
            height: CGFloat(cgImage.height) + verticalPadding * 2
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: canvasSize, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))
            ctx.cgContext.interpolationQuality = .none
            UIImage(cgImage: cgImage).draw(
                in: CGRect(
                    x: horizontalPadding,
                    y: verticalPadding,
                    width: CGFloat(cgImage.width),
                    height: CGFloat(cgImage.height)
                )
            )
        }
    }

    /// Detects barcodes and QR codes inside a still image using Vision with a CoreImage QR fallback
    /// so photo scanning works reliably on both physical devices and the iOS Simulator.
    static func detectCodes(in image: UIImage) async -> [String] {
        let resolvedCGImage: CGImage? = image.cgImage ?? image.ciImage.flatMap {
            ciContext.createCGImage($0, from: $0.extent)
        }
        guard let cgImage = resolvedCGImage else { return [] }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)

        return await Task.detached(priority: .userInitiated) {
            let ciImage = CIImage(cgImage: cgImage).oriented(orientation)
            var detected: [String] = []
            var seen = Set<String>()

            let request = VNDetectBarcodesRequest()
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            if (try? handler.perform([request])) != nil {
                for observation in request.results ?? [] {
                    if let payload = observation.payloadStringValue?.trimmed,
                       !payload.isEmpty,
                       seen.insert(payload).inserted {
                        detected.append(payload)
                    }
                }
            }

            if detected.isEmpty,
               let qrDetector = CIDetector(
                   ofType: CIDetectorTypeQRCode,
                   context: ciContext,
                   options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
               ) {
                let features = qrDetector.features(in: ciImage)
                for case let qrFeature as CIQRCodeFeature in features {
                    if let payload = qrFeature.messageString?.trimmed,
                       !payload.isEmpty,
                       seen.insert(payload).inserted {
                        detected.append(payload)
                    }
                }
            }

            return detected
        }.value
    }

    private static func normalizedNumericBarcode(_ value: String) -> String? {
        guard value.count >= 8, value.allSatisfy(\.isNumber) else { return nil }
        let stripped = String(value.drop(while: { $0 == "0" }))
        return stripped.isEmpty ? nil : stripped
    }

    // MARK: - Batch Printable Shelf Label Sheet (PDF)

    static func writeBatchLabelSheetPDF(
        for supplies: [Supply],
        fileName: String = "Crafto_ShelfLabels.pdf"
    ) throws -> URL {
        let data = generateBatchLabelSheetPDFData(for: supplies)
        let sanitizedName = fileName.hasSuffix(".pdf") ? fileName : "\(fileName).pdf"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(sanitizedName)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func generateBatchLabelSheetPDFData(for supplies: [Supply]) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter @ 72pt
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let columns = 2
        let rows = 4
        let perPage = columns * rows
        let pageCount = max(1, Int(ceil(Double(supplies.count) / Double(perPage))))

        let marginX: CGFloat = 28
        let headerHeight: CGFloat = 48
        let marginBottom: CGFloat = 28
        let colSpacing: CGFloat = 14
        let rowSpacing: CGFloat = 14

        let cellWidth = (pageRect.width - marginX * 2 - colSpacing * CGFloat(columns - 1)) / CGFloat(columns)
        let cellHeight = (pageRect.height - headerHeight - marginBottom - rowSpacing * CGFloat(rows - 1) - 18) / CGFloat(rows)

        return renderer.pdfData { context in
            for pageIndex in 0..<pageCount {
                context.beginPage()
                let cg = context.cgContext

                UIColor.white.setFill()
                cg.fill(pageRect)

                let titleAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 13, weight: .bold),
                    .foregroundColor: UIColor(red: 0.12, green: 0.13, blue: 0.22, alpha: 1)
                ]
                let metaAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 9.5, weight: .medium),
                    .foregroundColor: UIColor.secondaryLabel
                ]
                ("Crafto Printable Shelf Labels" as NSString).draw(
                    at: CGPoint(x: marginX, y: 20),
                    withAttributes: titleAttr
                )
                let metaText = "\(supplies.count) Labels • Page \(pageIndex + 1) of \(pageCount) • Cut along dashed guides"
                let metaSize = (metaText as NSString).size(withAttributes: metaAttr)
                (metaText as NSString).draw(
                    at: CGPoint(x: pageRect.width - marginX - metaSize.width, y: 22),
                    withAttributes: metaAttr
                )

                cg.setStrokeColor(UIColor.systemGray4.cgColor)
                cg.setLineWidth(0.75)
                cg.move(to: CGPoint(x: marginX, y: 42))
                cg.addLine(to: CGPoint(x: pageRect.width - marginX, y: 42))
                cg.strokePath()

                if supplies.isEmpty {
                    let emptyAttr: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 13, weight: .medium),
                        .foregroundColor: UIColor.secondaryLabel
                    ]
                    ("No supplies selected for label export." as NSString).draw(
                        at: CGPoint(x: marginX, y: 80),
                        withAttributes: emptyAttr
                    )
                    continue
                }

                let startIdx = pageIndex * perPage
                let endIdx = min(supplies.count, startIdx + perPage)
                for (offset, supplyIndex) in (startIdx..<endIdx).enumerated() {
                    let supply = supplies[supplyIndex]
                    let col = offset % columns
                    let row = offset / columns
                    let x = marginX + CGFloat(col) * (cellWidth + colSpacing)
                    let y = headerHeight + 10 + CGFloat(row) * (cellHeight + rowSpacing)
                    let cardRect = CGRect(x: x, y: y, width: cellWidth, height: cellHeight)
                    drawShelfLabelCell(supply: supply, in: cardRect, context: cg)
                }
            }
        }
    }

    private static func drawShelfLabelCell(supply: Supply, in rect: CGRect, context cg: CGContext) {
        let cardPath = UIBezierPath(roundedRect: rect, cornerRadius: 14)
        UIColor.white.setFill()
        cardPath.fill()

        cg.saveGState()
        cg.setStrokeColor(UIColor.systemGray3.cgColor)
        cg.setLineWidth(0.85)
        cg.setLineDash(phase: 0, lengths: [4, 3])
        cg.addPath(cardPath.cgPath)
        cg.strokePath()
        cg.restoreGState()

        let padX: CGFloat = 12
        let padY: CGFloat = 11

        // Header: Circle Swatch + Product Name / Brand • Shade + Location Capsule
        let swatchSize: CGFloat = 24
        let swatchRect = CGRect(x: rect.minX + padX, y: rect.minY + padY + 6, width: swatchSize, height: swatchSize)
        let swatchColor = UIColor(hexString: supply.swatchHex) ?? UIColor.systemBlue
        swatchColor.setFill()
        UIBezierPath(ovalIn: swatchRect).fill()
        cg.saveGState()
        cg.setStrokeColor(UIColor.black.withAlphaComponent(0.12).cgColor)
        cg.setLineWidth(0.75)
        cg.strokeEllipse(in: swatchRect)
        cg.restoreGState()

        let locationText = supply.storageLocation.trimmed.isEmpty ? "Unassigned" : supply.storageLocation.trimmed
        let locAttr: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8.5, weight: .bold),
            .foregroundColor: UIColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1)
        ]
        let locSize = (locationText as NSString).size(withAttributes: locAttr)
        let pillWidth = min(locSize.width + 14, rect.width * 0.34)
        let pillRect = CGRect(x: rect.maxX - padX - pillWidth, y: rect.minY + padY + 4, width: pillWidth, height: 18)
        UIColor(red: 0.93, green: 0.94, blue: 1.0, alpha: 1).setFill()
        UIBezierPath(roundedRect: pillRect, cornerRadius: 9).fill()
        let pillParagraph = NSMutableParagraphStyle()
        pillParagraph.alignment = .center
        pillParagraph.lineBreakMode = .byTruncatingTail
        var centeredLocAttr = locAttr
        centeredLocAttr[.paragraphStyle] = pillParagraph
        (locationText as NSString).draw(
            in: CGRect(x: pillRect.minX + 5, y: pillRect.minY + 3.5, width: pillRect.width - 10, height: 12),
            withAttributes: centeredLocAttr
        )

        let textX = swatchRect.maxX + 9
        let textWidth = max(60, pillRect.minX - 6 - textX)
        let textParagraph = NSMutableParagraphStyle()
        textParagraph.lineBreakMode = .byTruncatingTail
        let nameAttr: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 11, weight: .bold),
            .foregroundColor: UIColor.label,
            .paragraphStyle: textParagraph
        ]
        (supply.name as NSString).draw(
            in: CGRect(x: textX, y: rect.minY + padY, width: textWidth, height: 28),
            withAttributes: nameAttr
        )

        let subtitleParts = [
            supply.brand.trimmed,
            supply.shade.trimmed
        ].filter { !$0.isEmpty }
        let subtitle = subtitleParts.joined(separator: " • ")
        let subAttr: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8.5, weight: .regular),
            .foregroundColor: UIColor.secondaryLabel,
            .paragraphStyle: textParagraph
        ]
        if !subtitle.isEmpty {
            (subtitle as NSString).draw(
                in: CGRect(x: textX, y: rect.minY + padY + 29, width: textWidth + pillWidth, height: 12),
                withAttributes: subAttr
            )
        }

        // Divider line matching shelf label card
        let dividerY = rect.minY + 58
        cg.saveGState()
        cg.setStrokeColor(UIColor.systemGray5.cgColor)
        cg.setLineWidth(0.75)
        cg.move(to: CGPoint(x: rect.minX + padX, y: dividerY))
        cg.addLine(to: CGPoint(x: rect.maxX - padX, y: dividerY))
        cg.strokePath()
        cg.restoreGState()

        // Bottom Codes Section: QR Box (left) + Barcode Box & Barcode/SKU captions (right)
        let codeTop = dividerY + 8
        let availableHeight = rect.maxY - padY - codeTop
        let qrBoxSize = min(78, availableHeight)
        let qrBoxRect = CGRect(x: rect.minX + padX, y: codeTop, width: qrBoxSize, height: qrBoxSize)
        UIColor.white.setFill()
        UIBezierPath(roundedRect: qrBoxRect, cornerRadius: 8).fill()
        cg.saveGState()
        cg.setStrokeColor(UIColor.systemGray5.cgColor)
        cg.setLineWidth(0.75)
        cg.addPath(UIBezierPath(roundedRect: qrBoxRect, cornerRadius: 8).cgPath)
        cg.strokePath()
        cg.restoreGState()

        if let qrImage = generateQRCodeImage(from: qrPayload(for: supply), scale: 5) {
            let insetRect = qrBoxRect.insetBy(dx: 4, dy: 4)
            cg.saveGState()
            cg.interpolationQuality = .none
            qrImage.draw(in: insetRect)
            cg.restoreGState()
        }

        let barX = qrBoxRect.maxX + 10
        let barWidth = max(50, rect.maxX - padX - barX)
        let barcodeBoxHeight = max(34, qrBoxSize - 22)
        let barcodeBoxRect = CGRect(x: barX, y: codeTop + 2, width: barWidth, height: barcodeBoxHeight)
        UIColor.white.setFill()
        UIBezierPath(roundedRect: barcodeBoxRect, cornerRadius: 8).fill()
        cg.saveGState()
        cg.setStrokeColor(UIColor.systemGray5.cgColor)
        cg.setLineWidth(0.75)
        cg.addPath(UIBezierPath(roundedRect: barcodeBoxRect, cornerRadius: 8).cgPath)
        cg.strokePath()
        cg.restoreGState()

        if let barcodeImage = generateBarcodeImage(from: supply.preferredLinearBarcodeValue, scaleX: 2, scaleY: 2) {
            let insetBar = barcodeBoxRect.insetBy(dx: 8, dy: 5)
            cg.saveGState()
            cg.interpolationQuality = .none
            barcodeImage.draw(in: insetBar)
            cg.restoreGState()
        }

        let captionY = barcodeBoxRect.maxY + 6
        let skuTrimmed = supply.colorCode.trimmed
        let skuText = skuTrimmed.isEmpty ? "" : "SKU \(skuTrimmed)"
        let skuParagraph = NSMutableParagraphStyle()
        skuParagraph.alignment = .right
        skuParagraph.lineBreakMode = .byTruncatingTail
        let skuAttr: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 7.5, weight: .semibold),
            .foregroundColor: UIColor.secondaryLabel,
            .paragraphStyle: skuParagraph
        ]
        let skuWidth: CGFloat = skuText.isEmpty ? 0 : min(74, (skuText as NSString).size(withAttributes: skuAttr).width + 4)

        let codeAttr: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: 8.5, weight: .semibold),
            .foregroundColor: UIColor.label,
            .paragraphStyle: textParagraph
        ]
        (supply.preferredLinearBarcodeValue as NSString).draw(
            in: CGRect(x: barX, y: captionY, width: max(30, barWidth - skuWidth - 4), height: 12),
            withAttributes: codeAttr
        )

        if !skuText.isEmpty {
            (skuText as NSString).draw(
                in: CGRect(x: barX + barWidth - skuWidth, y: captionY + 0.5, width: skuWidth, height: 12),
                withAttributes: skuAttr
            )
        }
    }

    // MARK: - Single-Product PDF & QR Image Export

    static func writeSingleProductPDF(
        for supply: Supply,
        kind: SingleProductLabelPDFDocument.Kind
    ) throws -> URL {
        let data: Data
        let suffix: String
        switch kind {
        case .fullDetails:
            data = generateProductDetailsPDFData(for: supply)
            suffix = "Label"
        case .barcodeOnly:
            data = generateBarcodeOnlyPDFData(for: supply)
            suffix = "Barcode"
        }
        let slug = sanitizedFileStem(for: supply.name)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Crafto_\(slug)_\(suffix).pdf")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func writeQRCodeImageFile(for supply: Supply) throws -> URL {
        guard let qrImage = generateQRCodeImage(from: qrPayload(for: supply), scale: 14),
              let pngData = qrImage.pngData() else {
            throw CocoaError(.fileWriteUnknown)
        }
        let slug = sanitizedFileStem(for: supply.name)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Crafto_\(slug)_QRCode.png")
        try pngData.write(to: url, options: .atomic)
        return url
    }

    /// Generates a full-page single-product PDF containing all product details, QR code, and barcode.
    static func generateProductDetailsPDFData(for supply: Supply) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter @ 72pt
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        return renderer.pdfData { context in
            context.beginPage()
            let cg = context.cgContext

            UIColor.white.setFill()
            cg.fill(pageRect)

            let marginX: CGFloat = 36
            let contentWidth = pageRect.width - marginX * 2
            var cursorY: CGFloat = 34

            // Header bar
            let headerTitleAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 13, weight: .bold),
                .foregroundColor: UIColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1)
            ]
            let headerDateAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10, weight: .medium),
                .foregroundColor: UIColor.secondaryLabel
            ]
            ("Crafto Product Label & Details" as NSString).draw(
                at: CGPoint(x: marginX, y: cursorY),
                withAttributes: headerTitleAttr
            )
            let dateText = Date().englishFormatted(date: .abbreviated, time: .shortened)
            let dateSize = (dateText as NSString).size(withAttributes: headerDateAttr)
            (dateText as NSString).draw(
                at: CGPoint(x: pageRect.width - marginX - dateSize.width, y: cursorY + 2),
                withAttributes: headerDateAttr
            )

            cursorY += 24
            cg.setStrokeColor(UIColor.systemGray4.cgColor)
            cg.setLineWidth(0.75)
            cg.move(to: CGPoint(x: marginX, y: cursorY))
            cg.addLine(to: CGPoint(x: pageRect.width - marginX, y: cursorY))
            cg.strokePath()
            cursorY += 18

            // Product Title + Location Banner (Shelf-Label style)
            let accentColor = UIColor(hexString: supply.swatchHex) ?? UIColor.systemBlue
            let swatchRect = CGRect(x: marginX, y: cursorY + 7, width: 32, height: 32)
            accentColor.setFill()
            UIBezierPath(ovalIn: swatchRect).fill()
            cg.saveGState()
            cg.setStrokeColor(UIColor.black.withAlphaComponent(0.12).cgColor)
            cg.setLineWidth(0.75)
            cg.strokeEllipse(in: swatchRect)
            cg.restoreGState()

            let locationText = supply.storageLocation.trimmed.isEmpty ? "Unassigned" : supply.storageLocation.trimmed
            let locAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10, weight: .bold),
                .foregroundColor: UIColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1)
            ]
            let locSize = (locationText as NSString).size(withAttributes: locAttr)
            let pillWidth = min(locSize.width + 18, 180)
            let pillRect = CGRect(
                x: pageRect.width - marginX - pillWidth,
                y: cursorY + 6,
                width: pillWidth,
                height: 22
            )
            UIColor(red: 0.93, green: 0.94, blue: 1.0, alpha: 1).setFill()
            UIBezierPath(roundedRect: pillRect, cornerRadius: 11).fill()
            (locationText as NSString).draw(
                in: CGRect(x: pillRect.minX + 9, y: pillRect.minY + 4.5, width: pillRect.width - 18, height: 14),
                withAttributes: locAttr
            )

            let titleX = swatchRect.maxX + 12
            let titleAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 19, weight: .bold),
                .foregroundColor: UIColor.label
            ]
            let titleWidth = pillRect.minX - 10 - titleX
            (supply.name as NSString).draw(
                in: CGRect(x: titleX, y: cursorY, width: max(120, titleWidth), height: 26),
                withAttributes: titleAttr
            )

            let subtitleAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12, weight: .medium),
                .foregroundColor: UIColor.secondaryLabel
            ]
            let subtitleParts = [
                supply.category.rawValue,
                supply.brand.trimmed,
                supply.shade.trimmed
            ].filter { !$0.isEmpty }
            (subtitleParts.joined(separator: " • ") as NSString).draw(
                in: CGRect(x: titleX, y: cursorY + 27, width: contentWidth - 44, height: 18),
                withAttributes: subtitleAttr
            )

            cursorY += 60

            // QR Code + Barcode Card (Shelf-Label style)
            let codesCardRect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: 140)
            UIColor(white: 0.985, alpha: 1).setFill()
            UIBezierPath(roundedRect: codesCardRect, cornerRadius: 14).fill()
            cg.setStrokeColor(UIColor.systemGray4.cgColor)
            cg.setLineWidth(1)
            cg.addPath(UIBezierPath(roundedRect: codesCardRect, cornerRadius: 14).cgPath)
            cg.strokePath()

            let qrBoxRect = CGRect(x: marginX + 16, y: cursorY + 16, width: 108, height: 108)
            UIColor.white.setFill()
            UIBezierPath(roundedRect: qrBoxRect, cornerRadius: 10).fill()
            cg.setStrokeColor(UIColor.systemGray5.cgColor)
            cg.setLineWidth(0.75)
            cg.addPath(UIBezierPath(roundedRect: qrBoxRect, cornerRadius: 10).cgPath)
            cg.strokePath()
            if let qrImage = generateQRCodeImage(from: qrPayload(for: supply), scale: 8) {
                cg.saveGState()
                cg.interpolationQuality = .none
                qrImage.draw(in: qrBoxRect.insetBy(dx: 6, dy: 6))
                cg.restoreGState()
            }

            let barX = qrBoxRect.maxX + 20
            let barWidth = codesCardRect.maxX - 18 - barX
            let barBoxRect = CGRect(x: barX, y: cursorY + 18, width: barWidth, height: 76)
            UIColor.white.setFill()
            UIBezierPath(roundedRect: barBoxRect, cornerRadius: 10).fill()
            cg.setStrokeColor(UIColor.systemGray5.cgColor)
            cg.setLineWidth(0.75)
            cg.addPath(UIBezierPath(roundedRect: barBoxRect, cornerRadius: 10).cgPath)
            cg.strokePath()
            if let barcodeImage = generateBarcodeImage(from: supply.preferredLinearBarcodeValue, scaleX: 3, scaleY: 3) {
                cg.saveGState()
                cg.interpolationQuality = .none
                barcodeImage.draw(in: barBoxRect.insetBy(dx: 12, dy: 8))
                cg.restoreGState()
            }

            let monoAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold),
                .foregroundColor: UIColor.label
            ]
            (supply.preferredLinearBarcodeValue as NSString).draw(
                in: CGRect(x: barX, y: barBoxRect.maxY + 10, width: barWidth * 0.6, height: 18),
                withAttributes: monoAttr
            )
            if !supply.colorCode.trimmed.isEmpty {
                let skuParagraph = NSMutableParagraphStyle()
                skuParagraph.alignment = .right
                let skuAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 11, weight: .semibold),
                    .foregroundColor: UIColor.secondaryLabel,
                    .paragraphStyle: skuParagraph
                ]
                ("SKU \(supply.colorCode.trimmed)" as NSString).draw(
                    in: CGRect(x: barX + barWidth * 0.55, y: barBoxRect.maxY + 10, width: barWidth * 0.45, height: 18),
                    withAttributes: skuAttr
                )
            }

            cursorY = codesCardRect.maxY + 22

            // All Product Details Section
            let sectionHeaderAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 13, weight: .bold),
                .foregroundColor: UIColor.label
            ]
            ("Product Details" as NSString).draw(
                at: CGPoint(x: marginX, y: cursorY),
                withAttributes: sectionHeaderAttr
            )
            cursorY += 22

            var detailRows: [(String, String)] = [
                ("Category", supply.category.rawValue),
                ("Stock Status", "\(supply.stockStatus.rawValue) (\(supply.quantity) pcs)"),
                ("Minimum Threshold", "\(supply.minimumStock) pcs"),
                ("Unit Price", String(format: "$%.2f", supply.unitPrice)),
                ("Total Inventory Value", String(format: "$%.2f", supply.totalValue)),
                ("Storage Location", locationText),
                ("Brand", supply.brand.trimmed.isEmpty ? "—" : supply.brand.trimmed),
                ("Variant / Shade", supply.shade.trimmed.isEmpty ? "—" : supply.shade.trimmed),
                ("SKU Code", supply.colorCode.trimmed.isEmpty ? "—" : supply.colorCode.trimmed),
                ("Barcode", supply.barcode.trimmed.isEmpty ? "Auto (\(supply.preferredLinearBarcodeValue))" : supply.barcode.trimmed),
                ("Purchase Date", supply.purchaseDate.englishFormatted(date: .abbreviated, time: .omitted)),
                ("Stock In / Out", "+\(supply.stockInTotal) in • -\(supply.stockOutTotal) sold")
            ]
            if !supply.supplierName.trimmed.isEmpty {
                detailRows.append(("Supplier", supply.supplierName.trimmed))
            }
            if let expiry = supply.expirationDate {
                detailRows.append(("Expiration Date", expiry.englishFormatted(date: .abbreviated, time: .omitted)))
            }
            if let reorderURL = supply.resolvedReorderURL {
                detailRows.append(("Reorder Link", reorderURL.absoluteString))
            }
            detailRows.append(("QR Payload", qrPayload(for: supply)))

            let labelAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10.5, weight: .semibold),
                .foregroundColor: UIColor.secondaryLabel
            ]
            let valueParagraph = NSMutableParagraphStyle()
            valueParagraph.alignment = .right
            valueParagraph.lineBreakMode = .byTruncatingTail
            let valueAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10.5, weight: .medium),
                .foregroundColor: UIColor.label,
                .paragraphStyle: valueParagraph
            ]

            for (index, row) in detailRows.enumerated() {
                if cursorY > pageRect.height - 80 { break }
                if index % 2 == 0 {
                    UIColor(white: 0.97, alpha: 1).setFill()
                    UIBezierPath(
                        roundedRect: CGRect(x: marginX, y: cursorY - 3, width: contentWidth, height: 22),
                        cornerRadius: 4
                    ).fill()
                }
                (row.0 as NSString).draw(
                    in: CGRect(x: marginX + 8, y: cursorY + 1, width: 150, height: 16),
                    withAttributes: labelAttr
                )
                (row.1 as NSString).draw(
                    in: CGRect(x: marginX + 166, y: cursorY + 1, width: contentWidth - 174, height: 16),
                    withAttributes: valueAttr
                )
                cursorY += 23
            }

            if !supply.usageNotes.trimmed.isEmpty && cursorY < pageRect.height - 65 {
                cursorY += 8
                ("Usage Notes" as NSString).draw(
                    at: CGPoint(x: marginX, y: cursorY),
                    withAttributes: sectionHeaderAttr
                )
                cursorY += 18
                let notesParagraph = NSMutableParagraphStyle()
                notesParagraph.lineBreakMode = .byWordWrapping
                let notesAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 10.5, weight: .regular),
                    .foregroundColor: UIColor.darkGray,
                    .paragraphStyle: notesParagraph
                ]
                (supply.usageNotes.trimmed as NSString).draw(
                    in: CGRect(
                        x: marginX,
                        y: cursorY,
                        width: contentWidth,
                        height: pageRect.height - cursorY - 28
                    ),
                    withAttributes: notesAttr
                )
            }
        }
    }

    /// Generates a clean printable PDF containing ONLY this product's Code 128 barcode.
    static func generateBarcodeOnlyPDFData(for supply: Supply) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter @ 72pt
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        return renderer.pdfData { context in
            context.beginPage()
            let cg = context.cgContext

            UIColor.white.setFill()
            cg.fill(pageRect)

            let boxWidth: CGFloat = 400
            let boxHeight: CGFloat = 190
            let boxRect = CGRect(
                x: (pageRect.width - boxWidth) / 2,
                y: 120,
                width: boxWidth,
                height: boxHeight
            )

            cg.saveGState()
            cg.setStrokeColor(UIColor.systemGray3.cgColor)
            cg.setLineWidth(1)
            cg.setLineDash(phase: 0, lengths: [5, 4])
            cg.addPath(UIBezierPath(roundedRect: boxRect, cornerRadius: 14).cgPath)
            cg.strokePath()
            cg.restoreGState()

            let codeValue = supply.preferredLinearBarcodeValue
            if let barcodeImage = generateBarcodeImage(from: codeValue, scaleX: 4, scaleY: 4) {
                let barRect = CGRect(
                    x: boxRect.minX + 28,
                    y: boxRect.minY + 26,
                    width: boxRect.width - 56,
                    height: 108
                )
                cg.saveGState()
                cg.interpolationQuality = .none
                barcodeImage.draw(in: barRect)
                cg.restoreGState()
            }

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let codeAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 16, weight: .bold),
                .foregroundColor: UIColor.label,
                .paragraphStyle: paragraph
            ]
            (codeValue as NSString).draw(
                in: CGRect(x: boxRect.minX + 20, y: boxRect.maxY - 42, width: boxRect.width - 40, height: 24),
                withAttributes: codeAttr
            )
        }
    }

    private static func sanitizedFileStem(for name: String) -> String {
        let allowed = CharacterSet.alphanumerics
        let cleaned = name.trimmed.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let collapsed = String(cleaned)
            .replacingOccurrences(of: "__", with: "_")
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return collapsed.isEmpty ? "Supply" : String(collapsed.prefix(40))
    }
}

private extension UIColor {
    convenience init?(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let int = UInt64(cleaned, radix: 16) else { return nil }
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}

private extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
