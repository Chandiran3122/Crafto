import Foundation
import Combine

@MainActor
final class SupplyListViewModel: ObservableObject {
    enum SortOption: String, CaseIterable, Identifiable {
        case recent = "Recently Added"
        case name = "Name (A–Z)"
        case quantityLow = "Lowest Quantity"
        case priceHigh = "Highest Price"

        var id: String { rawValue }
    }

    @Published var searchText = ""
    @Published var categoryFilter: SupplyCategory?
    @Published var statusFilter: StockStatus?
    @Published var expiringSoonOnly = false
    @Published var sortOption: SortOption = .recent
    @Published private(set) var filteredSupplies: [Supply] = []

    private let store: SupplyStore
    private var cancellables = Set<AnyCancellable>()

    init(store: SupplyStore) {
        self.store = store

        Publishers.CombineLatest4(
            store.$supplies,
            $searchText,
            $categoryFilter,
            $statusFilter
        )
        .combineLatest($sortOption, $expiringSoonOnly)
        .map { combined, sort, expiringOnly in
            let (supplies, query, category, status) = combined
            return Self.applyFilters(
                to: supplies,
                query: query,
                category: category,
                status: status,
                expiringSoonOnly: expiringOnly,
                sort: sort
            )
        }
        .sink { [weak self] in self?.filteredSupplies = $0 }
        .store(in: &cancellables)
    }

    var hasActiveFilters: Bool {
        categoryFilter != nil || statusFilter != nil || expiringSoonOnly || !searchText.isEmpty
    }

    func clearFilters() {
        searchText = ""
        categoryFilter = nil
        statusFilter = nil
        expiringSoonOnly = false
    }

    func updateStatus(for supply: Supply, to status: StockStatus) {
        var updated = supply
        updated.stockStatus = status
        if status == .outOfStock {
            updated.quantity = 0
        } else if status == .inStock && updated.quantity <= updated.minimumStock {
            updated.quantity = updated.minimumStock + 8
        }
        store.update(updated)
    }

    func delete(_ supply: Supply) {
        store.delete(id: supply.id)
    }

    private static func applyFilters(
        to supplies: [Supply],
        query: String,
        category: SupplyCategory?,
        status: StockStatus?,
        expiringSoonOnly: Bool,
        sort: SortOption
    ) -> [Supply] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        let filtered = supplies.filter { supply in
            if let category, supply.category != category { return false }
            if let status, supply.stockStatus != status { return false }
            if expiringSoonOnly, !supply.needsExpirationAttention { return false }
            if !trimmed.isEmpty, !supply.matches(searchQuery: trimmed) { return false }
            return true
        }

        switch sort {
        case .recent:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        case .name:
            return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .quantityLow:
            return filtered.sorted { $0.quantity < $1.quantity }
        case .priceHigh:
            return filtered.sorted { $0.unitPrice > $1.unitPrice }
        }
    }
}
