import SwiftUI

struct SupplyListView: View {
    @ObservedObject var store: SupplyStore
    @StateObject private var viewModel: SupplyListViewModel
    @Binding var focusSearchTrigger: Bool
    @Binding var presetLowStockTrigger: Bool

    @State private var showingAddSheet = false
    @State private var showingScannerSheet = false
    @State private var supplyPendingDeletion: Supply?
    @FocusState private var isSearchFocused: Bool

    init(
        store: SupplyStore,
        focusSearchTrigger: Binding<Bool> = .constant(false),
        presetLowStockTrigger: Binding<Bool> = .constant(false)
    ) {
        self.store = store
        _focusSearchTrigger = focusSearchTrigger
        _presetLowStockTrigger = presetLowStockTrigger
        _viewModel = StateObject(wrappedValue: SupplyListViewModel(store: store))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topHeader
                searchField
                filterBar
                tableHeaderBar

                if viewModel.filteredSupplies.isEmpty {
                    emptyState
                } else {
                    supplyList
                }
            }
            .glassScreenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Supply.self) { supply in
                SupplyDetailView(store: store, supplyID: supply.id)
            }
            .sheet(isPresented: $showingAddSheet) {
                SupplyFormView(store: store, mode: .add)
            }
            .sheet(isPresented: $showingScannerSheet) {
                BarcodeScannerSheet(store: store)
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
            .onChange(of: focusSearchTrigger) { _, newValue in
                if newValue {
                    isSearchFocused = true
                    focusSearchTrigger = false
                }
            }
            .onChange(of: presetLowStockTrigger) { _, newValue in
                if newValue {
                    viewModel.statusFilter = .lowStock
                    presetLowStockTrigger = false
                }
            }
        }
    }

    // MARK: - Header & Search

    private var topHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Inventory")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Text("\(viewModel.filteredSupplies.count) products shown")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    showingScannerSheet = true
                } label: {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay {
                            Circle().strokeBorder(Theme.glassBorderGradient(), lineWidth: 1)
                        }
                        .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)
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

                    if viewModel.hasActiveFilters {
                        Divider()
                        Button("Reset Filters", role: .destructive) {
                            viewModel.clearFilters()
                        }
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle((viewModel.statusFilter == nil && !viewModel.expiringSoonOnly) ? Color.primary : Theme.blueAccent)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay {
                            Circle().strokeBorder(Theme.glassBorderGradient(), lineWidth: 1)
                        }
                        .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)
                }

                Button {
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Theme.primaryGradient, in: Circle())
                        .shadow(color: Theme.blueAccent.opacity(0.28), radius: 8, x: 0, y: 4)
                }
                .accessibilityLabel("Add Product")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search Watercolor, Acrylic, Pencils...", text: $viewModel.searchText)
                .focused($isSearchFocused)
                .keyboardType(.default)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.glassTint)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Theme.glassBorderGradient(), lineWidth: 1)
        }
        .shadow(color: Theme.cardShadow, radius: 6, x: 0, y: 2)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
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
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
    }

    private var tableHeaderBar: some View {
        HStack {
            Text("PRODUCT & CATEGORY")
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
                NavigationLink(value: supply) {
                    SupplyRowView(supply: supply)
                }
                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .contextMenu {
                    ShareLink(
                        item: supply.shareSummaryText,
                        subject: Text(supply.name),
                        preview: SharePreview(supply.name, icon: Image(systemName: supply.category.icon))
                    ) {
                        Label("Share Product", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        store.adjustStock(for: supply.id, delta: 5)
                    } label: {
                        Label("Quick Restock (+5)", systemImage: "plus.circle")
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

                    if supply.stockStatus != .inStock {
                        Button {
                            viewModel.updateStatus(for: supply, to: .inStock)
                        } label: {
                            Label("Restock", systemImage: "checkmark.circle")
                        }
                        .tint(StockStatus.inStock.tint)
                    } else {
                        Button {
                            viewModel.updateStatus(for: supply, to: .lowStock)
                        } label: {
                            Label("Low", systemImage: "exclamationmark.triangle")
                        }
                        .tint(StockStatus.lowStock.tint)
                    }
                }
            }

            Color.clear
                .frame(height: 96)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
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
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.blueAccent)
            } else {
                Button("Add Product") { showingAddSheet = true }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.blueAccent)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

#Preview {
    SupplyListView(store: .preview)
}
