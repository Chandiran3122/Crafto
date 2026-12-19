import SwiftUI

struct MainTabView: View {
    @ObservedObject var store: SupplyStore
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var coordinator: AppCoordinator

    @State private var triggerInventorySearch = false
    @State private var triggerLowStockFilter = false
    @State private var triggerExpiringFilter = false
    @State private var showingDeepLinkedScanner = false
    @State private var deepLinkedSupply: Supply?

    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { coordinator.selectedUserTab },
            set: { _ = coordinator.navigateToUserTab($0) }
        )
    }

    var body: some View {
        tabContent
            .tint(Theme.blueAccent)
            .onAppear {
                processPendingDeepLink()
            }
            .onChange(of: coordinator.pendingDeepLink) { _, _ in
                processPendingDeepLink()
            }
            .onChange(of: store.supplies) { _, _ in
                processPendingDeepLink()
            }
            .sheet(isPresented: $showingDeepLinkedScanner) {
                BarcodeScannerSheet(store: store)
            }
            .sheet(item: $deepLinkedSupply) { supply in
                NavigationStack {
                    SupplyDetailView(store: store, supplyID: supply.id)
                }
            }
            .alert(
                "Storage Notice",
                isPresented: Binding(
                    get: { store.errorMessage != nil },
                    set: { if !$0 { store.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
    }

    @ViewBuilder
    private var tabContent: some View {
        if #available(iOS 26.0, *) {
            LiquidGlassMainTabShell(
                selection: tabSelection,
                homeTabView: homeTabView,
                inventoryTabView: inventoryTabView,
                stockTabView: stockTabView,
                reportsTabView: reportsTabView,
                profileTabView: profileTabView
            )
        } else {
            TabView(selection: tabSelection) {
                homeTabView
                    .tabItem { Label(AppTab.home.rawValue, systemImage: AppTab.home.symbol) }
                    .tag(AppTab.home)

                inventoryTabView
                    .tabItem { Label(AppTab.inventory.rawValue, systemImage: AppTab.inventory.symbol) }
                    .tag(AppTab.inventory)

                stockTabView
                    .tabItem { Label(AppTab.stock.rawValue, systemImage: AppTab.stock.symbol) }
                    .tag(AppTab.stock)

                reportsTabView
                    .tabItem { Label(AppTab.reports.rawValue, systemImage: AppTab.reports.symbol) }
                    .tag(AppTab.reports)

                profileTabView
                    .tabItem { Label(AppTab.profile.rawValue, systemImage: AppTab.profile.symbol) }
                    .tag(AppTab.profile)
            }
        }
    }

    private var homeTabView: some View {
        UserDashboardView(
            store: store,
            sessionManager: sessionManager,
            onSearchTap: {
                _ = coordinator.navigateToUserTab(.inventory)
                triggerInventorySearch = true
            },
            onInventoryTap: {
                _ = coordinator.navigateToUserTab(.inventory)
            },
            onProfileTap: {
                _ = coordinator.navigateToUserTab(.profile)
            }
        )
    }

    private var inventoryTabView: some View {
        SupplyListView(
            store: store,
            focusSearchTrigger: $triggerInventorySearch,
            presetLowStockTrigger: $triggerLowStockFilter,
            presetExpiringTrigger: $triggerExpiringFilter
        )
    }

    private func processPendingDeepLink() {
        guard let pending = coordinator.pendingDeepLink else { return }
        switch pending {
        case .scanner:
            _ = coordinator.consumePendingDeepLink()
            showingDeepLinkedScanner = true
        case .inventory(let filter):
            _ = coordinator.consumePendingDeepLink()
            _ = coordinator.navigateToUserTab(.inventory)
            switch filter {
            case .lowStock:
                triggerLowStockFilter = true
            case .expiring:
                triggerExpiringFilter = true
            case .none:
                break
            }
        case .supplyDetail(let supplyID):
            if let supply = store.supply(withID: supplyID) {
                _ = coordinator.consumePendingDeepLink()
                _ = coordinator.navigateToUserTab(.inventory)
                deepLinkedSupply = supply
            }
        }
    }

    private var stockTabView: some View {
        StockManagementView(store: store)
    }

    private var reportsTabView: some View {
        ReportsView(store: store)
    }

    private var profileTabView: some View {
        SettingsView(sessionManager: sessionManager, store: store)
    }
}

@available(iOS 26.0, *)
private struct LiquidGlassMainTabShell<
    Home: View,
    Inventory: View,
    Stock: View,
    Reports: View,
    Profile: View
>: View {
    @Binding var selection: AppTab
    let homeTabView: Home
    let inventoryTabView: Inventory
    let stockTabView: Stock
    let reportsTabView: Reports
    let profileTabView: Profile
    @AppStorage("mainTabViewCustomization") private var customization = TabViewCustomization()

    var body: some View {
        TabView(selection: $selection) {
            Tab(AppTab.home.rawValue, systemImage: AppTab.home.outlineSymbol, value: AppTab.home) {
                homeTabView
            }
            .customizationID("com.craftstock.main.home")
            .customizationBehavior(.disabled, for: .sidebar, .tabBar)

            TabSection("Workspace") {
                Tab(AppTab.inventory.rawValue, systemImage: AppTab.inventory.outlineSymbol, value: AppTab.inventory) {
                    inventoryTabView
                }
                .customizationID("com.craftstock.main.inventory")

                Tab(AppTab.stock.rawValue, systemImage: AppTab.stock.outlineSymbol, value: AppTab.stock) {
                    stockTabView
                }
                .customizationID("com.craftstock.main.stock")

                Tab(AppTab.reports.rawValue, systemImage: AppTab.reports.outlineSymbol, value: AppTab.reports) {
                    reportsTabView
                }
                .customizationID("com.craftstock.main.reports")
            }

            Tab(AppTab.profile.rawValue, systemImage: AppTab.profile.outlineSymbol, value: AppTab.profile) {
                profileTabView
            }
            .customizationID("com.craftstock.main.profile")
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewCustomization($customization)
    }
}

#Preview {
    let session = SessionManager.preview(role: .user)
    return MainTabView(
        store: .preview,
        sessionManager: session,
        coordinator: AppCoordinator(sessionManager: session)
    )
}
