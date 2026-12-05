import SwiftUI

struct SupplyDetailView: View {
    @StateObject private var viewModel: SupplyDetailViewModel
    @State private var supplyBeingEdited: Supply?
    @State private var isConfirmingDelete = false
    @State private var isShowingImagePreview = false
    @State private var isShowingLabelSheet = false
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
        .navigationTitle("Product Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let supply = viewModel.supply {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(
                        item: supply.shareSummaryText,
                        subject: Text(supply.name),
                        preview: SharePreview(supply.name, icon: Image(systemName: supply.category.icon))
                    ) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share Product")
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if let supply = viewModel.supply {
                        ShareLink(
                            item: supply.shareSummaryText,
                            subject: Text(supply.name),
                            preview: SharePreview(supply.name, icon: Image(systemName: supply.category.icon))
                        ) {
                            Label("Share Product", systemImage: "square.and.arrow.up")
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
                        .background(Theme.screenBackground.ignoresSafeArea())
                        .navigationTitle(supply.name)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { isShowingImagePreview = false }
                            }
                        }
                }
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
            Button {
                if supply.hasProductImage {
                    isShowingImagePreview = true
                }
            } label: {
                ProductThumbnailView(supply: supply, size: 80)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(supply.hasProductImage ? "View product image" : supply.name)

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

            HStack(spacing: 10) {
                Button {
                    store.adjustStock(for: supply.id, delta: -1)
                } label: {
                    Label("Stock Out (-1)", systemImage: "minus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.lavenderSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                }
                .buttonStyle(.plain)
            }
        }
        .cardStyle()
    }

    private func stockCard(for supply: Supply) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Stock Status").font(.headline)
            StatusSelector(
                selection: Binding(
                    get: { supply.stockStatus },
                    set: { viewModel.updateStatus($0) }
                )
            )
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
            item: supply.shareSummaryText,
            subject: Text(supply.name),
            preview: SharePreview(supply.name, icon: Image(systemName: supply.category.icon))
        ) {
            HStack(spacing: 14) {
                Image(systemName: "square.and.arrow.up")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.blueAccent)
                    .frame(width: 48, height: 48)
                    .background(Theme.lavenderSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Share Product Details")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Send stock count, SKU, pricing, and location via Messages, Mail, or AirDrop")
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
