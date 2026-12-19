import SwiftUI

struct UserInventoryGroup: Identifiable, Hashable {
    let id: String
    let owner: AppUser?
    let supplies: [Supply]

    var displayName: String {
        if let fullName = owner?.fullName, !fullName.trimmed.isEmpty {
            return fullName
        }
        return id.isEmpty ? "Unassigned" : id
    }

    var email: String {
        owner?.email ?? ""
    }

    var studioName: String {
        owner?.studioName ?? ""
    }

    var initials: String {
        if let owner {
            return owner.initials
        }
        let words = displayName.split(separator: " ")
        let letters = words.prefix(2).compactMap { $0.first }
        return letters.isEmpty ? "U" : String(letters).uppercased()
    }

    var itemsCount: Int { supplies.count }

    var totalUnits: Int {
        supplies.reduce(0) { $0 + $1.quantity }
    }

    var totalValue: Double {
        supplies.reduce(0.0) { $0 + $1.totalValue }
    }

    var alertCount: Int {
        supplies.filter {
            let status = Supply.resolvedStatus(quantity: $0.quantity, minimumStock: $0.minimumStock)
            return status == .lowStock || status == .outOfStock
        }.count
    }
}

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
            if let selectedStatus,
               Supply.resolvedStatus(quantity: supply.quantity, minimumStock: supply.minimumStock) != selectedStatus {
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

    var userInventoryGroups: [UserInventoryGroup] {
        let grouped = Dictionary(grouping: filteredSupplies, by: \.ownerUserId)
        return grouped.map { ownerId, userSupplies in
            UserInventoryGroup(
                id: ownerId,
                owner: userLookup[ownerId],
                supplies: userSupplies.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            )
        }
        .sorted { lhs, rhs in
            if lhs.id.isEmpty != rhs.id.isEmpty {
                return !lhs.id.isEmpty
            }
            let nameOrder = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    func supplies(for ownerUserId: String, status: StockStatus? = nil, searchQuery: String = "") -> [Supply] {
        let trimmedQuery = searchQuery.trimmed
        return supplies
            .filter { supply in
                guard supply.ownerUserId == ownerUserId else { return false }
                if let status,
                   Supply.resolvedStatus(quantity: supply.quantity, minimumStock: supply.minimumStock) != status {
                    return false
                }
                guard !trimmedQuery.isEmpty else { return true }
                return supply.matches(searchQuery: trimmedQuery)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func resolvedProfileImageData(for owner: AppUser?) -> Data? {
        guard let owner else { return nil }
        if sessionManager.currentUser?.uid == owner.uid {
            return sessionManager.currentUser?.profileImageData ?? owner.profileImageData
        }
        return owner.profileImageData
    }

    var totalGlobalValue: Double {
        filteredSupplies.reduce(0.0) { $0 + $1.totalValue }
    }

    var totalUnitsCount: Int {
        filteredSupplies.reduce(0) { $0 + $1.quantity }
    }

    var lowOrOutCount: Int {
        filteredSupplies.filter {
            let status = Supply.resolvedStatus(quantity: $0.quantity, minimumStock: $0.minimumStock)
            return status == .lowStock || status == .outOfStock
        }.count
    }

    func exportGlobalInventoryURL() throws -> URL {
        try ExcelExportService.writeGlobalInventoryWorkbookFile(
            supplies: filteredSupplies,
            userLookup: userLookup
        )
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
    private struct SharePayload: Identifiable {
        let id = UUID()
        let url: URL
        let subject: String
    }

    @ObservedObject var sessionManager: SessionManager
    @StateObject private var viewModel: GlobalInventoryViewModel
    @State private var sharePayload: SharePayload?

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        _viewModel = StateObject(wrappedValue: GlobalInventoryViewModel(sessionManager: sessionManager))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                statusFilters

                if !viewModel.filteredSupplies.isEmpty {
                    analyticsSummaryStrip
                }

                List {
                    if viewModel.isLoading && viewModel.supplies.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Loading global inventory...")
                            Spacer()
                        }
                        .listRowBackground(Color.clear)
                    } else if viewModel.userInventoryGroups.isEmpty {
                        ContentUnavailableView(
                            "No Inventory Items",
                            systemImage: "shippingbox",
                            description: Text("No users or supplies match your current filter.")
                        )
                        .listRowBackground(Color.clear)
                    } else {
                        Section {
                            ForEach(viewModel.userInventoryGroups) { group in
                                NavigationLink {
                                    UserGlobalInventoryDetailView(
                                        viewModel: viewModel,
                                        ownerUserId: group.id,
                                        initialStatus: viewModel.selectedStatus
                                    )
                                } label: {
                                    userGroupRow(group)
                                }
                            }
                        } header: {
                            Text("Users (\(viewModel.userInventoryGroups.count))")
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .liquidGlassScrollEdge()
            }
            .glassScreenBackground()
            .navigationTitle("Global Inventory")
            .searchable(text: $viewModel.searchText, prompt: "Search supply, category, or owner")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        exportGlobalInventory()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .disabled(viewModel.filteredSupplies.isEmpty)
                    .accessibilityLabel("Export Global Inventory (.xlsx)")

                    Button {
                        Task { await viewModel.loadAllSupplies() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(viewModel.isLoading)
                    .accessibilityLabel("Refresh Global Inventory")
                }
            }
            .sheet(item: $sharePayload) { payload in
                ActivityShareSheet(fileURL: payload.url, subject: payload.subject)
                    .presentationDetents([.medium, .large])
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

    private var analyticsSummaryStrip: some View {
        HStack(spacing: 10) {
            summaryMetricPill(title: "Items", value: "\(viewModel.filteredSupplies.count)", tint: Theme.blueAccent)
            summaryMetricPill(title: "Units", value: "\(viewModel.totalUnitsCount)", tint: Theme.purpleAccent)
            summaryMetricPill(title: "Value", value: viewModel.totalGlobalValue.formatted(.currency(code: "USD").locale(.appEnglish)), tint: StockStatus.inStock.tint)
            summaryMetricPill(title: "Alerts", value: "\(viewModel.lowOrOutCount)", tint: viewModel.lowOrOutCount > 0 ? StockStatus.lowStock.tint : StockStatus.inStock.tint)
        }
        .padding(.horizontal, 16)
    }

    private func summaryMetricPill(title: String, value: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Theme.cardShadow, radius: 4, x: 0, y: 2)
    }

    private var statusFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LiquidGlassContainerView(spacing: 8) {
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
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }
    }

    private func userGroupRow(_ group: UserInventoryGroup) -> some View {
        HStack(spacing: 12) {
            UserAvatarView(
                imageData: viewModel.resolvedProfileImageData(for: group.owner),
                initials: group.initials,
                size: 46
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(group.displayName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                if !group.email.isEmpty {
                    Text(group.email)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if !group.studioName.trimmed.isEmpty {
                    Text(group.studioName)
                        .font(.caption2)
                        .foregroundStyle(Theme.blueAccent)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                Text("\(group.itemsCount) \(group.itemsCount == 1 ? "item" : "items") · \(group.totalUnits) pcs")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.blueAccent)

                Text(group.totalValue.formatted(.currency(code: "USD").locale(.appEnglish)))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)

                if group.alertCount > 0 {
                    Text("\(group.alertCount) \(group.alertCount == 1 ? "alert" : "alerts")")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(StockStatus.lowStock.tint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(StockStatus.lowStock.tint.opacity(0.14), in: Capsule())
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func exportGlobalInventory() {
        do {
            let url = try viewModel.exportGlobalInventoryURL()
            sharePayload = SharePayload(
                url: url,
                subject: "CraftStock Global Inventory (\(viewModel.filteredSupplies.count) items)"
            )
        } catch {
            viewModel.errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    GlobalInventoryView(sessionManager: .preview(role: .admin))
}
private struct UserGlobalInventoryDetailView: View {
    @ObservedObject var viewModel: GlobalInventoryViewModel
    let ownerUserId: String

    @State private var selectedStatus: StockStatus?
    @State private var searchText = ""
    @State private var selectedSupply: Supply?

    init(
        viewModel: GlobalInventoryViewModel,
        ownerUserId: String,
        initialStatus: StockStatus? = nil
    ) {
        self.viewModel = viewModel
        self.ownerUserId = ownerUserId
        _selectedStatus = State(initialValue: initialStatus)
    }

    private var owner: AppUser? {
        viewModel.userLookup[ownerUserId]
    }

    private var displayName: String {
        if let fullName = owner?.fullName, !fullName.trimmed.isEmpty {
            return fullName
        }
        return ownerUserId.isEmpty ? "Unassigned" : ownerUserId
    }

    private var initials: String {
        if let owner {
            return owner.initials
        }
        let words = displayName.split(separator: " ")
        let letters = words.prefix(2).compactMap { $0.first }
        return letters.isEmpty ? "U" : String(letters).uppercased()
    }

    private var userSupplies: [Supply] {
        viewModel.supplies(for: ownerUserId, status: selectedStatus, searchQuery: searchText)
    }

    private var totalUnits: Int {
        userSupplies.reduce(0) { $0 + $1.quantity }
    }

    private var totalValue: Double {
        userSupplies.reduce(0.0) { $0 + $1.totalValue }
    }

    private var alertCount: Int {
        userSupplies.filter {
            let status = Supply.resolvedStatus(quantity: $0.quantity, minimumStock: $0.minimumStock)
            return status == .lowStock || status == .outOfStock
        }.count
    }

    var body: some View {
        VStack(spacing: 10) {
            userSummaryHeader
            statusFilters

            if !userSupplies.isEmpty {
                userMetricsStrip
            }

            List {
                if userSupplies.isEmpty {
                    ContentUnavailableView(
                        "No Stocked Products",
                        systemImage: "shippingbox",
                        description: Text("No products match the current filter for \(displayName).")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(userSupplies) { supply in
                            let resolvedStatus = Supply.resolvedStatus(quantity: supply.quantity, minimumStock: supply.minimumStock)
                            Button {
                                selectedSupply = supply
                            } label: {
                                HStack(spacing: 12) {
                                    ProductThumbnailView(supply: supply, size: 44)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(supply.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        Text("\(supply.category.rawValue) • \(supply.storageLocation)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)

                                        if !supply.brand.trimmed.isEmpty {
                                            Text(supply.brand)
                                                .font(.caption2)
                                                .foregroundStyle(Theme.blueAccent)
                                                .lineLimit(1)
                                        }
                                    }

                                    Spacer(minLength: 8)

                                    VStack(alignment: .trailing, spacing: 4) {
                                        Text("\(supply.quantity) pcs")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(resolvedStatus.tint)
                                        StatusBadge(status: resolvedStatus)
                                    }

                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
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
                    } header: {
                        Text("Stocked Products (\(userSupplies.count))")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .liquidGlassScrollEdge()
        }
        .glassScreenBackground()
        .navigationTitle(displayName)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search stocked products")
        .sheet(item: $selectedSupply) { supply in
            AdminSupplyImportantDetailsSheet(
                supply: supply,
                ownerLabel: viewModel.ownerLabel(for: supply.ownerUserId)
            )
        }
    }

    private var userSummaryHeader: some View {
        HStack(spacing: 12) {
            UserAvatarView(
                imageData: viewModel.resolvedProfileImageData(for: owner),
                initials: initials,
                size: 46
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(displayName)
                    .font(.headline)
                    .lineLimit(1)

                if let email = owner?.email, !email.isEmpty {
                    Text(email)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if let studio = owner?.studioName, !studio.trimmed.isEmpty {
                    Text(studio)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Theme.cardShadow, radius: 4, x: 0, y: 2)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var statusFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LiquidGlassContainerView(spacing: 8) {
                HStack(spacing: 8) {
                    FilterChip(
                        title: "All",
                        isSelected: selectedStatus == nil
                    ) {
                        selectedStatus = nil
                    }

                    ForEach(StockStatus.allCases) { status in
                        FilterChip(
                            title: status.rawValue,
                            isSelected: selectedStatus == status
                        ) {
                            selectedStatus = status
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var userMetricsStrip: some View {
        HStack(spacing: 10) {
            metricPill(title: "Items", value: "\(userSupplies.count)", tint: Theme.blueAccent)
            metricPill(title: "Units", value: "\(totalUnits)", tint: Theme.purpleAccent)
            metricPill(
                title: "Value",
                value: totalValue.formatted(.currency(code: "USD").locale(.appEnglish)),
                tint: StockStatus.inStock.tint
            )
            metricPill(
                title: "Alerts",
                value: "\(alertCount)",
                tint: alertCount > 0 ? StockStatus.lowStock.tint : StockStatus.inStock.tint
            )
        }
        .padding(.horizontal, 16)
    }

    private func metricPill(title: String, value: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Theme.cardShadow, radius: 4, x: 0, y: 2)
    }
}

private struct AdminSupplyImportantDetailsSheet: View {
    let supply: Supply
    let ownerLabel: String

    @Environment(\.dismiss) private var dismiss

    private var resolvedStatus: StockStatus {
        Supply.resolvedStatus(quantity: supply.quantity, minimumStock: supply.minimumStock)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        ProductThumbnailView(supply: supply, size: 60)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(supply.name)
                                .font(.headline)

                            Text(supply.brand.trimmed.isEmpty ? supply.category.rawValue : "\(supply.category.rawValue) • \(supply.brand)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 6) {
                                StatusBadge(status: resolvedStatus)
                                if supply.expirationDate != nil {
                                    ExpirationBadge(supply: supply)
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Stock & Valuation") {
                    LabeledContent("Current Stock") {
                        Text("\(supply.quantity) pcs")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(resolvedStatus.tint)
                    }
                    LabeledContent("Minimum Stock", value: "\(supply.minimumStock) pcs")
                    LabeledContent(
                        "Unit Price",
                        value: supply.unitPrice.formatted(.currency(code: "USD").locale(.appEnglish))
                    )
                    LabeledContent(
                        "Total Stock Value",
                        value: supply.totalValue.formatted(.currency(code: "USD").locale(.appEnglish))
                    )
                }

                Section("Important Product Details") {
                    LabeledContent("Owner", value: ownerLabel)
                    LabeledContent("Storage Location", value: supply.storageLocation.trimmed.isEmpty ? "—" : supply.storageLocation)
                    LabeledContent("Stock Status", value: resolvedStatus.rawValue)

                    if !supply.colorCode.trimmed.isEmpty {
                        LabeledContent("SKU / Color Code", value: supply.colorCode)
                    }
                    if !supply.shade.trimmed.isEmpty {
                        LabeledContent("Shade", value: supply.shade)
                    }
                    if !supply.barcode.trimmed.isEmpty {
                        LabeledContent("Barcode", value: supply.barcode)
                    }
                    if !supply.supplierName.trimmed.isEmpty {
                        LabeledContent("Supplier", value: supply.supplierName)
                    }

                    LabeledContent(
                        "Purchase Date",
                        value: supply.purchaseDate.englishFormatted(date: .abbreviated, time: .omitted)
                    )

                    if let expirationDate = supply.expirationDate {
                        LabeledContent(
                            "Expiration Date",
                            value: expirationDate.englishFormatted(date: .abbreviated, time: .omitted)
                        )
                    }

                    LabeledContent(
                        "Last Updated",
                        value: supply.updatedAt.englishFormatted(date: .abbreviated, time: .shortened)
                    )
                }
            }
            .scrollContentBackground(.hidden)
            .glassScreenBackground()
            .navigationTitle("Product Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

