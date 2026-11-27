import Foundation
import Combine

/// Single source of truth for CraftStock inventory data, stock movement logs, and CSV exports.
/// When bound to a verified `SessionManager`, all reads and writes are strictly scoped to `ownerUserId == currentUser.uid`.
@MainActor
final class SupplyStore: ObservableObject {
    @Published private(set) var supplies: [Supply] = []
    @Published private(set) var monthlyStats: [MonthlyStockStat] = MonthlyStockSample.baseline
    @Published private(set) var activities: [StockActivity] = []
    @Published private(set) var isSyncing = false
    @Published var errorMessage: String?

    private(set) var activeUser: AppUser?
    var activeOwnerUserId: String? { activeUser?.uid }

    private let repository: SupplyRepository
    private let cloudSync: UserSupplySyncing?
    private let permissionService: PermissionService
    private let defaults: UserDefaults
    private let isPreviewStore: Bool

    private var sessionCancellable: AnyCancellable?
    private var cloudListenerHandle: AnyObject?

    private static let seededKey = "hasSeededCraftStockSupplies"
    private static let activitiesFileName = "craftstock_activities.json"

    init(
        repository: SupplyRepository = FileSupplyRepository(),
        cloudSync: UserSupplySyncing? = nil,
        permissionService: PermissionService = PermissionService(),
        defaults: UserDefaults = .standard,
        seedSampleData: Bool = false,
        isPreviewStore: Bool = false
    ) {
        self.repository = repository
        self.cloudSync = cloudSync ?? (isPreviewStore ? nil : FirestoreSupplyRepository())
        self.permissionService = permissionService
        self.defaults = defaults
        self.isPreviewStore = isPreviewStore

        if isPreviewStore {
            loadFromRepository()
        } else {
            loadActivities()
            if seedSampleData {
                loadFromRepository()
                if supplies.isEmpty && !defaults.bool(forKey: Self.seededKey) {
                    supplies = SampleData.supplies
                    defaults.set(true, forKey: Self.seededKey)
                    persistLocal()
                }
            }
        }
    }

    deinit {
        let sync = cloudSync
        let handle = cloudListenerHandle
        Task { @MainActor in
            sync?.stopObserving(handle)
        }
    }

    // MARK: - Session Binding (Owner Isolation)

    func bind(to sessionManager: SessionManager) {
        sessionCancellable = sessionManager.$authState
            .sink { [weak self] state in
                self?.handleAuthStateChange(state)
            }
        handleAuthStateChange(sessionManager.authState)
    }

    func handleAuthStateChange(_ state: AuthenticationState) {
        switch state {
        case .authenticated(let user) where user.isActive:
            if activeUser?.uid == user.uid {
                activeUser = user
                return
            }
            activeUser = user
            supplies = []
            startCloudSync(for: user.uid)
        case .loading:
            break
        case .unauthenticated, .emailVerificationRequired, .accountDisabled, .authenticated:
            stopCloudSync()
            activeUser = nil
            supplies = []
        }
    }

