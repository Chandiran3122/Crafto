import SwiftUI

struct AdminTabView: View {
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var coordinator: AppCoordinator

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch coordinator.selectedAdminTab {
                case .dashboard:
                    AdminDashboardView(sessionManager: sessionManager, coordinator: coordinator)
                case .users:
                    UserManagementView(sessionManager: sessionManager)
                case .inventory:
                    GlobalInventoryView(sessionManager: sessionManager)
                case .logs:
                    ActivityLogsView(sessionManager: sessionManager)
                case .profile:
                    SettingsView(sessionManager: sessionManager, store: nil)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            AdminFloatingTabBar(
                selectedTab: Binding(
                    get: { coordinator.selectedAdminTab },
                    set: { _ = coordinator.navigateToAdminTab($0) }
                )
            )
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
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
}

private struct AdminFloatingTabBar: View {
    @Binding var selectedTab: AdminTab
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AdminTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            if isSelected {
                                Capsule()
                                    .fill(Theme.lavenderSurface)
                                    .matchedGeometryEffect(id: "AdminTabHighlight", in: namespace)
                                    .frame(width: 48, height: 30)
                            }
                            Image(systemName: tab.icon)
                                .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? Theme.blueAccent : .secondary)
                        }
                        Text(tab.title)
                            .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Theme.blueAccent : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(Color.white.opacity(0.45), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.10), radius: 18, x: 0, y: 8)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}

#Preview {
    let session = SessionManager.preview(role: .admin)
    return AdminTabView(
        sessionManager: session,
        coordinator: AppCoordinator(sessionManager: session)
    )
}
