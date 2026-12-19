import SwiftUI

/// Multi-select sheet for generating and exporting a printable PDF sheet of QR & Code 128 shelf labels.
struct BatchLabelExportSheet: View {
    private struct LabelPDFSharePayload: Identifiable {
        let id = UUID()
        let url: URL
        let subject: String
    }

    let supplies: [Supply]
    let locationTitle: String?
    @State private var selectedIDs: Set<UUID>
    @State private var sharePayload: LabelPDFSharePayload?
    @State private var exportErrorMessage: String?
    @Environment(\.dismiss) private var dismiss

    init(
        supplies: [Supply],
        preselectedIDs: Set<UUID>? = nil,
        locationTitle: String? = nil
    ) {
        self.supplies = supplies
        self.locationTitle = locationTitle?.trimmed.isEmpty == true ? nil : locationTitle?.trimmed
        _selectedIDs = State(initialValue: preselectedIDs ?? Set(supplies.map(\.id)))
    }

    private var selectedSupplies: [Supply] {
        supplies.filter { selectedIDs.contains($0.id) }
    }

    private var pageCount: Int {
        max(1, Int(ceil(Double(max(1, selectedSupplies.count)) / 8.0)))
    }

    private var exportFileName: String {
        guard let locationTitle else { return "Crafto_ShelfLabels.pdf" }
        let safe = locationTitle
            .replacingOccurrences(of: "[^A-Za-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return safe.isEmpty ? "Crafto_ShelfLabels.pdf" : "Crafto_\(safe)_Labels.pdf"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                summaryHeader
                quickSelectBar
                selectionList
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .safeAreaInset(edge: .bottom) {
                exportFooter
            }
            .glassScreenBackground()
            .navigationTitle(locationTitle.map { "\($0) Labels" } ?? "Batch Label Sheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $sharePayload) { payload in
                ActivityShareSheet(fileURL: payload.url, subject: payload.subject)
                    .presentationDetents([.medium, .large])
            }
            .alert("Export Failed", isPresented: Binding(
                get: { exportErrorMessage != nil },
                set: { if !$0 { exportErrorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(exportErrorMessage ?? "")
            }
        }
    }

    private var summaryHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: "printer.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.blueAccent)
                .frame(width: 44, height: 44)
                .background(Theme.lavenderSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(locationTitle.map { "\($0) Printable Labels" } ?? "Printable QR & Code 128 Sheet")
                    .font(.subheadline.weight(.semibold))
                Text("\(selectedSupplies.count) of \(supplies.count) selected • \(pageCount) US Letter page\(pageCount == 1 ? "" : "s") (8/page)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .cardStyle()
    }

    private var quickSelectBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LiquidGlassContainerView(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        selectedIDs = Set(supplies.map(\.id))
                    } label: {
                        Label("Select All", systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.blueAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .liquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)

                    Button {
                        selectedIDs = Set(supplies.filter { $0.stockStatus != .inStock }.map(\.id))
                    } label: {
                        Label("Low / Out of Stock", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.amber)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .liquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)

                    Button {
                        selectedIDs.removeAll()
                    } label: {
                        Label("Clear", systemImage: "xmark.circle")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .liquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var selectionList: some View {
        List(supplies) { supply in
            let isSelected = selectedIDs.contains(supply.id)
            Button {
                if isSelected {
                    selectedIDs.remove(supply.id)
                } else {
                    selectedIDs.insert(supply.id)
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? Theme.blueAccent : .secondary)

                    ProductThumbnailView(supply: supply, size: 38)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(supply.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text("\(supply.storageLocation.trimmed.isEmpty ? "Unassigned" : supply.storageLocation) • \(supply.preferredLinearBarcodeValue)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    StatusBadge(status: supply.stockStatus)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)
            .listRowSeparatorTint(Color.primary.opacity(0.08))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .liquidGlassScrollEdge()
    }

    private var exportFooter: some View {
        VStack(spacing: 8) {
            if selectedSupplies.isEmpty {
                Text("Select at least one supply to export a PDF label sheet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button {
                    exportSelectedLabelsPDF()
                } label: {
                    Label("Export Printable Label PDF (\(selectedSupplies.count))", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.primaryGradient, in: Capsule())
                        .liquidGlassCapsule(tint: Theme.blueAccent, interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func exportSelectedLabelsPDF() {
        let items = selectedSupplies
        guard !items.isEmpty else { return }

        do {
            let url = try SupplyCodeService.writeBatchLabelSheetPDF(
                for: items,
                fileName: exportFileName
            )
            let subjectTitle = locationTitle.map { "\($0) Shelf Labels (\(items.count))" }
                ?? "Crafto Shelf Labels (\(items.count))"
            sharePayload = LabelPDFSharePayload(url: url, subject: subjectTitle)
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }
}

#Preview {
    BatchLabelExportSheet(supplies: SampleData.supplies)
}
