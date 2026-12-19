import PhotosUI
import SwiftUI
import UIKit

/// Full-featured Barcode & QR code scanner sheet supporting live camera scanning,
/// still-image detection via Photos, manual code entry, and one-tap restocking.
struct BarcodeScannerSheet: View {
    enum Mode {
        case lookupAndRestock(SupplyStore)
        case captureCode((String) -> Void)
    }

    private enum ScanOutcome: Equatable {
        case matched(supplyID: UUID, scannedCode: String)
        case unrecognized(scannedCode: String)
    }

    let mode: Mode

    @State private var cameraStatus: CameraScannerStatus = .checking
    @State private var isTorchOn = false
    @State private var isZoomedIn = false
    @State private var manualCode = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isAnalyzingPhoto = false
    @State private var photoScanError: String?
    @State private var outcome: ScanOutcome?
    @State private var customRestockAmount = 5
    @State private var lastActionFeedback: String?
    @State private var unknownCodeForNewSupply: String?
    @State private var detailSupplyID: UUID?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    init(store: SupplyStore) {
        self.mode = .lookupAndRestock(store)
    }

    init(onCapture: @escaping (String) -> Void) {
        self.mode = .captureCode(onCapture)
    }

    private var store: SupplyStore? {
        if case .lookupAndRestock(let store) = mode {
            return store
        }
        return nil
    }

    private var isCaptureOnlyMode: Bool {
        if case .captureCode = mode { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    cameraViewport

                    if let photoScanError {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(StockStatus.lowStock.tint)
                            Text(photoScanError)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(12)
                        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    if let outcome, let store {
                        resultSection(for: outcome, store: store)
                    } else {
                        manualEntryCard
                        if let store, cameraStatus != .ready, !store.supplies.isEmpty {
                            quickTestChipsCard(store: store)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle(isCaptureOnlyMode ? "Scan Barcode" : "Scan & Restock")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if outcome != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Scan Next") {
                            resetScan()
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { await scanSelectedPhoto(newItem) }
            }
            .sheet(item: Binding(
                get: { unknownCodeForNewSupply.map { IdentifiedCode(code: $0) } },
                set: {
                    if $0 == nil {
                        let addedCode = unknownCodeForNewSupply
                        unknownCodeForNewSupply = nil
                        if let addedCode,
                           let store,
                           let matched = store.findSupply(matchingScannedCode: addedCode) {
                            outcome = .matched(supplyID: matched.id, scannedCode: addedCode)
                        }
                    }
                }
            )) { wrapper in
                if let store {
                    SupplyFormView(store: store, mode: .add, initialBarcode: wrapper.code)
                }
            }
            .navigationDestination(item: $detailSupplyID) { supplyID in
                if let store {
                    SupplyDetailView(store: store, supplyID: supplyID)
                }
            }
        }
    }

    // MARK: - Camera Viewport

    private var cameraViewport: some View {
        ZStack {
            BarcodeCameraView(
                isTorchOn: isTorchOn,
                isPaused: outcome != nil,
                zoomFactor: isZoomedIn ? 2.0 : 1.0,
                onStatusChange: { status in
                    cameraStatus = status
                },
                onCodeDetected: { code in
                    handleScannedCode(code)
                }
            )
            .frame(height: outcome == nil ? 290 : 180)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            if cameraStatus == .ready {
                viewfinderOverlay
            } else {
                cameraUnavailableOverlay
            }

            VStack {
                LiquidGlassContainerView(spacing: 8) {
                    HStack {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label(
                                isAnalyzingPhoto ? "Scanning..." : "Scan Photo",
                                systemImage: "photo.on.rectangle.angled"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .liquidGlassCapsule(interactive: true)
                        }
                        .disabled(isAnalyzingPhoto)

                        Spacer()

                        if cameraStatus == .ready {
                            HStack(spacing: 8) {
                                Button {
                                    isZoomedIn.toggle()
                                } label: {
                                    Text(isZoomedIn ? "2x" : "1x")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(isZoomedIn ? .yellow : .white)
                                        .frame(width: 36, height: 36)
                                        .liquidGlassCircle(interactive: true)
                                }
                                .accessibilityLabel(isZoomedIn ? "Reset zoom to 1x" : "Zoom in 2x")

                                Button {
                                    isTorchOn.toggle()
                                } label: {
                                    Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(isTorchOn ? .yellow : .white)
                                        .frame(width: 36, height: 36)
                                        .liquidGlassCircle(interactive: true)
                                }
                                .accessibilityLabel(isTorchOn ? "Turn off flashlight" : "Turn on flashlight")
                            }
                        }
                    }
                }
                .padding(12)

                Spacer()

                if cameraStatus == .ready && outcome == nil {
                    Text("Align QR or barcode • Tap camera to focus")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.55), in: Capsule())
                        .padding(.bottom, 12)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(height: outcome == nil ? 290 : 180)
        .shadow(color: Theme.cardShadow, radius: 12, x: 0, y: 6)
        .animation(.easeInOut(duration: 0.25), value: outcome != nil)
    }

    private var viewfinderOverlay: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(
                outcome == nil ? Color.white.opacity(0.85) : StockStatus.inStock.tint,
                style: StrokeStyle(lineWidth: 2.5, dash: outcome == nil ? [14, 10] : [])
            )
            .frame(width: 220, height: outcome == nil ? 140 : 96)
            .allowsHitTesting(false)
    }

    private var cameraUnavailableOverlay: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "1B1D36"), Color(hex: "2B2D52")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            VStack(spacing: 10) {
                Image(systemName: cameraStatus == .permissionDenied ? "camera.fill" : "qrcode.viewfinder")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))

