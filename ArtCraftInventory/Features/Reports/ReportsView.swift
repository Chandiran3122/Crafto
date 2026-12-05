import SwiftUI
import Charts

struct ReportsView: View {
    @ObservedObject var store: SupplyStore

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
        store.supplies
            .filter { $0.quantity <= $0.minimumStock }
            .sorted { $0.quantity < $1.quantity }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    headerBar
                    exportActionsBar
                    MostSoldProductCard(topProduct: InventoryAnalytics.topSoldProduct(from: store.supplies))
                    StockStatusChartCard(supplies: store.supplies)
                    TopSoldProductsCard(supplies: store.supplies)
                    valuationChartCard
                    categoryBreakdownCard
                    reorderChecklistCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 108)
            }
            .glassScreenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Supply.self) { supply in
                SupplyDetailView(store: store, supplyID: supply.id)
            }
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Reports & Analytics")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Text("Valuation, turnover & restock insights")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(String(format: "$%.0f", totalStockValue))
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(Theme.blueAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
                }
        }
    }

    private var exportActionsBar: some View {
        HStack(spacing: 10) {
            ShareLink(
                item: store.excelExportDocument,
                subject: Text("CraftStock Inventory Export (Excel)"),
                message: Text("CraftStock Inventory Excel Workbook (.xlsx)"),
                preview: SharePreview("CraftStock_Inventory.xlsx", icon: Image(systemName: "tablecells.fill"))
            ) {
                Label("Export Excel", systemImage: "tablecells.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                    }
                    .shadow(color: Theme.blueAccent.opacity(0.24), radius: 8, x: 0, y: 4)
            }

            ShareLink(
                item: store.restockSummaryText(),
                subject: Text("CraftStock Restock Order List")
            ) {
                Label("Restock List", systemImage: "checklist")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.blueAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
                    }
            }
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

    private var reorderChecklistCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Restock Priority List")
                    .font(.headline)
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
                    NavigationLink(value: supply) {
                        HStack(spacing: 12) {
                            ProductThumbnailView(supply: supply, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(supply.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text("Need +\(max(1, supply.minimumStock * 2 - supply.quantity)) pcs")
                                    .font(.caption)
                                    .foregroundStyle(supply.stockStatus.tint)
                            }
                            Spacer()
                            StatusBadge(status: supply.stockStatus)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .cardStyle()
    }
}

#Preview {
    ReportsView(store: .preview)
}