    private func startCloudSync(for uid: String) {
        stopCloudSync()
        guard let cloudSync else { return }
        isSyncing = true
        cloudListenerHandle = cloudSync.observeSupplies(forOwnerUID: uid) { [weak self] result in
            guard let self else { return }
            self.isSyncing = false
            switch result {
            case .success(let fetched):
                self.supplies = fetched
            case .failure(let error):
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func stopCloudSync() {
        cloudSync?.stopObserving(cloudListenerHandle)
        cloudListenerHandle = nil
        isSyncing = false
    }

    // MARK: - CRUD Operations

    func supply(withID id: UUID) -> Supply? {
        supplies.first { $0.id == id }
    }

    /// Finds an owner-scoped supply matching a scanned QR payload, barcode, or SKU code.
    func findSupply(matchingScannedCode code: String) -> Supply? {
        SupplyCodeService.findSupply(forScannedCode: code, in: supplies)
    }

    func add(_ supply: Supply) {
        var scopedSupply = supply
        if let activeUser {
            guard activeUser.isActive else {
                errorMessage = PermissionError.accountInactive.localizedDescription
                return
            }
            if scopedSupply.ownerUserId.isEmpty {
                scopedSupply.ownerUserId = activeUser.uid
            }
            guard permissionService.canCreateSupply(ownerUserId: scopedSupply.ownerUserId, user: activeUser) else {
                errorMessage = PermissionError.ownershipRequired.localizedDescription
                return
            }
        }

        supplies.insert(scopedSupply, at: 0)
        if scopedSupply.quantity > 0, let lastIndex = monthlyStats.indices.last {
            monthlyStats[lastIndex].stockIn += scopedSupply.quantity
        }
        recordActivity(
            supplyName: scopedSupply.name,
            kind: .added,
            delta: scopedSupply.quantity,
            resultingQuantity: scopedSupply.quantity
        )
        persistSupply(scopedSupply)
    }

    func update(_ supply: Supply) {
        guard let index = supplies.firstIndex(where: { $0.id == supply.id }) else { return }
        let existing = supplies[index]

        if let activeUser {
            do {
                try permissionService.requireSupplyWriteAccess(existing, user: activeUser)
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }

        var updated = supply
        if updated.ownerUserId.isEmpty {
            updated.ownerUserId = existing.ownerUserId.isEmpty ? (activeOwnerUserId ?? "") : existing.ownerUserId
        }
        updated.updatedAt = Date()
        supplies[index] = updated
        persistSupply(updated)
    }

    func adjustStock(for id: UUID, delta: Int) {
        guard delta != 0, let index = supplies.firstIndex(where: { $0.id == id }) else { return }
        var updated = supplies[index]

        if let activeUser {
            do {
                try permissionService.requireSupplyWriteAccess(updated, user: activeUser)
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }

        let newQuantity = max(0, updated.quantity + delta)
        let actualDelta = newQuantity - updated.quantity
        guard actualDelta != 0 else { return }

        updated.quantity = newQuantity
        updated.stockStatus = Supply.resolvedStatus(quantity: newQuantity, minimumStock: updated.minimumStock)
        if actualDelta > 0 {
            updated.stockInTotal += actualDelta
            if let lastIndex = monthlyStats.indices.last {
                monthlyStats[lastIndex].stockIn += actualDelta
            }
            recordActivity(
                supplyName: updated.name,
                kind: .stockIn,
                delta: actualDelta,
                resultingQuantity: newQuantity
            )
        } else {
            updated.stockOutTotal += abs(actualDelta)
            if let lastIndex = monthlyStats.indices.last {
                monthlyStats[lastIndex].stockOut += abs(actualDelta)
            }
            recordActivity(
                supplyName: updated.name,
                kind: .stockOut,
                delta: actualDelta,
                resultingQuantity: newQuantity
            )
        }
        updated.updatedAt = Date()
        supplies[index] = updated
        persistSupply(updated)
    }

    func delete(id: UUID) {
        guard let existing = supplies.first(where: { $0.id == id }) else { return }

        if let activeUser {
            do {
                try permissionService.requireSupplyWriteAccess(existing, user: activeUser)
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }

        recordActivity(
            supplyName: existing.name,
            kind: .removed,
            delta: existing.quantity,
            resultingQuantity: 0
        )
        supplies.removeAll { $0.id == id }

        if let cloudSync, activeUser != nil {
            Task {
                do {
                    try await cloudSync.delete(supplyID: id)
                } catch {
                    self.errorMessage = error.localizedDescription
                }
            }
        } else {
            persistLocal()
        }
    }

    func clearActivities() {
        activities.removeAll()
        persistActivities()
    }

    func resetToSampleCatalog() {
        let ownerId = activeOwnerUserId ?? ""
        let seeded = SampleData.supplies.map { item -> Supply in
            var copy = item
            copy.ownerUserId = ownerId
            return copy
        }
        supplies = seeded
        monthlyStats = MonthlyStockSample.baseline
        activities.removeAll()
        defaults.set(true, forKey: Self.seededKey)
        if let cloudSync, !ownerId.isEmpty {
            Task {
                for item in seeded {
                    try? await cloudSync.upsert(item)
                }
            }
        } else {
            persistLocal()
        }
        persistActivities()
    }

    // MARK: - CSV Exports

    func inventoryCSV() -> String {
        var lines = ["Name,Category,SKU,Barcode,Quantity,Min Stock,Unit Price,Total Value,Status,Storage Location"]
        for item in supplies {
            let row = [
                csvEscape(item.name),
                csvEscape(item.category.rawValue),
                csvEscape(item.colorCode),
                csvEscape(item.barcode),
                "\(item.quantity)",
                "\(item.minimumStock)",
                String(format: "%.2f", item.unitPrice),
                String(format: "%.2f", item.totalValue),
                csvEscape(item.stockStatus.rawValue),
                csvEscape(item.storageLocation)
            ].joined(separator: ",")
            lines.append(row)
        }
        return lines.joined(separator: "\n")
    }

    func restockSummaryText() -> String {
        let lowItems = supplies
            .filter { $0.quantity <= $0.minimumStock }
            .sorted { $0.quantity < $1.quantity }

        guard !lowItems.isEmpty else {
            return "CraftStock Restock Report: All products are currently above minimum stock."
        }

        var lines = ["CraftStock Restock Order List:"]
        for item in lowItems {
            let suggestedOrder = max(1, item.minimumStock * 2 - item.quantity)
            lines.append("• \(item.name) (\(item.category.rawValue)) — \(item.quantity) left (Min \(item.minimumStock)) → Order +\(suggestedOrder)")
        }
        return lines.joined(separator: "\n")
    }

    private func csvEscape(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    // MARK: - Activity Persistence

    private func recordActivity(
        supplyName: String,
        kind: StockActivityKind,
        delta: Int,
        resultingQuantity: Int
    ) {
        let entry = StockActivity(
            supplyName: supplyName,
            kind: kind,
            delta: delta,
            resultingQuantity: resultingQuantity
        )
        activities.insert(entry, at: 0)
        if activities.count > 40 {
            activities = Array(activities.prefix(40))
        }
        persistActivities()
    }

    private var activitiesURL: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return dir.appendingPathComponent(Self.activitiesFileName)
    }

    private func loadActivities() {
        guard let url = activitiesURL,
              let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([StockActivity].self, from: data) {
            activities = decoded
        }
    }

    private func persistActivities() {
        guard !isPreviewStore, let url = activitiesURL else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(activities) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    // MARK: - Persistence

    private func persistSupply(_ supply: Supply) {
        if let cloudSync, activeUser != nil {
            Task {
                do {
                    try await cloudSync.upsert(supply)
                } catch {
                    self.errorMessage = error.localizedDescription
                }
            }
        } else {
            persistLocal()
        }
    }

    private func loadFromRepository() {
        do {
            supplies = try repository.load()
        } catch {
            supplies = []
            errorMessage = "Your saved supplies could not be loaded."
        }
    }

    private func persistLocal() {
        do {
            try repository.save(supplies)
        } catch {
            errorMessage = "Your changes could not be saved. Please try again."
        }
    }
}

extension SupplyStore {
    /// Pre-filled in-memory store for previews.
    static var preview: SupplyStore {
        SupplyStore(
            repository: InMemorySupplyRepository(supplies: SampleData.supplies),
            defaults: UserDefaults(suiteName: "preview") ?? .standard,
            seedSampleData: false,
            isPreviewStore: true
        )
    }
}
