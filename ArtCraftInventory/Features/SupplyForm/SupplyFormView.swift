import PhotosUI
import SwiftUI
import UIKit

struct SupplyFormView: View {
    @StateObject private var viewModel: SupplyFormViewModel
    @State private var showingBarcodeScanner = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showingCameraPicker = false
    @Environment(\.dismiss) private var dismiss

    init(store: SupplyStore, mode: SupplyFormViewModel.Mode, initialBarcode: String = "") {
        _viewModel = StateObject(
            wrappedValue: SupplyFormViewModel(store: store, mode: mode, initialBarcode: initialBarcode)
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let duplicateError = viewModel.duplicateError {
                        duplicateWarningCard(message: duplicateError)
                    }
                    productPhotoCard
                    basicsCard
                    quantityAndPriceCard
                    storageCard
                    supplierCard
                    brandCard
                    stockCard
                    notesCard
                }
                .padding(16)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle(viewModel.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(viewModel.saveButtonTitle) {
                        if viewModel.save() { dismiss() }
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showingBarcodeScanner) {
                BarcodeScannerSheet { capturedCode in
                    viewModel.barcode = capturedCode
                }
            }
            .fullScreenCover(isPresented: $showingCameraPicker) {
                SupplyCameraPicker { capturedImage in
                    viewModel.setPhoto(image: capturedImage)
                }
                .ignoresSafeArea()
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    await viewModel.loadPhoto(from: newItem)
                    selectedPhotoItem = nil
                }
            }
            .onChange(of: viewModel.name) { _, _ in viewModel.clearDuplicateWarning() }
            .onChange(of: viewModel.category) { _, _ in viewModel.clearDuplicateWarning() }
            .onChange(of: viewModel.brand) { _, _ in viewModel.clearDuplicateWarning() }
            .onChange(of: viewModel.shade) { _, _ in viewModel.clearDuplicateWarning() }
            .onChange(of: viewModel.colorCode) { _, _ in viewModel.clearDuplicateWarning() }
            .onChange(of: viewModel.barcode) { _, _ in viewModel.clearDuplicateWarning() }
        }
    }

    private func duplicateWarningCard(message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.amber)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Duplicate Product Blocked")
                        .font(.subheadline.weight(.bold))
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if case .add = viewModel.mode, viewModel.duplicateMatch != nil, viewModel.quantity > 0 {
                Button {
                    if viewModel.restockExistingDuplicate() {
                        dismiss()
                    }
                } label: {
                    Label("Add +\(viewModel.quantity) pcs to Existing Product", systemImage: "plus.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .cardStyle(highlight: Theme.amber)
    }

    // MARK: - Cards

    private var productPhotoCard: some View {
        let hasImage = viewModel.hasDisplayedImage
        return FormCard(title: "Product Image", systemImage: "photo.on.rectangle.angled") {
            HStack(spacing: 16) {
                ZStack {
                    ProductThumbnailView(supply: viewModel.previewSupply, size: 78)

                    if viewModel.isLoadingPhoto {
                        ProgressView()
                            .tint(.white)
                            .frame(width: 78, height: 78)
                            .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(hasImage ? "Product photo ready" : "Add a product photo (optional)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label(
                                hasImage ? "Change Photo" : "Add Photo",
                                systemImage: "photo.badge.plus"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Theme.primaryGradient, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isLoadingPhoto)

                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button {
                                showingCameraPicker = true
                            } label: {
                                Label("Camera", systemImage: "camera.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.blueAccent)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 8)
                                    .background(
                                        Theme.blueAccent.opacity(0.12),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isLoadingPhoto)
                        }
                    }

                    if viewModel.hasDisplayedImage {
                        Button(role: .destructive) {
                            viewModel.removePhoto()
                        } label: {
                            Label("Remove Photo", systemImage: "trash")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var basicsCard: some View {
        FormCard(title: "Basics", systemImage: "paintbrush.pointed.fill") {
            IconTextField(
                placeholder: "Product name",
                systemImage: "tag.fill",
                text: $viewModel.name,
                capitalization: .words,
                errorMessage: viewModel.nameError
            )

            Text("Category").font(.subheadline).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SupplyCategory.allCases) { category in
                        FilterChip(
                            title: category.rawValue,
                            systemImage: category.icon,
                            isSelected: viewModel.category == category
                        ) {
                            viewModel.category = category
                        }
                    }
                }
            }
        }
    }

    private var quantityAndPriceCard: some View {
        FormCard(title: "Quantity & Pricing", systemImage: "dollarsign.circle.fill") {
            Stepper(value: $viewModel.quantity, in: 0...999) {
                HStack {
                    Text("Available Quantity")
                        .font(.subheadline)
                    Spacer()
                    Text("\(viewModel.quantity) pcs")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.blueAccent)
                }
            }

            Divider()

            Stepper(value: $viewModel.minimumStock, in: 0...500) {
                HStack {
                    Text("Minimum Stock Alert")
                        .font(.subheadline)
                    Spacer()
                    Text("\(viewModel.minimumStock) pcs")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack {
                Label("Unit Price ($)", systemImage: "creditcard.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                TextField("0.00", text: $viewModel.unitPriceText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 100)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.lavenderSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    private var storageCard: some View {
        FormCard(title: "Storage & Purchase", systemImage: "archivebox.fill") {
            IconTextField(
                placeholder: "Storage drawer, shelf or bin",
                systemImage: "archivebox.fill",
                text: $viewModel.storageLocation,
                capitalization: .words,
                errorMessage: viewModel.storageError
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.storageSuggestions, id: \.self) { suggestion in
                        FilterChip(
                            title: suggestion,
                            isSelected: viewModel.storageLocation.trimmed == suggestion
                        ) {
                            viewModel.storageLocation = suggestion
                        }
                    }
                }
            }

            DatePicker(
                "Purchase date",
                selection: $viewModel.purchaseDate,
                in: ...Date(),
                displayedComponents: .date
            )

            Divider()

            Toggle("Track Expiration / Shelf-Life", isOn: $viewModel.hasExpirationDate)
                .font(.subheadline)

            if viewModel.hasExpirationDate {
                DatePicker(
                    "Expiration date",
                    selection: $viewModel.expirationDate,
                    displayedComponents: .date
                )

                Text("Useful for acrylics, resins, glues, mediums, and clays.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var supplierCard: some View {
        FormCard(title: "Supplier & Reorder", systemImage: "cart.fill") {
            IconTextField(
                placeholder: "Supplier / Store (e.g. Blick, Amazon)",
                systemImage: "storefront.fill",
                text: $viewModel.supplierName,
                capitalization: .words
            )
            IconTextField(
                placeholder: "Reorder URL (https://...)",
                systemImage: "link",
                text: $viewModel.reorderURL,
                keyboard: .URL,
                capitalization: .never,
                disableAutocorrect: true
            )
        }
    }

    private var brandCard: some View {
        FormCard(title: "Brand & Shade", systemImage: "paintpalette.fill") {
            IconTextField(
                placeholder: "Brand",
                systemImage: "building.2.fill",
                text: $viewModel.brand,
                capitalization: .words
            )
            IconTextField(
                placeholder: "Variant / Shade (e.g. 24 Half Pans)",
                systemImage: "drop.fill",
                text: $viewModel.shade,
                capitalization: .words
            )
            IconTextField(
                placeholder: "SKU / Code (e.g. WC-24)",
                systemImage: "number",
                text: $viewModel.colorCode,
                capitalization: .characters,
                disableAutocorrect: true
            )

            HStack(spacing: 8) {
                IconTextField(
                    placeholder: "Barcode (UPC / EAN / Studio ID)",
                    systemImage: "barcode",
                    text: $viewModel.barcode,
                    capitalization: .never,
                    disableAutocorrect: true
                )

                LiquidGlassContainerView(spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            showingBarcodeScanner = true
                        } label: {
                            Image(systemName: "qrcode.viewfinder")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(Theme.blueAccent)
                                .frame(width: 44, height: 46)
                                .liquidGlassRoundedRect(cornerRadius: 12, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Scan Barcode")

                        Button {
                            viewModel.generateStudioBarcode()
                        } label: {
                            Image(systemName: "wand.and.stars")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.purpleAccent)
                                .frame(width: 44, height: 46)
                                .liquidGlassRoundedRect(cornerRadius: 12, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Generate Studio Barcode")
                    }
                }
            }

            ColorPicker("Swatch colour", selection: $viewModel.swatchColor, supportsOpacity: false)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.swatchPresets, id: \.self) { hex in
                        Button {
                            viewModel.swatchColor = Color(hex: hex)
                        } label: {
                            SwatchCircle(hex: hex, size: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Preset colour \(hex)")
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var stockCard: some View {
        FormCard(title: "Stock Status", systemImage: "chart.bar.fill") {
            StatusSelector(status: viewModel.stockStatus)
            Text("Automatically updated from available quantity and minimum threshold.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var notesCard: some View {
        FormCard(title: "Usage Notes", systemImage: "note.text") {
            TextEditor(text: $viewModel.usageNotes)
                .keyboardType(.default)
                .textInputAutocapitalization(.sentences)
                .frame(minHeight: 110)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(
                    Color(.tertiarySystemFill),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
        }
    }
}

#Preview("Add") {
    SupplyFormView(store: .preview, mode: .add)
}

#Preview("Edit") {
    SupplyFormView(store: .preview, mode: .edit(SampleData.supplies[0]))
}

struct SupplyCameraPicker: UIViewControllerRepresentable {
    let onImageCaptured: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let parent: SupplyCameraPicker

        init(parent: SupplyCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImageCaptured(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
