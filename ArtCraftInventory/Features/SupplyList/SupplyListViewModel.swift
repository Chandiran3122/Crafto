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

    enum ViewMode: String, CaseIterable, Identifiable {
        case list = "All Items"
        case byLocation = "By Location"

        var id: String { rawValue }
    }

    struct LocationGroup: Identifiable {
        let locationName: String
        let supplies: [Supply]

        var id: String { locationName }

        var totalUnits: Int {
            supplies.reduce(0) { $0 + $1.quantity }
        }

        var attentionCount: Int {
            supplies.filter { $0.stockStatus != .inStock }.count
        }
    }

    @Published var searchText = ""
    @Published var categoryFilter: SupplyCategory?
    @Published var statusFilter: StockStatus?
    @Published var expiringSoonOnly = false
    @Published var sortOption: SortOption = .recent
    @Published var viewMode: ViewMode = .list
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

    var locationGroups: [LocationGroup] {
        let grouped = Dictionary(grouping: filteredSupplies) { supply -> String in
            let trimmed = supply.storageLocation.trimmed
            return trimmed.isEmpty ? "Unassigned Location" : trimmed
        }
        return grouped
            .map { LocationGroup(locationName: $0.key, supplies: $0.value) }
            .sorted { lhs, rhs in
                if lhs.locationName == "Unassigned Location" { return false }
                if rhs.locationName == "Unassigned Location" { return true }
                return lhs.locationName.localizedCaseInsensitiveCompare(rhs.locationName) == .orderedAscending
            }
    }

    var knownStorageLocations: [String] {
        let defaults = ["Drawer A2", "Shelf A1", "Shelf B1", "Bin D1", "Rack 2", "Cabinet C3"]
        let existing = store.supplies.map(\.storageLocation.trimmed).filter { !$0.isEmpty }
        return Array(Set(defaults + existing)).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    func moveSupply(_ supply: Supply, toLocation newLocation: String) {
        let cleaned = newLocation.trimmed
        guard !cleaned.isEmpty, cleaned != supply.storageLocation.trimmed else { return }
        var updated = supply
        updated.storageLocation = cleaned
        store.update(updated)
    }

    func clearFilters() {
        searchText = ""
        categoryFilter = nil
        statusFilter = nil
        expiringSoonOnly = false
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
