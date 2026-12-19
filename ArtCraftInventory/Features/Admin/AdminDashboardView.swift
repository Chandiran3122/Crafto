import SwiftUI

struct AdminDashboardView: View {
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: AdminDashboardViewModel

    init(sessionManager: SessionManager, coordinator: AppCoordinator) {
        self.sessionManager = sessionManager
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: AdminDashboardViewModel(sessionManager: sessionManager))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    adminHeader
                    usersOverviewSection
                    inventoryOverviewSection
                    if !viewModel.allSupplies.isEmpty {
                        StockStatusChartCard(supplies: viewModel.allSupplies)
                    }
                    recentUsersSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle("Admin Dashboard")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.loadOverview() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(viewModel.isLoading)
                }
            }
            .task {
                await viewModel.loadOverview()
            }
            .refreshable {
                await viewModel.loadOverview()
            }
            .alert(
                "Admin Notice",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { viewModel.errorMessage = nil }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    private var adminHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Administrator Control", systemImage: "shield.checkered")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.2), in: Capsule())
                Spacer()
                if viewModel.isLoading {
                    ProgressView().tint(.white)
                }
            }

            HStack(spacing: 12) {
                Button {
                    coordinator.navigateToAdminTab(.profile)
                } label: {
                    UserAvatarView(
                        imageData: sessionManager.currentUser?.profileImageData,
                        initials: sessionManager.currentUser?.initials ?? "A",
                        size: 48
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Admin Profile")

                VStack(alignment: .leading, spacing: 3) {
                    Text(sessionManager.currentUser?.fullName ?? "Administrator")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)

                    Text("System-wide user governance, inventory oversight, and security logs.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Theme.blueAccent.opacity(0.22), radius: 14, x: 0, y: 8)
    }

    private var usersOverviewSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("User Accounts")
                    .font(.headline)
                Spacer()
                Button("Manage Users") {
                    coordinator.navigateToAdminTab(.users)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.blueAccent)
                .liquidGlassNavigationPill()
            }

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                spacing: 12
            ) {
                StatCard(
                    title: "Total Registered",
                    value: "\(viewModel.totalUsersCount)",
                    subtitle: "All accounts",
                    systemImage: "person.3.fill",
                    tint: Theme.blueAccent
                )
                StatCard(
                    title: "Active Users",
                    value: "\(viewModel.activeUsersCount)",
                    subtitle: "Permitted access",
                    systemImage: "person.crop.circle.badge.checkmark",
                    tint: StockStatus.inStock.tint
                )
                StatCard(
                    title: "Inactive Users",
                    value: "\(viewModel.inactiveUsersCount)",
                    subtitle: "Access suspended",
                    systemImage: "person.crop.circle.badge.xmark",
                    tint: StockStatus.outOfStock.tint
                )
                StatCard(
                    title: "Global Items",
                    value: "\(viewModel.totalSuppliesCount)",
                    subtitle: "Across all users",
                    systemImage: "shippingbox.fill",
                    tint: Theme.purpleAccent
                )
            }
        }
    }

    private var inventoryOverviewSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Global Inventory Health")
                    .font(.headline)
                Spacer()
                Button("Open Inventory") {
                    coordinator.navigateToAdminTab(.inventory)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.blueAccent)
                .liquidGlassNavigationPill()
            }

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                spacing: 12
            ) {
                StatCard(
                    title: "Low Stock Items",
                    value: "\(viewModel.lowStockCount)",
                    subtitle: "Global alert count",
                    systemImage: "exclamationmark.triangle.fill",
                    tint: StockStatus.lowStock.tint
                )
                StatCard(
                    title: "Out of Stock Items",
                    value: "\(viewModel.outOfStockCount)",
                    subtitle: "Empty globally",
                    systemImage: "xmark.octagon.fill",
                    tint: StockStatus.outOfStock.tint
                )
                StatCard(
                    title: "Global Valuation",
                    value: viewModel.totalInventoryValue.formatted(.currency(code: "USD").locale(.appEnglish)),
                    subtitle: "\(viewModel.totalUnitsCount) total units",
                    systemImage: "dollarsign.circle.fill",
                    tint: Theme.blueAccent
                )
                StatCard(
                    title: "Expiring / Expired",
                    value: "\(viewModel.expiringSoonCount)",
                    subtitle: "Shelf-life attention",
                    systemImage: "clock.badge.exclamationmark.fill",
                    tint: .orange
                )
            }

            Button {
                coordinator.navigateToAdminTab(.logs)
            } label: {
                HStack {
                    Label("Audit Logs & .xlsx Reports", systemImage: "doc.badge.arrow.up")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(Theme.blueAccent)
                .padding(14)
                .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)
            }
        }
    }

    private var recentUsersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recently Registered Users")
                .font(.headline)

            if viewModel.recentlyRegisteredUsers.isEmpty {
                Text("No registered users found yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle()
            } else {
                VStack(spacing: 10) {
                    ForEach(viewModel.recentlyRegisteredUsers) { user in
                        HStack(spacing: 12) {
                            UserAvatarView(
                                imageData: viewModel.resolvedProfileImageData(for: user),
                                initials: user.initials,
                                size: 40
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(user.fullName)
                                    .font(.subheadline.weight(.semibold))
                                Text(user.email)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 3) {
                                Text(user.role.displayName)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(user.role == .admin ? Theme.purpleAccent : Theme.blueAccent)
                                Text(user.accountStatus.displayName)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(user.isActive ? StockStatus.inStock.tint : StockStatus.outOfStock.tint)
                            }
                        }
                        .padding(12)
                        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)
                    }
                }
            }
        }
    }
}

#Preview {
    let session = SessionManager.preview(role: .admin)
    return AdminDashboardView(
        sessionManager: session,
        coordinator: AppCoordinator(sessionManager: session)
    )
}
