import SwiftUI

struct SupplyListView: View {
    private struct BatchLabelContext: Identifiable {
        let id = UUID()
        let locationTitle: String?
        let supplies: [Supply]
        let preselectedIDs: Set<UUID>?
    }

    private struct StockAuditContext: Identifiable {
        let id = UUID()
        let initialLocation: String?
    }

    private struct ProductSharePayload: Identifiable {
        let id = UUID()
        let url: URL
        let subject: String
    }

    @ObservedObject var store: SupplyStore
    @StateObject private var viewModel: SupplyListViewModel
    @Binding var focusSearchTrigger: Bool
    @Binding var presetLowStockTrigger: Bool
    @Binding var presetExpiringTrigger: Bool

    @State private var showingAddSheet = false
    @State private var showingScannerSheet = false
    @State private var batchLabelContext: BatchLabelContext?
    @State private var stockAuditContext: StockAuditContext?
    @State private var productSharePayload: ProductSharePayload?
    @State private var shareAlertMessage: String?
    @State private var supplyPendingDeletion: Supply?
    @State private var supplyPendingLocationMove: Supply?
    @State private var customLocationInput = ""
    @State private var isSearchPresented = false

    init(
        store: SupplyStore,
        focusSearchTrigger: Binding<Bool> = .constant(false),
        presetLowStockTrigger: Binding<Bool> = .constant(false),
        presetExpiringTrigger: Binding<Bool> = .constant(false)
    ) {
        self.store = store
        _focusSearchTrigger = focusSearchTrigger
        _presetLowStockTrigger = presetLowStockTrigger
        _presetExpiringTrigger = presetExpiringTrigger
        _viewModel = StateObject(wrappedValue: SupplyListViewModel(store: store))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                filterBar
                viewModeBar
                tableHeaderBar

                if viewModel.filteredSupplies.isEmpty {
                    emptyState
                } else if viewModel.viewMode == .byLocation {
                    locationGroupedList
                } else {
                    supplyList
                }
            }
            .glassScreenBackground()
            .navigationTitle("Inventory")
            .navigationBarTitleDisplayMode(.large)
            .searchable(
                text: $viewModel.searchText,
                isPresented: $isSearchPresented,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search Watercolor, Acrylic, Pencils..."
            )
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingScannerSheet = true
                    } label: {
                        Image(systemName: "qrcode.viewfinder")
                    }
                    .accessibilityLabel("Scan Barcode or QR Code")

                    Menu {
                        Picker("Sort by", selection: $viewModel.sortOption) {
                            ForEach(SupplyListViewModel.SortOption.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }

                        Divider()

                        Menu("Stock Status") {
                            Button {
                                viewModel.statusFilter = nil
                            } label: {
                                Label("All Statuses", systemImage: viewModel.statusFilter == nil ? "checkmark" : "")
                            }
                            ForEach(StockStatus.allCases) { status in
                                Button {
                                    viewModel.statusFilter = status
                                } label: {
                                    Label(status.rawValue, systemImage: viewModel.statusFilter == status ? "checkmark" : "")
                                }
                            }
                        }

                        Divider()

                        Button {
                            viewModel.expiringSoonOnly.toggle()
                        } label: {
                            Label(
                                "Expiring Soon / Expired",
                                systemImage: viewModel.expiringSoonOnly ? "checkmark" : "clock.badge.exclamationmark"
                            )
                        }

                        Divider()

                        Button {
                            let visible = viewModel.filteredSupplies
                            batchLabelContext = BatchLabelContext(
                                locationTitle: nil,
                                supplies: visible,
                                preselectedIDs: Set(visible.map(\.id))
                            )
                        } label: {
                            Label("Print Label Sheet (PDF)", systemImage: "printer.fill")
                        }
                        .disabled(viewModel.filteredSupplies.isEmpty)

                        Button {
                            stockAuditContext = StockAuditContext(initialLocation: nil)
                        } label: {
                            Label("Physical Stock Audit", systemImage: "checklist")
                        }
                        .disabled(store.supplies.isEmpty)

                        if viewModel.hasActiveFilters {
                            Divider()
                            Button("Reset Filters", role: .destructive) {
                                viewModel.clearFilters()
                            }
                        }
                    } label: {
                        Image(systemName: (viewModel.statusFilter == nil && !viewModel.expiringSoonOnly)
                              ? "line.3.horizontal.decrease.circle"
                              : "line.3.horizontal.decrease.circle.fill")
                    }
                    .accessibilityLabel("Filter and Sort")
                }

                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .tint(Theme.blueAccent)
                    .accessibilityLabel("Add Product")
                }
            }
            .navigationDestination(for: Supply.self) { supply in
                SupplyDetailView(store: store, supplyID: supply.id)
            }
            .sheet(isPresented: $showingAddSheet) {
                SupplyFormView(store: store, mode: .add)
            }
            .sheet(isPresented: $showingScannerSheet) {
                BarcodeScannerSheet(store: store)
            }
            .sheet(item: $batchLabelContext) { context in
                BatchLabelExportSheet(
                    supplies: context.supplies,
                    preselectedIDs: context.preselectedIDs,
                    locationTitle: context.locationTitle
                )
            }
            .sheet(item: $stockAuditContext) { context in
                StockAuditView(
                    store: store,
                    initialLocation: context.initialLocation
                )
            }
            .sheet(item: $productSharePayload) { payload in
                ActivityShareSheet(fileURL: payload.url, subject: payload.subject)
                    .presentationDetents([.medium, .large])
            }
            .alert("Share Failed", isPresented: Binding(
                get: { shareAlertMessage != nil },
                set: { if !$0 { shareAlertMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(shareAlertMessage ?? "")
            }
            .alert(
                "Move to Location",
                isPresented: Binding(
                    get: { supplyPendingLocationMove != nil },
                    set: { if !$0 { supplyPendingLocationMove = nil } }
                )
            ) {
                TextField("Drawer, Shelf, or Bin", text: $customLocationInput)
                Button("Move") {
                    if let supply = supplyPendingLocationMove {
                        viewModel.moveSupply(supply, toLocation: customLocationInput)
                    }
                    supplyPendingLocationMove = nil
                    customLocationInput = ""
                }
                Button("Cancel", role: .cancel) {
                    supplyPendingLocationMove = nil
                    customLocationInput = ""
                }
            } message: {
                Text("Enter a new drawer, shelf, or bin for \"\(supplyPendingLocationMove?.name ?? "this product")\".")
            }
            .confirmationDialog(
                "Delete Supply?",
                isPresented: Binding(
                    get: { supplyPendingDeletion != nil },
                    set: { if !$0 { supplyPendingDeletion = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let supply = supplyPendingDeletion {
                        viewModel.delete(supply)
                    }
                    supplyPendingDeletion = nil
                }
                Button("Cancel", role: .cancel) { supplyPendingDeletion = nil }
            } message: {
                Text("This permanently removes \"\(supplyPendingDeletion?.name ?? "this supply")\" from your inventory.")
            }
            .onAppear {
                if focusSearchTrigger {
                    isSearchPresented = true
                    focusSearchTrigger = false
                }
                if presetLowStockTrigger {
                    viewModel.statusFilter = .lowStock
                    presetLowStockTrigger = false
                }
                if presetExpiringTrigger {
                    viewModel.expiringSoonOnly = true
                    presetExpiringTrigger = false
                }
            }
            .onChange(of: focusSearchTrigger) { _, newValue in
                if newValue {
                    isSearchPresented = true
                    focusSearchTrigger = false
                }
            }
            .onChange(of: presetLowStockTrigger) { _, newValue in
                if newValue {
                    viewModel.statusFilter = .lowStock
                    presetLowStockTrigger = false
                }
            }
            .onChange(of: presetExpiringTrigger) { _, newValue in
                if newValue {
                    viewModel.expiringSoonOnly = true
                    presetExpiringTrigger = false
                }
            }
        }
    }

    // MARK: - Filters & Table Header

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LiquidGlassContainerView(spacing: 8) {
                HStack(spacing: 8) {
                    FilterChip(
                        title: "All",
                        isSelected: viewModel.categoryFilter == nil
                    ) {
                        viewModel.categoryFilter = nil
                    }

                    ForEach(SupplyCategory.allCases) { category in
                        FilterChip(
                            title: category.rawValue,
                            systemImage: category.icon,
                            isSelected: viewModel.categoryFilter == category
                        ) {
                            viewModel.categoryFilter = (viewModel.categoryFilter == category) ? nil : category
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
    }

    private var viewModeBar: some View {
        HStack(spacing: 10) {
            Picker("View Mode", selection: $viewModel.viewMode) {
                ForEach(SupplyListViewModel.ViewMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if !viewModel.filteredSupplies.isEmpty {
                Button {
                    let visible = viewModel.filteredSupplies
                    batchLabelContext = BatchLabelContext(
                        locationTitle: nil,
                        supplies: visible,
                        preselectedIDs: Set(visible.map(\.id))
                    )
                } label: {
                    Label("Labels", systemImage: "printer.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .liquidGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Print Batch Label Sheet PDF")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }

    private var tableHeaderBar: some View {
        HStack {
            Text(viewModel.viewMode == .byLocation
                 ? "\(viewModel.locationGroups.count) LOCATIONS • \(viewModel.filteredSupplies.count) PRODUCTS"
                 : "\(viewModel.filteredSupplies.count) PRODUCTS • CATEGORY")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
            Spacer()
            Text("QTY  •  PRICE")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 22)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    // MARK: - List & Empty State

    private var supplyList: some View {
        List {
            ForEach(viewModel.filteredSupplies) { supply in
                supplyRow(supply)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .liquidGlassScrollEdge()
    }

    private var locationGroupedList: some View {
        List {
            ForEach(viewModel.locationGroups) { group in
                Section {
                    ForEach(group.supplies) { supply in
                        supplyRow(supply)
                    }
                } header: {
                    locationSectionHeader(group)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .liquidGlassScrollEdge()
    }

    private func locationSectionHeader(_ group: SupplyListViewModel.LocationGroup) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "archivebox.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.blueAccent)
                .frame(width: 28, height: 28)
                .background(Theme.lavenderSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(group.locationName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                Text("\(group.supplies.count) items • \(group.totalUnits) total pcs")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if group.attentionCount > 0 {
                Text("\(group.attentionCount) low")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.amber)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Theme.amber.opacity(0.14), in: Capsule())
            }

            Button {
                stockAuditContext = StockAuditContext(initialLocation: group.locationName)
            } label: {
                Image(systemName: "checklist")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Theme.purpleAccent, in: Circle())
                    .liquidGlassCircle(tint: Theme.purpleAccent, interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Audit shelf \(group.locationName)")

            Button {
                batchLabelContext = BatchLabelContext(
                    locationTitle: group.locationName,
                    supplies: group.supplies,
                    preselectedIDs: Set(group.supplies.map(\.id))
                )
            } label: {
                Image(systemName: "printer.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Theme.blueAccent, in: Circle())
                    .liquidGlassCircle(tint: Theme.blueAccent, interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Print labels for \(group.locationName)")
        }
        .padding(.vertical, 4)
        .textCase(nil)
    }

    @ViewBuilder
    private func supplyRow(_ supply: Supply) -> some View {
        NavigationLink(value: supply) {
            SupplyRowView(supply: supply)
        }
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .contextMenu {
            Button {
                shareProductPDF(supply)
            } label: {
                Label("Share Product (PDF)", systemImage: "square.and.arrow.up")
            }

            Button {
                store.adjustStock(for: supply.id, delta: 5)
            } label: {
                Label("Quick Restock (+5)", systemImage: "plus.circle")
            }

            Menu("Move to Location") {
                ForEach(viewModel.knownStorageLocations.filter { $0 != supply.storageLocation.trimmed }, id: \.self) { location in
                    Button {
                        viewModel.moveSupply(supply, toLocation: location)
                    } label: {
                        Label(location, systemImage: "archivebox")
                    }
                }
                Divider()
                Button {
                    customLocationInput = supply.storageLocation
                    supplyPendingLocationMove = supply
                } label: {
                    Label("Custom Location...", systemImage: "pencil")
                }
            }

            Button(role: .destructive) {
                supplyPendingDeletion = supply
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                store.adjustStock(for: supply.id, delta: 5)
            } label: {
                Label("+5 Stock", systemImage: "plus.circle.fill")
            }
            .tint(Theme.blueAccent)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                supplyPendingDeletion = supply
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(
                viewModel.hasActiveFilters ? "No Matching Products" : "No Products Yet",
                systemImage: viewModel.hasActiveFilters ? "tray" : "paintbrush.pointed.fill"
            )
        } description: {
            Text(viewModel.hasActiveFilters
                 ? "Try clearing your search or category filter."
                 : "Tap + to add your first art or craft product.")
        } actions: {
            if viewModel.hasActiveFilters {
                Button("Reset Filters") { viewModel.clearFilters() }
                    .liquidGlassButton(prominent: true)
                    .tint(Theme.blueAccent)
            } else {
                LiquidGlassContainerView(spacing: 10) {
                    HStack(spacing: 10) {
                        Button("Add Product") { showingAddSheet = true }
                            .liquidGlassButton(prominent: true)
                            .tint(Theme.blueAccent)

                        Button("Scan Barcode") { showingScannerSheet = true }
                            .liquidGlassButton(prominent: false)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func shareProductPDF(_ supply: Supply) {
        do {
            let url = try SupplyCodeService.writeSingleProductPDF(for: supply, kind: .fullDetails)
            productSharePayload = ProductSharePayload(
                url: url,
                subject: "\(supply.name) Details (PDF)"
            )
        } catch {
            shareAlertMessage = error.localizedDescription
        }
    }
}

#Preview {
    SupplyListView(store: .preview)
}
