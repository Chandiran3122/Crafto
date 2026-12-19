import SwiftUI
import UIKit

/// Generates, previews, copies, and exports QR codes and Code 128 shelf labels for a supply.
struct SupplyLabelGeneratorView: View {
    enum CodeTab: String, CaseIterable, Identifiable {
        case labelTag = "Shelf Label"
        case qrCode = "QR Code"
        case barcode = "Barcode"

        var id: String { rawValue }
    }

    @ObservedObject var store: SupplyStore
    let supplyID: UUID

    @State private var selectedTab: CodeTab = .labelTag
    @State private var copiedFeedback = false
    @State private var isEditingSupply = false
    @State private var printErrorMessage: String?
    @Environment(\.dismiss) private var dismiss

    private var supply: Supply? {
        store.supply(withID: supplyID)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let supply {
                    VStack(spacing: 18) {
                        Picker("Label Type", selection: $selectedTab) {
                            ForEach(CodeTab.allCases) { tab in
                                Text(tab.rawValue).tag(tab)
                            }
                        }
                        .pickerStyle(.segmented)

                        labelPreviewCard(for: supply)

                        codeDetailsCard(for: supply)

                        actionsSection(for: supply)
                    }
                    .padding(16)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                } else {
                    ContentUnavailableView("Supply Unavailable", systemImage: "qrcode")
                }
            }
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle("QR & Barcode Label")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $isEditingSupply) {
                if let supply {
                    SupplyFormView(store: store, mode: .edit(supply))
                }
            }
            .alert("Unable to Print PDF", isPresented: Binding(
                get: { printErrorMessage != nil },
                set: { if !$0 { printErrorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { printErrorMessage = nil }
            } message: {
                Text(printErrorMessage ?? "")
            }
        }
    }

    // MARK: - Label Cards

    @ViewBuilder
    private func labelPreviewCard(for supply: Supply) -> some View {
        switch selectedTab {
        case .labelTag:
            printableTagCard(for: supply)
                .shadow(color: Theme.cardShadow, radius: 14, x: 0, y: 6)
        case .qrCode:
            VStack(spacing: 14) {
                Text("Crafto Quick-Scan QR")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                if let qrImage = SupplyCodeService.generateQRCodeImage(
                    from: SupplyCodeService.qrPayload(for: supply),
                    scale: 12
                ) {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 210, height: 210)
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                        }
                }

                Text(supply.name)
                    .font(.headline)
                Text("Scan to open or restock immediately")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .cardStyle()
        case .barcode:
            VStack(spacing: 14) {
                Text("Code 128 Barcode")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                let codeValue = supply.preferredLinearBarcodeValue
                if let barcodeImage = SupplyCodeService.generateBarcodeImage(from: codeValue, scaleX: 4, scaleY: 4) {
                    Image(uiImage: barcodeImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 280, maxHeight: 110)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 18)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                        }
                } else {
                    ContentUnavailableView(
                        "ASCII Barcode Required",
                        systemImage: "barcode",
                        description: Text("Use standard ASCII letters or numbers in the barcode or SKU field.")
                    )
                }

                Text(codeValue)
                    .font(.system(.subheadline, design: .monospaced, weight: .semibold))
                    .foregroundStyle(.primary)

                if supply.barcode.trimmed.isEmpty {
                    Text("Using fallback \(supply.colorCode.trimmed.isEmpty ? "item ID" : "SKU"). Assign a product barcode in Edit for UPC/EAN matching.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .cardStyle()
        }
    }

    private func printableTagCard(for supply: Supply) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SwatchCircle(hex: supply.swatchHex, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(supply.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Text([supply.brand, supply.shade].filter { !$0.trimmed.isEmpty }.joined(separator: " • "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text(supply.storageLocation)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.blueAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.lavenderSurface, in: Capsule())
            }

            Divider()

            HStack(alignment: .center, spacing: 16) {
                if let qrImage = SupplyCodeService.generateQRCodeImage(
                    from: SupplyCodeService.qrPayload(for: supply),
                    scale: 8
                ) {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .padding(6)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 8) {
                    if let barcodeImage = SupplyCodeService.generateBarcodeImage(
                        from: supply.preferredLinearBarcodeValue,
                        scaleX: 3,
                        scaleY: 2.5
                    ) {
                        Image(uiImage: barcodeImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 54)
                            .padding(.vertical, 4)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    HStack {
                        Text(supply.preferredLinearBarcodeValue)
                            .font(.system(.caption, design: .monospaced, weight: .semibold))
                        Spacer()
                        if !supply.colorCode.trimmed.isEmpty {
                            Text("SKU \(supply.colorCode)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Theme.primary.opacity(0.14), lineWidth: 1.5)
        }
    }

    private func codeDetailsCard(for supply: Supply) -> some View {
        VStack(spacing: 12) {
            DetailRow(
                systemImage: "barcode",
                title: "Barcode",
                value: supply.barcode.trimmed.isEmpty ? "Not set (using \(supply.preferredLinearBarcodeValue))" : supply.barcode
            )
            Divider()
            DetailRow(
                systemImage: "number",
                title: "SKU Code",
                value: supply.colorCode
            )
            Divider()
            DetailRow(
                systemImage: "qrcode",
                title: "QR Payload",
                value: SupplyCodeService.qrPayload(for: supply)
            )
        }
        .cardStyle()
    }

    private func actionsSection(for supply: Supply) -> some View {
        VStack(spacing: 10) {
            LiquidGlassContainerView(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        let valueToCopy = selectedTab == .qrCode
                            ? SupplyCodeService.qrPayload(for: supply)
                            : supply.preferredLinearBarcodeValue
                        UIPasteboard.general.string = valueToCopy
                        withAnimation { copiedFeedback = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                            withAnimation { copiedFeedback = false }
                        }
                    } label: {
                        Label(
                            copiedFeedback ? "Copied!" : "Copy Code",
                            systemImage: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .liquidGlassRoundedRect(cornerRadius: 14, interactive: true)
                    }
                    .buttonStyle(.plain)

                    shareButton(for: supply)
                }
            }

            if selectedTab != .qrCode {
                Button {
                    printPDF(for: supply)
                } label: {
                    Label(
                        selectedTab == .barcode ? "Print Barcode as PDF" : "Print Product Details as PDF",
                        systemImage: "printer.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.primaryGradient, in: Capsule())
                    .liquidGlassCapsule(tint: Theme.blueAccent, interactive: true)
                }
                .buttonStyle(.plain)
            }

            Button {
                isEditingSupply = true
            } label: {
                Label(
                    supply.barcode.trimmed.isEmpty ? "Assign Product Barcode" : "Edit Barcode & SKU",
                    systemImage: "pencil.and.outline"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.blueAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .liquidGlassCapsule(interactive: true)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func shareButton(for supply: Supply) -> some View {
        switch selectedTab {
        case .labelTag:
            ShareLink(
                item: SingleProductLabelPDFDocument(supply: supply, kind: .fullDetails),
                preview: SharePreview(
                    "\(supply.name) Details (PDF)",
                    icon: Image(systemName: "doc.richtext.fill")
                )
            ) {
                Label("Share Label (PDF)", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .liquidGlassRoundedRect(cornerRadius: 14, tint: Theme.blueAccent, interactive: true)
            }
            .buttonStyle(.plain)

        case .qrCode:
            ShareLink(
                item: QRCodeImageDocument(supply: supply),
                preview: SharePreview(
                    "\(supply.name) QR Code (IMG)",
                    icon: Image(systemName: "qrcode")
                )
            ) {
                Label("Share QR (IMG)", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .liquidGlassRoundedRect(cornerRadius: 14, tint: Theme.blueAccent, interactive: true)
            }
            .buttonStyle(.plain)

        case .barcode:
            ShareLink(
                item: SingleProductLabelPDFDocument(supply: supply, kind: .barcodeOnly),
                preview: SharePreview(
                    "\(supply.name) Barcode (PDF)",
                    icon: Image(systemName: "barcode")
                )
            ) {
                Label("Share Barcode (PDF)", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .liquidGlassRoundedRect(cornerRadius: 14, tint: Theme.blueAccent, interactive: true)
            }
            .buttonStyle(.plain)
        }
    }

    @MainActor
    private func printPDF(for supply: Supply) {
        let pdfData: Data
        let jobName: String
        switch selectedTab {
        case .labelTag:
            pdfData = SupplyCodeService.generateProductDetailsPDFData(for: supply)
            jobName = "\(supply.name) - Product Details"
        case .barcode:
            pdfData = SupplyCodeService.generateBarcodeOnlyPDFData(for: supply)
            jobName = "\(supply.name) - Barcode"
        case .qrCode:
            return
        }

        guard UIPrintInteractionController.canPrint(pdfData) else {
            printErrorMessage = "PDF printing is not available on this device."
            return
        }

        let controller = UIPrintInteractionController.shared
        let printInfo = UIPrintInfo(dictionary: nil)
        printInfo.outputType = .general
        printInfo.jobName = jobName
        controller.printInfo = printInfo
        controller.printingItem = pdfData
        controller.present(animated: true)
    }
}

#Preview {
    SupplyLabelGeneratorView(store: .preview, supplyID: SampleData.supplies[0].id)
}
