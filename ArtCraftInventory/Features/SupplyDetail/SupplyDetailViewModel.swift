import Foundation
import Combine

@MainActor
final class SupplyDetailViewModel: ObservableObject {
    /// `nil` once the supply has been deleted.
    @Published private(set) var supply: Supply?

    private let store: SupplyStore
    private let supplyID: UUID
    private var cancellables = Set<AnyCancellable>()

    init(store: SupplyStore, supplyID: UUID) {
        self.store = store
        self.supplyID = supplyID
        store.$supplies
            .map { supplies in supplies.first { $0.id == supplyID } }
            .sink { [weak self] in self?.supply = $0 }
            .store(in: &cancellables)
    }

    func updateStatus(_ status: StockStatus) {
        guard var current = supply, current.stockStatus != status else { return }
        current.stockStatus = status
        store.update(current)
    }

    func delete() {
        store.delete(id: supplyID)
    }
}
