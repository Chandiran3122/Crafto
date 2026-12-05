import Foundation
import Combine

/// Single source of truth for CraftStock inventory data, stock movement logs, and Excel exports.
/// When bound to a verified `SessionManager`, all reads and writes are strictly scoped to `ownerUserId == currentUser.uid`.
@MainActor
final class SupplyStore: ObservableObject {
    @Published private(set) var supplies: [Supply] = []
    @Published private(set) var monthlyStats: [MonthlyStockStat] = MonthlyStockStat.emptyBaseline()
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
    private let notificationService: InventoryNotificationService?

    private var sessionCancellable: AnyCancellable?
    private var cloudListenerHandle: AnyObject?

    private static let activitiesFileName = "craftstock_activities.json"

    init(
        repository: SupplyRepository = FileSupplyRepository(),
        cloudSync: UserSupplySyncing? = nil,
        permissionService: PermissionService = PermissionService(),
        defaults: UserDefaults = .standard,
        isPreviewStore: Bool = false,
        notificationService: InventoryNotificationService? = nil
    ) {
        self.repository = repository
        self.cloudSync = cloudSync ?? (isPreviewStore ? nil : FirestoreSupplyRepository())
        self.permissionService = permissionService
        self.defaults = defaults
        self.isPreviewStore = isPreviewStore
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        self.notificationService = notificationService ?? ((isPreviewStore || isRunningTests) ? nil : InventoryNotificationService.shared)

        if isPreviewStore {
            loadFromRepository()
        } else {
            loadActivities()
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
            monthlyStats = MonthlyStockStat.emptyBaseline()
            startCloudSync(for: user.uid)
        case .loading:
            break
        case .unauthenticated, .emailVerificationRequired, .accountDisabled, .authenticated:
            stopCloudSync()
            activeUser = nil
            supplies = []
            monthlyStats = MonthlyStockStat.emptyBaseline()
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
                self.notificationService?.syncScheduledReminders(for: fetched)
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
        notificationService?.evaluateNewSupply(scopedSupply)
        notificationService?.syncScheduledReminders(for: supplies)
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
        notificationService?.evaluateStockTransition(previous: existing, updated: updated)
        notificationService?.syncScheduledReminders(for: supplies)
    }

    func adjustStock(for id: UUID, delta: Int) {
        guard delta != 0, let index = supplies.firstIndex(where: { $0.id == id }) else { return }
        let previous = supplies[index]
        var updated = previous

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
        notificationService?.evaluateStockTransition(previous: previous, updated: updated)
        notificationService?.syncScheduledReminders(for: supplies)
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
        notificationService?.syncScheduledReminders(for: supplies)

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
        notificationService?.syncScheduledReminders(for: supplies)
    }

    // MARK: - Excel Exports

    var excelExportDocument: InventoryExcelDocument {
        InventoryExcelDocument(supplies: supplies)
    }

    func inventoryExcelData() -> Data {
        ExcelExportService.buildWorkbookData(supplies: supplies)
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

#if DEBUG
extension SupplyStore {
    /// Pre-filled in-memory store for previews and unit tests.
    static var preview: SupplyStore {
        SupplyStore(
            repository: InMemorySupplyRepository(supplies: SampleData.supplies),
            defaults: UserDefaults(suiteName: "preview") ?? .standard,
            isPreviewStore: true
        )
    }
}
#endif
