import Charts
import SwiftUI

// MARK: - In Stock / Low Stock / Out of Stock Donut Chart

struct StockStatusChartCard: View {
    let supplies: [Supply]

    private var metrics: [StockStatusMetric] {
        InventoryAnalytics.stockStatusMetrics(from: supplies)
    }

    private var nonZeroMetrics: [StockStatusMetric] {
        metrics.filter { $0.productCount > 0 }
    }

    private var totalUnits: Int {
        supplies.reduce(0) { $0 + $1.quantity }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Stock Status Overview")
                        .font(.headline)
                    Text("In-stock, low-stock & out-of-stock breakdown")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(supplies.count) items")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.blueAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.lavenderSurface, in: Capsule())
            }

            if supplies.isEmpty {
                Text("Add supplies to see stock status distribution.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            } else {
                HStack(spacing: 16) {
                    Chart(nonZeroMetrics) { item in
                        SectorMark(
                            angle: .value("Products", item.productCount),
                            innerRadius: .ratio(0.62),
                            angularInset: 2.5
                        )
                        .foregroundStyle(item.status.tint)
                        .cornerRadius(6)
                    }
                    .frame(width: 144, height: 144)
                    .overlay {
                        VStack(spacing: 1) {
                            Text("\(supplies.count)")
                                .font(.system(.title2, design: .rounded, weight: .bold))
                            Text("\(totalUnits) units")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(metrics) { item in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(item.status.tint)
                                    .frame(width: 9, height: 9)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.status.rawValue)
                                        .font(.caption.weight(.semibold))
                                    Text("\(item.totalUnits) units")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer(minLength: 4)

                                Text("\(item.productCount)")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(item.status.tint)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .cardStyle()
    }
}

// MARK: - Storage & Stock Status Chart

struct StorageDistributionChartCard: View {
    enum Scope: String, CaseIterable, Identifiable {
        case location = "By Location"
        case category = "By Category"

        var id: String { rawValue }
    }

    let supplies: [Supply]
    @State private var scope: Scope = .location

    private var locationSummaries: [StorageLocationSummary] {
        InventoryAnalytics.storageLocationSummaries(from: supplies)
    }

    private var locationBreakdowns: [StorageStatusBreakdown] {
        InventoryAnalytics.storageStatusBreakdowns(from: supplies)
    }

    private var categoryMetrics: [CategoryStorageMetric] {
        InventoryAnalytics.categoryStorageMetrics(from: supplies)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Storage & Stock Chart")
                        .font(.headline)
                    Text("Units stored across shelves & zones by stock health")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            Picker("Storage View", selection: $scope) {
                ForEach(Scope.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)

            if supplies.isEmpty {
                Text("Add supplies with storage locations to visualize storage usage.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                switch scope {
                case .location:
                    locationChart
                case .category:
                    categoryChart
                }

                statusLegend
            }
        }
        .cardStyle()
    }

    private var locationChart: some View {
        let chartHeight = max(180, CGFloat(locationSummaries.count) * 32)
        return Chart(locationBreakdowns) { item in
            BarMark(
                x: .value("Units", item.totalUnits),
                y: .value("Storage", item.storageLocation)
            )
            .foregroundStyle(by: .value("Status", item.status.rawValue))
            .cornerRadius(5)
        }
        .chartForegroundStyleScale([
            StockStatus.inStock.rawValue: StockStatus.inStock.tint,
            StockStatus.lowStock.rawValue: StockStatus.lowStock.tint,
            StockStatus.outOfStock.rawValue: StockStatus.outOfStock.tint
        ])
        .chartLegend(.hidden)
        .chartXAxis {
            AxisMarks(position: .bottom) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [4]))
                    .foregroundStyle(Color.secondary.opacity(0.22))
                AxisValueLabel()
                    .font(.caption2)
            }
        }
        .chartYAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let location = value.as(String.self) {
                        Text(location)
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { _ in
                ForEach(locationSummaries) { summary in
                    if let yPos = proxy.position(forY: summary.storageLocation),
                       let xPos = proxy.position(forX: summary.totalUnits) {
                        Text(summary.outOfStockCount > 0 && summary.totalUnits == 0 ? "0 pcs (Out)" : "\(summary.totalUnits) pcs")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(summary.outOfStockCount > 0 && summary.totalUnits == 0 ? StockStatus.outOfStock.tint : .secondary)
                            .position(x: xPos + 34, y: yPos)
                    }
                }
            }
        }
        .padding(.trailing, 46)
        .frame(height: chartHeight)
    }

    private var categoryChart: some View {
        Chart(categoryMetrics) { item in
            BarMark(
                x: .value("Units", item.inStockUnits),
                y: .value("Category", item.category.rawValue)
            )
            .foregroundStyle(StockStatus.inStock.tint)
            .cornerRadius(5)

            BarMark(
                x: .value("Units", item.lowStockUnits),
                y: .value("Category", item.category.rawValue)
            )
            .foregroundStyle(StockStatus.lowStock.tint)
            .cornerRadius(5)
        }
        .chartXAxis {
            AxisMarks(position: .bottom) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [4]))
                    .foregroundStyle(Color.secondary.opacity(0.22))
                AxisValueLabel()
                    .font(.caption2)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { _ in
                ForEach(categoryMetrics) { item in
                    if let yPos = proxy.position(forY: item.category.rawValue),
                       let xPos = proxy.position(forX: item.totalUnits) {
                        Text("\(item.totalUnits)/\(item.capacity)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .position(x: xPos + 24, y: yPos)
                    }
                }
            }
        }
        .padding(.trailing, 34)
        .frame(height: 195)
    }

