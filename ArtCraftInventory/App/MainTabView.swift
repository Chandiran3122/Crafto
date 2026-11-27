import SwiftUI

struct MainTabView: View {
    @ObservedObject var store: SupplyStore
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var coordinator: AppCoordinator

    @State private var triggerInventorySearch = false
    @State private var triggerLowStockFilter = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch coordinator.selectedUserTab {
                case .home:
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
                case .inventory:
                    SupplyListView(
                        store: store,
                        focusSearchTrigger: $triggerInventorySearch,
                        presetLowStockTrigger: $triggerLowStockFilter
                    )
                case .stock:
                    StockManagementView(store: store)
                case .reports:
                    ReportsView(store: store)
                case .profile:
                    SettingsView(sessionManager: sessionManager, store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            FloatingTabBar(
                selection: Binding(
                    get: { coordinator.selectedUserTab },
                    set: { _ = coordinator.navigateToUserTab($0) }
                )
            )
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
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
}

#Preview {
    let session = SessionManager.preview(role: .user)
    return MainTabView(
        store: .preview,
        sessionManager: session,
        coordinator: AppCoordinator(sessionManager: session)
    )
}