                Text(cameraStatus == .permissionDenied
                     ? "Camera Permission Needed"
                     : "Live Camera Unavailable")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)

                Text(cameraStatus == .permissionDenied
                     ? "Allow camera access in Settings or enter a barcode manually below."
                     : "Use Scan Photo to read a label image or enter a barcode / SKU below.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.76))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                if cameraStatus == .permissionDenied,
                   let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    Button("Open Settings") {
                        openURL(settingsURL)
                    }
                    .font(.caption.weight(.semibold))
                    .liquidGlassButton(prominent: true)
                    .tint(Theme.blueAccent)
                }
            }
            .padding(.top, 22)
        }
    }

    // MARK: - Manual Entry & Sample Quick Lookup

    private var manualEntryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Enter Code Manually", systemImage: "keyboard")
                .font(.headline)

            HStack(spacing: 10) {
                IconTextField(
                    placeholder: "Barcode, SKU (e.g. WC-24), or QR link",
                    systemImage: "barcode",
                    text: $manualCode,
                    keyboard: .asciiCapable,
                    capitalization: .never,
                    disableAutocorrect: true
                )
                .submitLabel(isCaptureOnlyMode ? .done : .search)
                .onSubmit {
                    handleScannedCode(manualCode)
                }

                Button {
                    handleScannedCode(manualCode)
                } label: {
                    Text(isCaptureOnlyMode ? "Use" : "Find")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .liquidGlassRoundedRect(cornerRadius: 12, tint: Theme.blueAccent, interactive: true)
                }
                .buttonStyle(.plain)
                .disabled(manualCode.trimmed.isEmpty)
            }
        }
        .cardStyle()
    }

    private func quickTestChipsCard(store: SupplyStore) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick Lookup from Your Catalog")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                LiquidGlassContainerView(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(store.supplies.prefix(6)) { supply in
                            let code = supply.preferredLinearBarcodeValue
                            Button {
                                handleScannedCode(code)
                            } label: {
                                HStack(spacing: 6) {
                                    SwatchCircle(hex: supply.swatchHex, size: 12)
                                    Text(supply.name)
                                        .lineLimit(1)
                                    Text("(\(code))")
                                        .foregroundStyle(.secondary)
                                }
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .liquidGlassCapsule(interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    // MARK: - Result Cards

    @ViewBuilder
    private func resultSection(for outcome: ScanOutcome, store: SupplyStore) -> some View {
        switch outcome {
        case .matched(let supplyID, let scannedCode):
            if let supply = store.supply(withID: supplyID) {
                matchedSupplyCard(supply: supply, scannedCode: scannedCode, store: store)
            } else {
                unrecognizedCodeCard(code: scannedCode)
            }
        case .unrecognized(let scannedCode):
            unrecognizedCodeCard(code: scannedCode)
        }
    }

    private func matchedSupplyCard(supply: Supply, scannedCode: String, store: SupplyStore) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ProductThumbnailView(supply: supply, size: 58)

                VStack(alignment: .leading, spacing: 3) {
                    Text(supply.name)
                        .font(.headline)
                        .lineLimit(2)
                    Text("\(supply.category.rawValue) • \(supply.storageLocation)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        StatusBadge(status: supply.stockStatus)
                        Text("Code: \(scannedCode)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(supply.quantity)")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(supply.stockStatus == .inStock ? Theme.blueAccent : supply.stockStatus.tint)
                        .contentTransition(.numericText())
                    Text("pcs left")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if let lastActionFeedback {
                Label(lastActionFeedback, systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(StockStatus.inStock.tint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(StockStatus.inStock.tint.opacity(0.12), in: Capsule())
            }

            Divider()

            Text("Quick Stock Adjustment")
                .font(.subheadline.weight(.semibold))

            LiquidGlassContainerView(spacing: 8) {
                HStack(spacing: 8) {
                    quickDeltaButton(label: "-1", delta: -1, supply: supply, store: store, isDestructiveTint: true)
                    quickDeltaButton(label: "+1", delta: 1, supply: supply, store: store)
                    quickDeltaButton(label: "+5", delta: 5, supply: supply, store: store)
                    quickDeltaButton(label: "+10", delta: 10, supply: supply, store: store)
                }
            }

            HStack(spacing: 10) {
                Stepper("Custom: +\(customRestockAmount)", value: $customRestockAmount, in: 1...250)
                    .font(.subheadline)

                Button {
                    applyStockDelta(customRestockAmount, for: supply, store: store)
                } label: {
                    Text("Restock +\(customRestockAmount)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .liquidGlassRoundedRect(cornerRadius: 12, tint: Theme.blueAccent, interactive: true)
                }
                .buttonStyle(.plain)
            }

            LiquidGlassContainerView(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        detailSupplyID = supply.id
                    } label: {
                        Label("Full Details", systemImage: "info.circle")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .liquidGlassRoundedRect(cornerRadius: 12, interactive: true)
                    }
                    .buttonStyle(.plain)

                    Button {
                        resetScan()
                    } label: {
                        Label("Scan Next", systemImage: "qrcode.viewfinder")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Theme.blueAccent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .liquidGlassRoundedRect(cornerRadius: 12, tint: Theme.blueAccent, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .cardStyle()
    }

    private func quickDeltaButton(
        label: String,
        delta: Int,
        supply: Supply,
        store: SupplyStore,
        isDestructiveTint: Bool = false
    ) -> some View {
        Button {
            applyStockDelta(delta, for: supply, store: store)
        } label: {
            Text(label)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isDestructiveTint ? Color.primary : Theme.blueAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .liquidGlassRoundedRect(cornerRadius: 11, interactive: true)
        }
        .buttonStyle(.plain)
        .disabled(delta < 0 && supply.quantity <= 0)
    }

    private func unrecognizedCodeCard(code: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(StockStatus.lowStock.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("No Matching Product Found")
                        .font(.headline)
                    Text("Scanned: \(code)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Text("You can create a new inventory supply with this barcode pre-filled, or scan another label.")
                .font(.caption)
                .foregroundStyle(.secondary)

            LiquidGlassContainerView(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        resetScan()
                    } label: {
                        Text("Scan Again")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .liquidGlassRoundedRect(cornerRadius: 12, interactive: true)
                    }
                    .buttonStyle(.plain)

                    Button {
                        unknownCodeForNewSupply = code
                    } label: {
                        Label("Add New Product", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .liquidGlassRoundedRect(cornerRadius: 12, tint: Theme.blueAccent, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .cardStyle()
    }

    // MARK: - Actions

    private func handleScannedCode(_ rawValue: String) {
        let trimmed = rawValue.trimmed
        guard !trimmed.isEmpty else { return }
        photoScanError = nil

        switch mode {
        case .captureCode(let onCapture):
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onCapture(trimmed)
            dismiss()
        case .lookupAndRestock(let store):
            lastActionFeedback = nil
            if let matched = store.findSupply(matchingScannedCode: trimmed) {
                outcome = .matched(supplyID: matched.id, scannedCode: trimmed)
            } else {
                outcome = .unrecognized(scannedCode: trimmed)
            }
        }
    }

    private func applyStockDelta(_ delta: Int, for supply: Supply, store: SupplyStore) {
        store.adjustStock(for: supply.id, delta: delta)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let updatedQty = store.supply(withID: supply.id)?.quantity ?? max(0, supply.quantity + delta)
        let prefix = delta > 0 ? "+\(delta)" : "\(delta)"
        withAnimation {
            lastActionFeedback = "Updated \(prefix) pcs • Now \(updatedQty) pcs in stock"
        }
    }

    private func resetScan() {
        withAnimation {
            outcome = nil
            lastActionFeedback = nil
            manualCode = ""
            photoScanError = nil
        }
    }

    private func scanSelectedPhoto(_ item: PhotosPickerItem) async {
        isAnalyzingPhoto = true
        photoScanError = nil
        defer {
            isAnalyzingPhoto = false
            selectedPhotoItem = nil
        }

        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                photoScanError = "Could not load the selected image."
                return
            }

            let codes = await SupplyCodeService.detectCodes(in: image)
            if let firstCode = codes.first {
                handleScannedCode(firstCode)
            } else {
                photoScanError = "No QR code or barcode was detected in that image."
            }
        } catch {
            photoScanError = "Failed to read the selected photo."
        }
    }
}

private struct IdentifiedCode: Identifiable {
    let id = UUID()
    let code: String
}

#Preview {
    BarcodeScannerSheet(store: .preview)
}
