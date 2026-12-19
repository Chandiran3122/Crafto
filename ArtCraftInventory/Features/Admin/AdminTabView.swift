import SwiftUI

struct AdminTabView: View {
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var coordinator: AppCoordinator

    private var tabSelection: Binding<AdminTab> {
        Binding(
            get: { coordinator.selectedAdminTab },
            set: { _ = coordinator.navigateToAdminTab($0) }
        )
    }

    var body: some View {
        tabContent
            .tint(Theme.blueAccent)
            .alert(
                "Access Denied",
                isPresented: Binding(
                    get: { coordinator.accessDeniedAlertMessage != nil },
                    set: { if !$0 { coordinator.accessDeniedAlertMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { coordinator.accessDeniedAlertMessage = nil }
            } message: {
                Text(coordinator.accessDeniedAlertMessage ?? "")
            }
    }

    @ViewBuilder
    private var tabContent: some View {
        if #available(iOS 26.0, *) {
            LiquidGlassAdminTabShell(
                selection: tabSelection,
                sessionManager: sessionManager,
                coordinator: coordinator
            )
        } else {
            TabView(selection: tabSelection) {
                AdminDashboardView(sessionManager: sessionManager, coordinator: coordinator)
                    .tabItem { Label(AdminTab.dashboard.title, systemImage: AdminTab.dashboard.icon) }
                    .tag(AdminTab.dashboard)

                UserManagementView(sessionManager: sessionManager)
                    .tabItem { Label(AdminTab.users.title, systemImage: AdminTab.users.icon) }
                    .tag(AdminTab.users)

                GlobalInventoryView(sessionManager: sessionManager)
                    .tabItem { Label(AdminTab.inventory.title, systemImage: AdminTab.inventory.icon) }
                    .tag(AdminTab.inventory)

                ActivityLogsView(sessionManager: sessionManager)
                    .tabItem { Label(AdminTab.logs.title, systemImage: AdminTab.logs.icon) }
                    .tag(AdminTab.logs)

                SettingsView(sessionManager: sessionManager, store: nil)
                    .tabItem { Label(AdminTab.profile.title, systemImage: AdminTab.profile.icon) }
                    .tag(AdminTab.profile)
            }
        }
    }
}

@available(iOS 26.0, *)
private struct LiquidGlassAdminTabShell: View {
    @Binding var selection: AdminTab
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var coordinator: AppCoordinator
    @AppStorage("adminTabViewCustomization") private var customization = TabViewCustomization()

    var body: some View {
        TabView(selection: $selection) {
            Tab(AdminTab.dashboard.title, systemImage: AdminTab.dashboard.outlineIcon, value: AdminTab.dashboard) {
                AdminDashboardView(sessionManager: sessionManager, coordinator: coordinator)
            }
            .customizationID("com.craftstock.admin.dashboard")
            .customizationBehavior(.disabled, for: .sidebar, .tabBar)

            TabSection("Administration") {
                Tab(AdminTab.users.title, systemImage: AdminTab.users.outlineIcon, value: AdminTab.users) {
                    UserManagementView(sessionManager: sessionManager)
                }
                .customizationID("com.craftstock.admin.users")

                Tab(AdminTab.inventory.title, systemImage: AdminTab.inventory.outlineIcon, value: AdminTab.inventory) {
                    GlobalInventoryView(sessionManager: sessionManager)
                }
                .customizationID("com.craftstock.admin.inventory")

                Tab(AdminTab.logs.title, systemImage: AdminTab.logs.outlineIcon, value: AdminTab.logs) {
                    ActivityLogsView(sessionManager: sessionManager)
                }
                .customizationID("com.craftstock.admin.logs")
            }

            Tab(AdminTab.profile.title, systemImage: AdminTab.profile.outlineIcon, value: AdminTab.profile) {
                SettingsView(sessionManager: sessionManager, store: nil)
            }
            .customizationID("com.craftstock.admin.profile")
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewCustomization($customization)
    }
}

#Preview {
    let session = SessionManager.preview(role: .admin)
    return AdminTabView(
        sessionManager: session,
        coordinator: AppCoordinator(sessionManager: session)
    )
}
