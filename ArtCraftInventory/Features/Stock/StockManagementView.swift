import SwiftUI

struct StockManagementView: View {
    @ObservedObject var store: SupplyStore
    @StateObject private var viewModel: StockManagementViewModel
    @State private var showingScannerSheet = false
    @State private var showingStockAuditSheet = false

    init(store: SupplyStore) {
        self.store = store
        _viewModel = StateObject(wrappedValue: StockManagementViewModel(store: store))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    warehouseSummaryCard
                    studioWorkflowSection
                    categoryCapacitySection
                    quickOperationsSection
                    recentActivitySection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle("Stock")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 5) {
                        Image(systemName: "building.2.fill")
                            .font(.caption.weight(.semibold))
                        Text("\(viewModel.overallCapacityPercentage)% Full")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(Theme.purpleAccent)
                    .padding(.horizontal, 6)
                }

                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingScannerSheet = true
                    } label: {
                        Image(systemName: "qrcode.viewfinder")
                    }
                    .accessibilityLabel("Scan Barcode or QR Code")
                }
            }
            .navigationDestination(for: Supply.self) { supply in
                SupplyDetailView(store: store, supplyID: supply.id)
            }
            .sheet(isPresented: $showingScannerSheet) {
                BarcodeScannerSheet(store: store)
            }
            .sheet(isPresented: $showingStockAuditSheet) {
                StockAuditView(store: store)
            }
        }
    }

    // MARK: - Studio Workflows (Project Kits & Color Palette Lab)

    private var studioWorkflowSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Studio Workflows")
                .font(.headline)

            HStack(spacing: 12) {
                NavigationLink {
                    ProjectKitsView(store: store)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "tray.full.fill")
                                .font(.title3)
                                .foregroundStyle(Theme.blueAccent)
                            Spacer()
                            Text("\(store.projectKits.count)")
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(Theme.blueAccent)
                        }
                        Text("Project Kits")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("Craft & deduct recipes")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle()
                }
                .buttonStyle(.plain)

                NavigationLink {
                    ColorPaletteLabView(store: store)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "paintpalette.fill")
                                .font(.title3)
                                .foregroundStyle(Theme.purpleAccent)
                            Spacer()
                            Text("\(store.colorRecipes.count)")
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(Theme.purpleAccent)
                        }
                        Text("Palette Lab")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("Custom pigment ratios")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle()
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Warehouse Summary Card

    private var warehouseSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Studio Warehouse Overview")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.86))
                    Text("\(viewModel.totalUnits) / \(viewModel.totalCapacity) Units")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
                Spacer()
                Image(systemName: "shippingbox.and.arrow.backward.fill")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(10)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            HStack(spacing: 10) {
                movementPill(
                    title: "Stock In",
                    value: "+\(viewModel.totalStockIn)",
                    symbol: "arrow.down.left.circle.fill",
                    tint: Color(red: 0.45, green: 0.94, blue: 0.72)
                )

                movementPill(
                    title: "Stock Out",
                    value: "-\(viewModel.totalStockOut)",
                    symbol: "arrow.up.right.circle.fill",
                    tint: Color(red: 1.0, green: 0.78, blue: 0.45)
                )
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Theme.heroGradient,
            in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
        )
        .shadow(color: Theme.primary.opacity(0.24), radius: 14, x: 0, y: 7)
    }

    private func movementPill(title: String, value: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.8))
                Text(value)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Category Capacity Cards

    private var categoryCapacitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Category Inventory Capacity")
                .font(.headline)

            VStack(spacing: 12) {
                ForEach(viewModel.categoryMetrics) { metric in
                    categoryCapacityCard(metric)
                }
            }
        }
    }

    private func categoryCapacityCard(_ metric: CategoryCapacityMetric) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: metric.category.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(metric.category.tint)
                    .frame(width: 38, height: 38)
                    .background(metric.category.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(metric.title)
                        .font(.subheadline.weight(.semibold))
                    Text("\(metric.currentUnits) of \(metric.capacity) capacity • \(metric.itemCount) SKUs")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("\(metric.percentage)%")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(metric.barColor)
                    .contentTransition(.numericText())
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.lavenderSurface)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [metric.barColor.opacity(0.82), metric.barColor],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, geometry.size.width * metric.fillRatio))
                        .animation(.easeInOut(duration: 0.35), value: metric.fillRatio)
                }
            }
            .frame(height: 10)

            HStack(spacing: 12) {
                Label("In +\(metric.stockInUnits)", systemImage: "arrow.down.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.blueAccent)

                Label("Out -\(metric.stockOutUnits)", systemImage: "arrow.up.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.purpleAccent)

                Spacer()

                Label("Min \(metric.minimumStockTotal)", systemImage: "shield.lefthalf.filled")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(metric.currentUnits <= metric.minimumStockTotal ? StockStatus.lowStock.tint : .secondary)
            }
        }
        .cardStyle()
    }

    // MARK: - Quick Stock Operations

    private var quickOperationsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Quick Stock-In / Stock-Out")
                    .font(.headline)
                Spacer()
                Button {
                    showingStockAuditSheet = true
                } label: {
                    Label("Shelf Audit", systemImage: "checklist")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.purpleAccent)
                        .liquidGlassNavigationPill()
                }
                .buttonStyle(.plain)
                .disabled(store.supplies.isEmpty)

                Button {
                    showingScannerSheet = true
                } label: {
                    Label("Scan Restock", systemImage: "qrcode.viewfinder")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                        .liquidGlassNavigationPill()
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 10) {
                ForEach(viewModel.supplies) { supply in
                    HStack(spacing: 12) {
                        NavigationLink(value: supply) {
                            HStack(spacing: 10) {
                                ProductThumbnailView(supply: supply, size: 42)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(supply.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("Qty: \(supply.quantity) • Min: \(supply.minimumStock)")
                                        .font(.caption)
                                        .foregroundStyle(supply.stockStatus == .inStock ? .secondary : supply.stockStatus.tint)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        LiquidGlassContainerView(spacing: 8) {
                            HStack(spacing: 8) {
                                Button {
                                    store.adjustStock(for: supply.id, delta: -1)
                                } label: {
                                    Image(systemName: "minus")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(supply.quantity > 0 ? Color.primary : Color.secondary.opacity(0.4))
                                        .frame(width: 30, height: 30)
                                        .liquidGlassRoundedRect(cornerRadius: 9, interactive: true)
                                }
                                .buttonStyle(.plain)
                                .disabled(supply.quantity <= 0)
                                .accessibilityLabel("Stock out 1 \(supply.name)")

                                Button {
                                    store.adjustStock(for: supply.id, delta: 1)
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 30, height: 30)
                                        .background(Theme.blueAccent, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                        .liquidGlassRoundedRect(cornerRadius: 9, tint: Theme.blueAccent, interactive: true)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Stock in 1 \(supply.name)")
                            }
                        }
                    }
                    .padding(12)
                    .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: Theme.cardShadow, radius: 8, x: 0, y: 3)
                }
            }
        }
    }

    // MARK: - Recent Stock Activity Log

    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent Stock Activity")
                    .font(.headline)
                Spacer()
                if !store.activities.isEmpty {
                    Button("Clear") {
                        store.clearActivities()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.blueAccent)
                }
            }

            if store.activities.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(.secondary)
                    Text("Stock-in, stock-out, and restock adjustments will appear here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .cardStyle()
            } else {
                VStack(spacing: 10) {
                    ForEach(store.activities.prefix(8)) { activity in
                        HStack(spacing: 12) {
                            Image(systemName: activitySymbol(for: activity.kind))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(activityTint(for: activity.kind))
                                .frame(width: 34, height: 34)
                                .background(activityTint(for: activity.kind).opacity(0.14), in: Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text(activity.supplyName)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                Text("\(activity.kind.rawValue) • \(activity.timestamp.englishFormatted(date: .omitted, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(activity.deltaLabel)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(activityTint(for: activity.kind))
                                Text("Now \(activity.resultingQuantity)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(12)
                        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)
                    }
                }
            }
        }
    }

    private func activitySymbol(for kind: StockActivityKind) -> String {
        switch kind {
        case .stockIn: return "arrow.down.left"
        case .stockOut: return "arrow.up.right"
        case .added: return "plus"
        case .removed: return "trash"
        }
    }

    private func activityTint(for kind: StockActivityKind) -> Color {
        switch kind {
        case .stockIn, .added: return Theme.blueAccent
        case .stockOut: return StockStatus.lowStock.tint
        case .removed: return StockStatus.outOfStock.tint
        }
    }
}

#Preview {
    StockManagementView(store: .preview)
}
