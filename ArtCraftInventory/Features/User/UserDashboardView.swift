import SwiftUI
import UIKit

struct UserDashboardView: View {
    @ObservedObject var store: SupplyStore
    @ObservedObject var sessionManager: SessionManager
    @StateObject private var viewModel: UserDashboardViewModel

    var onSearchTap: () -> Void = {}
    var onInventoryTap: () -> Void = {}
    var onProfileTap: () -> Void = {}

    @State private var showingAddSupply = false
    @State private var showingScannerSheet = false

    init(
        store: SupplyStore,
        sessionManager: SessionManager,
        onSearchTap: @escaping () -> Void = {},
        onInventoryTap: @escaping () -> Void = {},
        onProfileTap: @escaping () -> Void = {}
    ) {
        self.store = store
        self.sessionManager = sessionManager
        self.onSearchTap = onSearchTap
        self.onInventoryTap = onInventoryTap
        self.onProfileTap = onProfileTap
        _viewModel = StateObject(
            wrappedValue: UserDashboardViewModel(store: store, sessionManager: sessionManager)
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    headerBanner
                    personalSummaryGrid
                    quickActionsBar
                    studioShortcutsRow
                    MostSoldProductCard(topProduct: viewModel.topSoldProduct)
                    StockStatusChartCard(supplies: store.supplies)
                    recentlyAddedSection
                    if !viewModel.alertItems.isEmpty {
                        lowStockAlertsSection
                    }
                    if !viewModel.expiringItems.isEmpty {
                        expiringSoonAlertsSection
                    }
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
                        showingScannerSheet = true
                    } label: {
                        Image(systemName: "qrcode.viewfinder")
                    }
                    .accessibilityLabel("Scan Barcode or QR Code")
                }

                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onProfileTap) {
                        if let data = sessionManager.currentUser?.profileImageData,
                           let uiImage = UIImage(data: data) {
                            Image(uiImage: uiImage)
                                .renderingMode(.original)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 28, height: 28)
                                .clipShape(Circle())
                        } else {
                            Image(systemName: "person.crop.circle")
                        }
                    }
                    .accessibilityLabel("Profile")
                }
            }
            .navigationDestination(for: Supply.self) { supply in
                SupplyDetailView(store: store, supplyID: supply.id)
            }
            .sheet(isPresented: $showingAddSupply) {
                SupplyFormView(store: store, mode: .add)
            }
            .sheet(isPresented: $showingScannerSheet) {
                BarcodeScannerSheet(store: store)
            }
        }
    }

    private var headerBanner: some View {
        HStack(spacing: 12) {
            Button(action: onProfileTap) {
                UserAvatarView(
                    imageData: sessionManager.currentUser?.profileImageData,
                    initials: sessionManager.currentUser?.initials ?? "U",
                    size: 44
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile")

            VStack(alignment: .leading, spacing: 4) {
                Text("Welcome back, \(viewModel.greetingName)")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                HStack(spacing: 6) {
                    Label("Personal Inventory", systemImage: "person.fill.checkmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .liquidGlassCapsule()

                    if viewModel.isSyncing {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
            }

            Spacer()
        }
        .padding(.vertical, 2)
    }

    private var personalSummaryGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            spacing: 12
        ) {
            StatCard(
                title: "Total Personal Supplies",
                value: "\(viewModel.totalPersonalSupplies)",
                subtitle: "\(viewModel.metrics.totalUnits) total units",
                systemImage: "shippingbox.fill",
                tint: Theme.blueAccent
            )

            StatCard(
                title: "In-Stock Supplies",
                value: "\(viewModel.inStockCount)",
                subtitle: "Ready for projects",
                systemImage: "checkmark.circle.fill",
                tint: StockStatus.inStock.tint
            )

            StatCard(
                title: "Low-Stock Supplies",
                value: "\(viewModel.lowStockCount)",
                subtitle: "Below minimum stock",
                systemImage: "exclamationmark.triangle.fill",
                tint: StockStatus.lowStock.tint
            )

            StatCard(
                title: "Out-of-Stock Supplies",
                value: "\(viewModel.outOfStockCount)",
                subtitle: viewModel.outOfStockCount == 0 ? "All covered" : "Needs restock",
                systemImage: "xmark.octagon.fill",
                tint: StockStatus.outOfStock.tint
            )
        }
    }

    private var quickActionsBar: some View {
        LiquidGlassContainerView(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    showingAddSupply = true
                } label: {
                    Label("Add", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .liquidGlassRoundedRect(cornerRadius: 14, tint: Theme.blueAccent, interactive: true)
                }
                .buttonStyle(.plain)

                Button {
                    showingScannerSheet = true
                } label: {
                    Label("Scan", systemImage: "qrcode.viewfinder")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.purpleAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .liquidGlassRoundedRect(cornerRadius: 14, interactive: true)
                }
                .buttonStyle(.plain)

                Button(action: onInventoryTap) {
                    Label("Inventory", systemImage: "square.grid.2x2.fill")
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

    private var studioShortcutsRow: some View {
        HStack(spacing: 10) {
            NavigationLink {
                ProjectKitsView(store: store)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "tray.full.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Project Kits")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("\(store.projectKits.count) recipes")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)
            }
            .buttonStyle(.plain)

            NavigationLink {
                ColorPaletteLabView(store: store)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "paintpalette.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.purpleAccent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Palette Lab")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("\(store.colorRecipes.count) shades")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)
            }
            .buttonStyle(.plain)
        }
    }

    private var recentlyAddedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recently Added Supplies")
                    .font(.headline)
                Spacer()
                if !viewModel.recentSupplies.isEmpty {
                    Button(action: onInventoryTap) {
                        Text("View All")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.blueAccent)
                            .liquidGlassNavigationPill()
                    }
                    .buttonStyle(.plain)
                }
            }

            if viewModel.recentSupplies.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "paintbrush.pointed.fill")
                        .font(.title2)
                        .foregroundStyle(Theme.blueAccent)
                    Text("No Products Added Yet")
                        .font(.subheadline.weight(.semibold))
                    Text("Add your first craft product to start tracking stock, prices, and shelf locations.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Button {
                        showingAddSupply = true
                    } label: {
                        Label("Add Your First Product", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .cardStyle()
            } else {
                VStack(spacing: 10) {
                    ForEach(viewModel.recentSupplies) { supply in
                        NavigationLink(value: supply) {
                            HStack(spacing: 12) {
                                ProductThumbnailView(supply: supply, size: 46)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(supply.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("\(supply.category.rawValue) • \(supply.storageLocation)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 3) {
                                    Text("\(supply.quantity) pcs")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(supply.stockStatus.tint)
                                    StatusBadge(status: supply.stockStatus)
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
    }

    private var lowStockAlertsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Attention Needed")
                .font(.headline)

            ForEach(viewModel.alertItems.prefix(4)) { supply in
                NavigationLink(value: supply) {
                    HStack(spacing: 12) {
                        ProductThumbnailView(supply: supply, size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(supply.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("\(supply.quantity) left • Min \(supply.minimumStock)")
                                .font(.caption)
                                .foregroundStyle(supply.stockStatus.tint)
                        }
                        Spacer()
                        StatusBadge(status: supply.stockStatus)
                    }
                    .padding(12)
                    .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var expiringSoonAlertsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Shelf-Life Alerts")
                .font(.headline)

            ForEach(viewModel.expiringItems.prefix(4)) { supply in
                NavigationLink(value: supply) {
                    HStack(spacing: 12) {
                        ProductThumbnailView(supply: supply, size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(supply.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            if let status = supply.expirationStatus() {
                                Text(status.detailLabel)
                                    .font(.caption)
                                    .foregroundStyle(status.tint)
                            }
                        }
                        Spacer()
                        if let badge = ExpirationBadge(supply: supply) {
                            badge
                        }
                    }
                    .padding(12)
                    .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

#Preview {
    UserDashboardView(store: .preview, sessionManager: .preview(role: .user))
}
