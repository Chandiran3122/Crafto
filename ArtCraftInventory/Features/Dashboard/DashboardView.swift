import SwiftUI
import Charts

struct DashboardView: View {
    @ObservedObject var store: SupplyStore
    @StateObject private var viewModel: DashboardViewModel

    var onSearchTap: () -> Void = {}
    var onProfileTap: () -> Void = {}
    var onViewLowStockTap: () -> Void = {}

    @State private var showingAddSheet = false
    @State private var showingAlertsSheet = false

    init(
        store: SupplyStore,
        onSearchTap: @escaping () -> Void = {},
        onProfileTap: @escaping () -> Void = {},
        onViewLowStockTap: @escaping () -> Void = {}
    ) {
        self.store = store
        self.onSearchTap = onSearchTap
        self.onProfileTap = onProfileTap
        self.onViewLowStockTap = onViewLowStockTap
        _viewModel = StateObject(wrappedValue: DashboardViewModel(store: store))
    }

    private struct ChartSeriesPoint: Identifiable {
        let id = UUID()
        let month: String
        let kind: String
        let units: Int
    }

    private var chartData: [ChartSeriesPoint] {
        viewModel.monthlyStats.flatMap { stat in
            [
                ChartSeriesPoint(month: stat.month, kind: "Stock In", units: stat.stockIn),
                ChartSeriesPoint(month: stat.month, kind: "Stock Out", units: stat.stockOut)
            ]
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    overviewGrid
                    monthlyAnalyticsCard
                    recentlyAddedSection
                    lowStockSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle("Crafto")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: onSearchTap) {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search Inventory")

                    Button {
                        showingAlertsSheet = true
                    } label: {
                        Image(systemName: viewModel.alertItems.isEmpty ? "bell" : "bell.badge.fill")
                    }
                    .accessibilityLabel("Stock Notifications")
                }

                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onProfileTap) {
                        Image(systemName: "person.crop.circle")
                    }
                    .accessibilityLabel("Profile & Menu")
                }
            }
            .navigationDestination(for: Supply.self) { supply in
                SupplyDetailView(store: store, supplyID: supply.id)
            }
            .sheet(isPresented: $showingAddSheet) {
                SupplyFormView(store: store, mode: .add)
            }
            .sheet(isPresented: $showingAlertsSheet) {
                StockAlertsSheet(store: store, alertItems: viewModel.alertItems)
            }
        }
    }

    // MARK: - Overview Grid

    private var overviewGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            StatCard(
                title: "Total Products",
                value: "\(viewModel.totalProductCount)",
                subtitle: "\(viewModel.totalUnits) units",
                systemImage: "shippingbox.fill",
                tint: Theme.blueAccent
            )

            StatCard(
                title: "Total Stock Value",
                value: viewModel.formattedTotalValue,
                subtitle: "Live valuation",
                systemImage: "dollarsign.circle.fill",
                tint: Theme.purpleAccent
            )

            StatCard(
                title: "Low Stock Items",
                value: "\(viewModel.lowStockCount)",
                subtitle: "Reorder soon",
                systemImage: "exclamationmark.triangle.fill",
                tint: StockStatus.lowStock.tint
            )

            StatCard(
                title: "Out of Stock Items",
                value: "\(viewModel.outOfStockCount)",
                subtitle: viewModel.outOfStockCount == 0 ? "Healthy" : "Action needed",
                systemImage: "xmark.octagon.fill",
                tint: StockStatus.outOfStock.tint
            )
        }
    }

    // MARK: - Monthly Inventory Statistics

    private var monthlyAnalyticsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Monthly Inventory Statistics")
                        .font(.headline)
                    Text("Stock-in vs stock-out (Jan – Jun)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 12) {
                    legendItem(title: "In", color: Theme.blueAccent)
                    legendItem(title: "Out", color: Theme.purpleAccent)
                }
            }

            Chart(chartData) { item in
                BarMark(
                    x: .value("Month", item.month),
                    y: .value("Units", item.units)
                )
                .foregroundStyle(by: .value("Type", item.kind))
                .position(by: .value("Type", item.kind))
                .cornerRadius(5)
            }
            .chartForegroundStyleScale([
                "Stock In": Theme.blueAccent,
                "Stock Out": Theme.purpleAccent
            ])
            .chartLegend(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [4]))
                        .foregroundStyle(Color.secondary.opacity(0.22))
                    AxisValueLabel()
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .chartXAxis {
                AxisMarks {
                    AxisValueLabel()
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 190)
        }
        .cardStyle()
    }

    private func legendItem(title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Recently Added Products

    private var recentlyAddedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recently Added Products")
                    .font(.headline)
                Spacer()
                Button {
                    showingAddSheet = true
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                        .liquidGlassNavigationPill()
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 10) {
                ForEach(viewModel.recentItems) { supply in
                    NavigationLink(value: supply) {
                        HStack(spacing: 12) {
                            ProductThumbnailView(supply: supply, size: 46)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(supply.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(supply.category.rawValue)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 3) {
                                Text("\(supply.quantity) pcs")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(supply.stockStatus == .inStock ? Color.primary : supply.stockStatus.tint)
                                Text(supply.storageLocation)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(12)
                        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: Theme.cardShadow, radius: 8, x: 0, y: 3)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Low Stock Products

    private var lowStockSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Low Stock Products")
                    .font(.headline)
                Spacer()
                if !viewModel.alertItems.isEmpty {
                    Button {
                        onViewLowStockTap()
                    } label: {
                        Text("See All")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.blueAccent)
                            .liquidGlassNavigationPill()
                    }
                    .buttonStyle(.plain)
                }
            }

            let displayItems = viewModel.alertItems
            if displayItems.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title3)
                        .foregroundStyle(StockStatus.inStock.tint)
                    Text("All craft supplies are comfortably stocked.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .cardStyle()
            } else {
                VStack(spacing: 10) {
                    ForEach(displayItems) { supply in
                        NavigationLink(value: supply) {
                            HStack(spacing: 12) {
                                ProductThumbnailView(supply: supply, size: 46)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(supply.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    HStack(spacing: 6) {
                                        Text("\(supply.quantity) left")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(supply.stockStatus.tint)
                                        Text("• Min \(supply.minimumStock)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer()

                                StatusBadge(status: supply.stockStatus)
                            }
                            .padding(12)
                            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(supply.stockStatus.tint.opacity(0.28), lineWidth: 1)
                            }
                            .shadow(color: Theme.cardShadow, radius: 8, x: 0, y: 3)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct StockAlertsSheet: View {
    @ObservedObject var store: SupplyStore
    let alertItems: [Supply]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if alertItems.isEmpty {
                    ContentUnavailableView(
                        "All Stocked Up",
                        systemImage: "checkmark.circle",
                        description: Text("No low-stock or out-of-stock alerts right now.")
                    )
                } else {
                    ForEach(alertItems) { item in
                        HStack(spacing: 12) {
                            ProductThumbnailView(supply: item, size: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.subheadline.weight(.semibold))
                                Text("\(item.quantity) remaining • Min \(item.minimumStock)")
                                    .font(.caption)
                                    .foregroundStyle(item.stockStatus.tint)
                            }
                            Spacer()
                            Button("+10") {
                                store.adjustStock(for: item.id, delta: 10)
                            }
                            .liquidGlassButton(prominent: true)
                            .tint(Theme.blueAccent)
                            .controlSize(.small)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .glassModalFormBackground()
            .navigationTitle("Stock Alerts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    DashboardView(store: .preview)
}
