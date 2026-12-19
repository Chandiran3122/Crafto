import SwiftUI
import Charts

struct ReportsView: View {
    @ObservedObject var store: SupplyStore

    private struct ReportsSharePayload: Identifiable {
        let id = UUID()
        let url: URL
        let subject: String
    }

    @State private var activeSharePayload: ReportsSharePayload?
    @State private var exportAlertTitle = ""
    @State private var exportAlertMessage = ""
    @State private var showingExportAlert = false

    private struct CategoryValuation: Identifiable {
        let category: SupplyCategory
        let value: Double
        let units: Int
        var id: String { category.rawValue }
    }

    private var categoryValuations: [CategoryValuation] {
        SupplyCategory.allCases.map { category in
            let items = store.supplies.filter { $0.category == category }
            return CategoryValuation(
                category: category,
                value: items.reduce(0) { $0 + $1.totalValue },
                units: items.reduce(0) { $0 + $1.quantity }
            )
        }
        .sorted { $0.value > $1.value }
    }

    private var totalStockValue: Double {
        store.supplies.reduce(0) { $0 + $1.totalValue }
    }

    private var reorderCandidates: [Supply] {
        ExcelExportService.restockNeededSupplies(from: store.supplies)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    exportActionsBar
                    MostSoldProductCard(topProduct: InventoryAnalytics.topSoldProduct(from: store.supplies))
                    StockStatusChartCard(supplies: store.supplies)
                    TopSoldProductsCard(supplies: store.supplies)
                    valuationChartCard
                    categoryBreakdownCard
                    reorderChecklistCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle("Reports")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Text(String(format: "$%.0f", totalStockValue))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.blueAccent)
                        .padding(.horizontal, 6)
                }

                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            exportAllProductsExcel()
                        } label: {
                            Label("Export All Products (Excel .xlsx)", systemImage: "tablecells.fill")
                        }

                        Button {
                            exportRestockListPDF()
                        } label: {
                            Label("Restock List (PDF)", systemImage: "checklist")
                        }

                        Button {
                            exportRestockListExcel()
                        } label: {
                            Label("Restock List (Excel .xlsx)", systemImage: "doc.plaintext")
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Export Reports")
                }
            }
            .navigationDestination(for: Supply.self) { supply in
                SupplyDetailView(store: store, supplyID: supply.id)
            }
            .sheet(item: $activeSharePayload) { payload in
                ActivityShareSheet(fileURL: payload.url, subject: payload.subject)
                    .presentationDetents([.medium, .large])
            }
            .alert(exportAlertTitle, isPresented: $showingExportAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(exportAlertMessage)
            }
        }
    }

    private var exportActionsBar: some View {
        LiquidGlassContainerView(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    exportAllProductsExcel()
                } label: {
                    Label("Export Excel", systemImage: "tablecells.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .liquidGlassRoundedRect(cornerRadius: 14, tint: Theme.blueAccent, interactive: true)
                }
                .buttonStyle(.plain)

                Button {
                    exportRestockListPDF()
                } label: {
                    Label("Restock List", systemImage: "checklist")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .liquidGlassRoundedRect(cornerRadius: 14, interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func exportAllProductsExcel() {
        guard !store.supplies.isEmpty else {
            exportAlertTitle = "No Products to Export"
            exportAlertMessage = "Add at least one product to your inventory before exporting the Excel report."
            showingExportAlert = true
            return
        }

        do {
            let url = try ExcelExportService.writeWorkbookFile(
                supplies: store.supplies,
                fileName: "Crafto_All_Products_Report.xlsx"
            )
            activeSharePayload = ReportsSharePayload(
                url: url,
                subject: "Crafto All Products Report (Excel)"
            )
        } catch {
            exportAlertTitle = "Export Failed"
            exportAlertMessage = error.localizedDescription
            showingExportAlert = true
        }
    }

    private func exportRestockListPDF() {
        let candidates = reorderCandidates
        guard !candidates.isEmpty else {
            exportAlertTitle = "All Products Stocked"
            exportAlertMessage = "No products currently need restocking. All items are above their minimum stock threshold."
            showingExportAlert = true
            return
        }

        do {
            let url = try ExcelExportService.writeRestockListPDFFile(
                for: candidates,
                fileName: "Crafto_Restock_List.pdf"
            )
            activeSharePayload = ReportsSharePayload(
                url: url,
                subject: "Crafto Restock Order List (\(candidates.count) items)"
            )
        } catch {
            exportAlertTitle = "Export Failed"
            exportAlertMessage = error.localizedDescription
            showingExportAlert = true
        }
    }

    private func exportRestockListExcel() {
        let candidates = reorderCandidates
        guard !candidates.isEmpty else {
            exportAlertTitle = "All Products Stocked"
            exportAlertMessage = "No products currently need restocking. All items are above their minimum stock threshold."
            showingExportAlert = true
            return
        }

        do {
            let url = try ExcelExportService.writeRestockWorkbookFile(
                supplies: candidates,
                fileName: "Crafto_Restock_List.xlsx"
            )
            activeSharePayload = ReportsSharePayload(
                url: url,
                subject: "Crafto Restock List (Excel)"
            )
        } catch {
            exportAlertTitle = "Export Failed"
            exportAlertMessage = error.localizedDescription
            showingExportAlert = true
        }
    }

    private var valuationChartCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Inventory Value by Category")
                .font(.headline)

            Chart(categoryValuations) { item in
                BarMark(
                    x: .value("Value", item.value),
                    y: .value("Category", item.category.rawValue)
                )
                .foregroundStyle(item.category.tint)
                .cornerRadius(6)
            }
            .chartXAxis {
                AxisMarks(position: .bottom) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [4]))
                        .foregroundStyle(Color.secondary.opacity(0.22))
                    AxisValueLabel(format: FloatingPointFormatStyle<Double>.Currency(code: "USD").precision(.fractionLength(0)))
                        .font(.caption2)
                }
            }
            .frame(height: 190)
        }
        .cardStyle()
    }

    private var categoryBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Category Performance")
                .font(.headline)

            ForEach(categoryValuations) { item in
                HStack(spacing: 12) {
                    CategoryIconView(category: item.category, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.category.warehouseTitle)
                            .font(.subheadline.weight(.semibold))
                        Text("\(item.units) units in storage")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(String(format: "$%.2f", item.value))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                }
                if item.id != categoryValuations.last?.id {
                    Divider()
                }
            }
        }
        .cardStyle()
    }

    private var estimatedRestockTotal: Double {
        reorderCandidates.reduce(0) { sum, supply in
            sum + (Double(supply.suggestedReorderQuantity) * supply.unitPrice)
        }
    }

    private var reorderChecklistCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Restock Cart & Priority List")
                        .font(.headline)
                    if !reorderCandidates.isEmpty {
                        Text("Est. restock budget: $\(String(format: "%.2f", estimatedRestockTotal))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text("\(reorderCandidates.count) items")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if reorderCandidates.isEmpty {
                Label("All products meet minimum stock targets.", systemImage: "checkmark.seal.fill")
                    .font(.subheadline)
                    .foregroundStyle(StockStatus.inStock.tint)
            } else {
                ForEach(reorderCandidates) { supply in
                    let orderQty = supply.suggestedReorderQuantity
                    let lineCost = Double(orderQty) * supply.unitPrice

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            NavigationLink(value: supply) {
                                HStack(spacing: 12) {
                                    ProductThumbnailView(supply: supply, size: 40)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(supply.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text("Need +\(orderQty) pcs • $\(String(format: "%.2f", lineCost))")
                                            .font(.caption)
                                            .foregroundStyle(supply.stockStatus.tint)
                                        if !supply.supplierName.trimmed.isEmpty {
                                            Text("Supplier: \(supply.supplierName.trimmed)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            Spacer()
                            StatusBadge(status: supply.stockStatus)
                        }

                        LiquidGlassContainerView(spacing: 8) {
                            HStack(spacing: 8) {
                                if let reorderURL = supply.resolvedReorderURL {
                                    Link(destination: reorderURL) {
                                        Label("Open Store", systemImage: "cart.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Theme.blueAccent)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .liquidGlassCapsule(interactive: true)
                                    }
                                    .buttonStyle(.plain)
                                }

                                Button {
                                    withAnimation(.snappy) {
                                        store.adjustStock(for: supply.id, delta: orderQty)
                                    }
                                } label: {
                                    Label("Mark Received (+\(orderQty))", systemImage: "checkmark.circle.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(Theme.primaryGradient, in: Capsule())
                                        .liquidGlassCapsule(tint: Theme.blueAccent, interactive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    if supply.id != reorderCandidates.last?.id {
                        Divider()
                    }
                }
            }
        }
        .cardStyle()
    }
}

#Preview {
    ReportsView(store: .preview)
}
