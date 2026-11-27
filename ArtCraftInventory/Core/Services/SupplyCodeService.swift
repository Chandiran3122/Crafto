import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import UIKit
import Vision

/// Encodes, decodes, matches, and generates QR codes & Code 128 barcodes for CraftStock supplies.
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

    /// Parses a scanned string into either a CraftStock supply UUID or a raw barcode/SKU string.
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
