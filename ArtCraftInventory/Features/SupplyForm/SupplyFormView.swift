import SwiftUI

struct SupplyFormView: View {
    @StateObject private var viewModel: SupplyFormViewModel
    @State private var showingBarcodeScanner = false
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
                    basicsCard
                    quantityAndPriceCard
                    storageCard
                    brandCard
                    stockCard
                    notesCard
                }
                .padding(16)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.screenBackground)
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
        }
    }

    // MARK: - Cards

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
            .onChange(of: viewModel.quantity) { _, _ in
                viewModel.syncStatusWithQuantity()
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
            .onChange(of: viewModel.minimumStock) { _, _ in
                viewModel.syncStatusWithQuantity()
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

                Button {
                    showingBarcodeScanner = true
                } label: {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                        .frame(width: 44, height: 46)
                        .background(Theme.lavenderSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                        .background(Theme.lavenderSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Generate Studio Barcode")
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
            StatusSelector(selection: $viewModel.stockStatus)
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