    private var statusLegend: some View {
        HStack(spacing: 14) {
            ForEach(StockStatus.allCases) { status in
                HStack(spacing: 5) {
                    Circle()
                        .fill(status.tint)
                        .frame(width: 8, height: 8)
                    Text(status.rawValue)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Most Sold Product Spotlight

struct MostSoldProductCard: View {
    let topProduct: TopSoldProductMetric?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Most Sold Product", systemImage: "flame.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.amber)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.amber.opacity(0.14), in: Capsule())

                Spacer()

                if topProduct != nil {
                    Text("#1 Best Seller")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.purpleAccent)
                }
            }

            if let topProduct {
                NavigationLink(value: topProduct.supply) {
                    HStack(spacing: 14) {
                        ProductThumbnailView(supply: topProduct.supply, size: 62)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(topProduct.supply.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Text("\(topProduct.supply.category.rawValue) • \(topProduct.supply.storageLocation)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            HStack(spacing: 8) {
                                StatusBadge(status: topProduct.supply.stockStatus)
                                Text("\(topProduct.supply.quantity) left")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer(minLength: 6)

                        VStack(alignment: .trailing, spacing: 3) {
                            Text("\(topProduct.unitsSold) sold")
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(Theme.blueAccent)
                            Text(String(format: "$%.2f", topProduct.revenue))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            } else {
                Text("Record stock-out activity to highlight your most sold craft product.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }
}

// MARK: - Top Sold Products Chart & Ranking

struct TopSoldProductsCard: View {
    let supplies: [Supply]

    private var topProducts: [TopSoldProductMetric] {
        InventoryAnalytics.mostSoldProducts(from: supplies, limit: 5)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Most Sold Products")
                        .font(.headline)
                    Text("Ranked by units stocked out / sold")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let leader = topProducts.first {
                    Text("\(leader.unitsSold) top")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.purpleAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.purpleAccent.opacity(0.12), in: Capsule())
                }
            }

            if topProducts.isEmpty {
                Text("No sales or stock-out movements recorded yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Chart(topProducts) { item in
                    BarMark(
                        x: .value("Units Sold", item.unitsSold),
                        y: .value("Product", item.supply.name)
                    )
                    .foregroundStyle(Theme.primaryGradient)
                    .cornerRadius(6)
                    .annotation(position: .trailing, spacing: 6) {
                        Text("\(item.unitsSold)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.blueAccent)
                    }
                }
                .chartXAxis {
                    AxisMarks(position: .bottom) {
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [4]))
                            .foregroundStyle(Color.secondary.opacity(0.22))
                        AxisValueLabel()
                            .font(.caption2)
                    }
                }
                .padding(.trailing, 24)
                .frame(height: max(140, CGFloat(topProducts.count) * 34))

                Divider()

                VStack(spacing: 10) {
                    ForEach(Array(topProducts.enumerated()), id: \.element.id) { index, item in
                        NavigationLink(value: item.supply) {
                            HStack(spacing: 12) {
                                Text("#\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(index == 0 ? Theme.amber : .secondary)
                                    .frame(width: 24)

                                ProductThumbnailView(supply: item.supply, size: 42)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.supply.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(item.supply.brand.isEmpty ? item.supply.category.rawValue : "\(item.supply.brand) • \(item.supply.category.rawValue)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("\(item.unitsSold) sold")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Theme.blueAccent)
                                    Text(String(format: "$%.2f", item.revenue))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        if index < topProducts.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
        .cardStyle()
    }
}
