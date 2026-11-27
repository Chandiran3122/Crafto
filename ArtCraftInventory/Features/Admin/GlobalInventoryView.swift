import SwiftUI

@MainActor
final class GlobalInventoryViewModel: ObservableObject {
    @Published private(set) var supplies: [Supply] = []
    @Published private(set) var userLookup: [String: AppUser] = [:]
    @Published var searchText = ""
    @Published var selectedStatus: StockStatus?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let sessionManager: SessionManager
    private let adminService: AdminServicing
    private let userService: UserManaging
    private let permissionService: PermissionService

    init(
        sessionManager: SessionManager,
        adminService: AdminServicing? = nil,
        userService: UserManaging? = nil,
        permissionService: PermissionService = PermissionService()
    ) {
        self.sessionManager = sessionManager
        self.adminService = adminService ?? AdminService(permissionService: permissionService)
        self.userService = userService ?? sessionManager.userService
        self.permissionService = permissionService
    }

    var filteredSupplies: [Supply] {
        supplies.filter { supply in
            if let selectedStatus, supply.stockStatus != selectedStatus {
                return false
            }
            let query = searchText.trimmed
            guard !query.isEmpty else { return true }
            let owner = userLookup[supply.ownerUserId]
            return supply.matches(searchQuery: query)
                || (owner?.fullName.localizedCaseInsensitiveContains(query) == true)
                || (owner?.email.localizedCaseInsensitiveContains(query) == true)
                || supply.ownerUserId.localizedCaseInsensitiveContains(query)
        }
    }

    func ownerLabel(for ownerUserId: String) -> String {
        if let owner = userLookup[ownerUserId] {
            return "\(owner.fullName) (\(owner.email))"
        }
        return ownerUserId.isEmpty ? "Unassigned" : ownerUserId
    }

    func loadAllSupplies() async {
        do {
            let actor = try permissionService.requireAdmin(sessionManager.currentUser)
            isLoading = true
            errorMessage = nil
            defer { isLoading = false }

            async let fetchedSupplies = adminService.fetchAllSupplies(actor: actor)
            async let fetchedUsers = userService.fetchAllUsers(actor: actor)
            let (loadedSupplies, loadedUsers) = try await (fetchedSupplies, fetchedUsers)
            supplies = loadedSupplies
            userLookup = Dictionary(uniqueKeysWithValues: loadedUsers.map { ($0.uid, $0) })
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func adjustQuantity(_ supply: Supply, delta: Int) async {
        do {
            let actor = try permissionService.requireAdmin(sessionManager.currentUser)
            var updated = supply
            let previousQuantity = updated.quantity
            updated.quantity = max(0, updated.quantity + delta)
            let actualDelta = updated.quantity - previousQuantity
            if actualDelta > 0 {
                updated.stockInTotal += actualDelta
            } else if actualDelta < 0 {
                updated.stockOutTotal += abs(actualDelta)
            }
            updated.stockStatus = Supply.resolvedStatus(quantity: updated.quantity, minimumStock: updated.minimumStock)
            try await adminService.updateSupply(updated, actor: actor)
            if let idx = supplies.firstIndex(where: { $0.id == updated.id }) {
                supplies[idx] = updated
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteSupply(_ supply: Supply) async {
        do {
            let actor = try permissionService.requireAdmin(sessionManager.currentUser)
            try await adminService.deleteSupply(supply, actor: actor)
            supplies.removeAll { $0.id == supply.id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct GlobalInventoryView: View {
    @ObservedObject var sessionManager: SessionManager
    @StateObject private var viewModel: GlobalInventoryViewModel

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        _viewModel = StateObject(wrappedValue: GlobalInventoryViewModel(sessionManager: sessionManager))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                statusFilters

                List {
                    if viewModel.isLoading && viewModel.supplies.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Loading global inventory...")
                            Spacer()
                        }
                        .listRowBackground(Color.clear)
                    } else if viewModel.filteredSupplies.isEmpty {
                        ContentUnavailableView(
                            "No Inventory Items",
                            systemImage: "shippingbox",
                            description: Text("No supplies match your current filter across registered users.")
                        )
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(viewModel.filteredSupplies) { supply in
                            HStack(spacing: 12) {
                                ProductThumbnailView(supply: supply, size: 44)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(supply.name)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                    Text("\(supply.category.rawValue) • \(supply.storageLocation)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Label(viewModel.ownerLabel(for: supply.ownerUserId), systemImage: "person.fill")
                                        .font(.caption2)
                                        .foregroundStyle(Theme.blueAccent)
                                        .lineLimit(1)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 4) {
                                    Text("\(supply.quantity) pcs")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(supply.stockStatus.tint)
                                    StatusBadge(status: supply.stockStatus)
                                }
                            }
                            .padding(.vertical, 4)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    Task { await viewModel.deleteSupply(supply) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }

                                Button {
                                    Task { await viewModel.adjustQuantity(supply, delta: 5) }
                                } label: {
                                    Label("+5", systemImage: "plus.circle")
                                }
                                .tint(Theme.blueAccent)
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .background(Theme.screenBackground.ignoresSafeArea())
            .navigationTitle("Global Inventory")
            .searchable(text: $viewModel.searchText, prompt: "Search supply, category, or owner")
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 88)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.loadAllSupplies() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(viewModel.isLoading)
                }
            }
            .task {
                await viewModel.loadAllSupplies()
            }
            .refreshable {
                await viewModel.loadAllSupplies()
            }
            .alert(
                "Global Inventory",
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

    private var statusFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(
                    title: "All",
                    isSelected: viewModel.selectedStatus == nil
                ) {
                    viewModel.selectedStatus = nil
                }

                ForEach(StockStatus.allCases) { status in
                    FilterChip(
                        title: status.rawValue,
                        isSelected: viewModel.selectedStatus == status
                    ) {
                        viewModel.selectedStatus = status
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }
    }
}

#Preview {
    GlobalInventoryView(sessionManager: .preview(role: .admin))
}
