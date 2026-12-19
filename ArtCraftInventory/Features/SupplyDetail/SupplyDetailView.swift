import PhotosUI
import SwiftUI
import UIKit

struct SupplyDetailView: View {
    @StateObject private var viewModel: SupplyDetailViewModel
    @State private var supplyBeingEdited: Supply?
    @State private var isConfirmingDelete = false
    @State private var isShowingImagePreview = false
    @State private var isShowingLabelSheet = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showingPhotoPicker = false
    @State private var showingCameraPicker = false
    @State private var showingPhotoOptions = false
    @Environment(\.dismiss) private var dismiss
    private let store: SupplyStore

    init(store: SupplyStore, supplyID: UUID) {
        self.store = store
        _viewModel = StateObject(wrappedValue: SupplyDetailViewModel(store: store, supplyID: supplyID))
    }

    var body: some View {
        Group {
            if let supply = viewModel.supply {
                detailContent(for: supply)
            } else {
                ContentUnavailableView("Supply Removed", systemImage: "trash")
            }
        }
        .glassScreenBackground()
        .liquidGlassScrollEdge()
        .navigationTitle("Product Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let supply = viewModel.supply {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(
                        item: SingleProductLabelPDFDocument(supply: supply, kind: .fullDetails),
                        subject: Text(supply.name),
                        preview: SharePreview(
                            "\(supply.name) Details (PDF)",
                            icon: Image(systemName: "doc.richtext.fill")
                        )
                    ) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share Product")
                }

                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if let supply = viewModel.supply {
                        ShareLink(
                            item: SingleProductLabelPDFDocument(supply: supply, kind: .fullDetails),
                            subject: Text(supply.name),
                            preview: SharePreview(
                                "\(supply.name) Details (PDF)",
                                icon: Image(systemName: "doc.richtext.fill")
                            )
                        ) {
                            Label("Share Product (PDF)", systemImage: "square.and.arrow.up")
                        }
                        Button {
                            presentPhotoPicker(afterMilliseconds: 120)
                        } label: {
                            Label(
                                supply.hasProductImage ? "Change Product Photo" : "Add Product Photo",
                                systemImage: "photo.badge.plus"
                            )
                        }
                    }
                    Button {
                        isShowingLabelSheet = true
                    } label: {
                        Label("QR & Barcode Label", systemImage: "qrcode")
                    }
                    Button {
                        supplyBeingEdited = viewModel.supply
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .disabled(viewModel.supply == nil)
                .accessibilityLabel("More actions")
            }
        }
        .sheet(item: $supplyBeingEdited) { supply in
            SupplyFormView(store: store, mode: .edit(supply))
        }
        .sheet(isPresented: $isShowingLabelSheet) {
            if let supply = viewModel.supply {
                SupplyLabelGeneratorView(store: store, supplyID: supply.id)
            }
        }
        .sheet(isPresented: $isShowingImagePreview) {
            if let supply = viewModel.supply {
                NavigationStack {
                    ProductPhotoView(supply: supply)
                        .padding(24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .glassScreenBackground()
                        .navigationTitle(supply.name)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { isShowingImagePreview = false }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Change Photo") {
                                    isShowingImagePreview = false
                                    presentPhotoPicker(afterMilliseconds: 300)
                                }
                            }
                        }
                }
            }
        }
        .background {
            Color.clear
                .photosPicker(
                    isPresented: $showingPhotoPicker,
                    selection: $selectedPhotoItem,
                    matching: .images
                )
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                await viewModel.updatePhoto(from: newItem)
                selectedPhotoItem = nil
            }
        }
        .background {
            Color.clear
                .fullScreenCover(isPresented: $showingCameraPicker) {
                    SupplyCameraPicker { capturedImage in
                        Task {
                            await viewModel.uploadPhoto(image: capturedImage)
                        }
                    }
                    .ignoresSafeArea()
                }
        }
        .background {
            Color.clear
                .confirmationDialog(
                    "Product Image",
                    isPresented: $showingPhotoOptions,
                    titleVisibility: .visible
                ) {
                    if viewModel.supply?.hasProductImage == true {
                        Button("View Full Image") {
                            isShowingImagePreview = true
                        }
                    }
                    Button(viewModel.supply?.hasProductImage == true ? "Choose New Photo" : "Choose Photo") {
                        presentPhotoPicker(afterMilliseconds: 250)
                    }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("Take Photo") {
                            presentCameraPicker(afterMilliseconds: 250)
                        }
                    }
                    if viewModel.supply?.hasProductImage == true {
                        Button("Remove Photo", role: .destructive) {
                            Task {
                                await viewModel.deletePhoto()
                            }
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                }
        }
        .background {
            Color.clear
                .alert(
                    "Product Image",
                    isPresented: Binding(
                        get: { viewModel.photoError != nil },
                        set: { if !$0 { viewModel.photoError = nil } }
                    )
                ) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(viewModel.photoError ?? "")
                }
        }
        .confirmationDialog(
            "Delete this supply?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Delete Supply", role: .destructive) {
                viewModel.delete()
                dismiss()
            }
        } message: {
            Text("This permanently removes it from your inventory.")
        }
    }

    // MARK: - Content

    private func detailContent(for supply: Supply) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                header(for: supply)
                quantityCard(for: supply)
                stockCard(for: supply)
                infoCard(for: supply)
                labelCard(for: supply)
                shareProductCard(for: supply)
                notesCard(for: supply)

                Text("Added \(supply.createdAt.englishFormatted(date: .abbreviated, time: .omitted)) · Updated \(supply.updatedAt.englishFormatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
            .padding(16)
            .padding(.bottom, 84)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
    }

    private func header(for supply: Supply) -> some View {
        HStack(spacing: 16) {
            Group {
                if supply.hasProductImage || UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button {
                        showingPhotoOptions = true
                    } label: {
                        thumbnailButtonLabel(for: supply)
                    }
                } else {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        thumbnailButtonLabel(for: supply)
                    }
                }
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .disabled(viewModel.isUpdatingPhoto)
            .accessibilityLabel(supply.hasProductImage ? "Edit or view product image" : "Add product image")

            VStack(alignment: .leading, spacing: 6) {
                Text(supply.name)
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Label(supply.category.rawValue, systemImage: supply.category.icon)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(supply.category.tint)
                HStack(spacing: 8) {
                    StatusBadge(status: supply.stockStatus)
                    if let expiryBadge = ExpirationBadge(supply: supply) {
                        expiryBadge
                    }
                    if supply.stockOutTotal > 0 {
                        Text("\(supply.stockOutTotal) sold")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.purpleAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Theme.purpleAccent.opacity(0.12), in: Capsule())
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .cardStyle()
    }

    private func thumbnailButtonLabel(for supply: Supply) -> some View {
        ZStack(alignment: .topTrailing) {
            ProductThumbnailView(supply: supply, size: 80)

            if viewModel.isUpdatingPhoto {
                ProgressView()
                    .tint(.white)
                    .frame(width: 80, height: 80)
                    .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
            } else {
                Image(systemName: supply.hasProductImage ? "camera.fill" : "plus.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Theme.blueAccent, in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 1.5))
                    .offset(x: 4, y: -4)
            }
        }
        .padding(4)
        .contentShape(Rectangle())
    }

    private func presentPhotoPicker(afterMilliseconds delayMs: UInt64) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(delayMs))
            showingPhotoPicker = true
        }
    }

    private func presentCameraPicker(afterMilliseconds delayMs: UInt64) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(delayMs))
            showingCameraPicker = true
        }
    }

    private func quantityCard(for supply: Supply) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Available Stock")
                        .font(.headline)
                    Text("Min threshold: \(supply.minimumStock) pcs • Unit price: $\(String(format: "%.2f", supply.unitPrice))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(supply.quantity) pcs")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(supply.stockStatus == .inStock ? Theme.blueAccent : supply.stockStatus.tint)
                    .contentTransition(.numericText())
            }

            LiquidGlassContainerView(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        store.adjustStock(for: supply.id, delta: -1)
                    } label: {
                        Label("Stock Out (-1)", systemImage: "minus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .liquidGlassRoundedRect(cornerRadius: 12, interactive: true)
                    }
                    .buttonStyle(.plain)
                    .disabled(supply.quantity <= 0)

                    Button {
                        store.adjustStock(for: supply.id, delta: 1)
                    } label: {
                        Label("Stock In (+1)", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .liquidGlassRoundedRect(cornerRadius: 12, tint: Theme.blueAccent, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .cardStyle()
    }

    private func stockCard(for supply: Supply) -> some View {
        let resolvedStatus = Supply.resolvedStatus(
            quantity: supply.quantity,
            minimumStock: supply.minimumStock
        )
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Stock Status").font(.headline)
                Spacer()
                Text("Auto by count")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            StatusSelector(status: resolvedStatus)
            Text("Total inventory value: $\(String(format: "%.2f", supply.totalValue))")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
    }

    private func infoCard(for supply: Supply) -> some View {
        VStack(spacing: 14) {
            DetailRow(systemImage: "tag.fill", title: "Brand", value: supply.brand)
            Divider()
            DetailRow(systemImage: "paintpalette.fill", title: "Variant", value: supply.shade)
            Divider()
            DetailRow(systemImage: "number", title: "SKU Code", value: supply.colorCode)
            Divider()
            DetailRow(systemImage: "barcode", title: "Barcode", value: supply.barcode)
            Divider()
            DetailRow(systemImage: "archivebox.fill", title: "Storage", value: supply.storageLocation)
            if !supply.supplierName.trimmed.isEmpty {
                Divider()
                DetailRow(systemImage: "storefront.fill", title: "Supplier", value: supply.supplierName)
            }
            if let reorderURL = supply.resolvedReorderURL {
                Divider()
                HStack(spacing: 12) {
                    Image(systemName: "cart.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.blueAccent)
                        .frame(width: 24)
                    Text("Reorder Link")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Link(destination: reorderURL) {
                        Label("Open Store", systemImage: "arrow.up.right.square.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.blueAccent)
                    }
                }
            }
            Divider()
            DetailRow(
                systemImage: "calendar",
                title: "Purchased",
                value: supply.purchaseDate.englishFormatted(date: .abbreviated, time: .omitted)
            )
            if let expirationDate = supply.expirationDate {
                Divider()
                DetailRow(
                    systemImage: "hourglass",
                    title: "Expires",
                    value: expirationDate.englishFormatted(date: .abbreviated, time: .omitted)
                )
                if let badge = ExpirationBadge(supply: supply, compact: false, showWhenFresh: true) {
                    HStack {
                        badge
                        Spacer()
                    }
                }
            }
        }
        .cardStyle()
    }

    private func labelCard(for supply: Supply) -> some View {
        Button {
            isShowingLabelSheet = true
        } label: {
            HStack(spacing: 14) {
                if let qrImage = SupplyCodeService.generateQRCodeImage(
                    from: SupplyCodeService.qrPayload(for: supply),
                    scale: 5
                ) {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 56, height: 56)
                        .padding(6)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                        }
                } else {
                    Image(systemName: "qrcode")
                        .font(.title2)
                        .foregroundStyle(Theme.blueAccent)
                        .frame(width: 56, height: 56)
                        .background(Theme.lavenderSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("QR & Barcode Shelf Label")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Code: \(supply.preferredLinearBarcodeValue)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    Text("Tap to preview, copy, or share printable tag")
                        .font(.caption)
                        .foregroundStyle(Theme.blueAccent)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .cardStyle()
        }
        .buttonStyle(.plain)
    }

    private func shareProductCard(for supply: Supply) -> some View {
        ShareLink(
            item: SingleProductLabelPDFDocument(supply: supply, kind: .fullDetails),
            subject: Text(supply.name),
            preview: SharePreview(
                "\(supply.name) Details (PDF)",
                icon: Image(systemName: "doc.richtext.fill")
            )
        ) {
            HStack(spacing: 14) {
                Image(systemName: "square.and.arrow.up")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.blueAccent)
                    .frame(width: 48, height: 48)
                    .background(Theme.lavenderSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Share Product Details (PDF)")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Export overall details, stock, pricing, and shelf label codes as PDF")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .cardStyle()
        }
        .buttonStyle(.plain)
    }

    private func notesCard(for supply: Supply) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Usage Notes", systemImage: "note.text")
                .font(.headline)
            Text(supply.usageNotes.isEmpty ? "No usage notes yet. Tap Edit to add some." : supply.usageNotes)
                .foregroundStyle(supply.usageNotes.isEmpty ? .secondary : .primary)
        }
        .cardStyle()
    }
}

#Preview {
    NavigationStack {
        SupplyDetailView(store: .preview, supplyID: SampleData.supplies[1].id)
    }
}
