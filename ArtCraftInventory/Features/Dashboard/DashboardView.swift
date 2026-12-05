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
                    headerBar
                    overviewGrid
                    monthlyAnalyticsCard
                    recentlyAddedSection
                    lowStockSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 108)
            }
            .glassScreenBackground()
            .toolbar(.hidden, for: .navigationBar)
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

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .shadow(color: Theme.blueAccent.opacity(0.28), radius: 8, x: 0, y: 4)

                VStack(alignment: .leading, spacing: 1) {
                    Text("CraftStock")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                    Text("Art & Craft Manager")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            HStack(spacing: 8) {
                headerIconButton(systemImage: "magnifyingglass", label: "Search Inventory", action: onSearchTap)

                Button {
                    showingAlertsSheet = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "bell.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 38, height: 38)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay {
                                Circle().strokeBorder(Theme.glassBorderGradient(), lineWidth: 1)
                            }
                            .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)

                        if !viewModel.alertItems.isEmpty {
                            Circle()
                                .fill(StockStatus.outOfStock.tint)
                                .frame(width: 9, height: 9)
                                .overlay { Circle().stroke(Theme.cardBackground, lineWidth: 1.5) }
                                .offset(x: -2, y: 2)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stock Notifications")

                headerIconButton(systemImage: "person.crop.circle", label: "Profile & Menu", action: onProfileTap)
            }
        }
        .padding(.vertical, 4)
    }

    private func headerIconButton(systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 38, height: 38)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle().strokeBorder(Theme.glassBorderGradient(), lineWidth: 1)
                }
                .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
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
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.lavenderSurface, in: Capsule())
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
                    Button("See All") {
                        onViewLowStockTap()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.blueAccent)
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
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.blueAccent)
                            .controlSize(.small)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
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
