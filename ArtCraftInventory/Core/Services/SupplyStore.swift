import Foundation
import Combine

/// Single source of truth for CraftStock inventory data, stock movement logs, and Excel exports.
/// When bound to a verified `SessionManager`, all reads and writes are strictly scoped to `ownerUserId == currentUser.uid`.
@MainActor
final class SupplyStore: ObservableObject {
    @Published private(set) var supplies: [Supply] = [] {
        didSet {
            syncPlatformIntegrations()
        }
    }
    @Published private(set) var projectKits: [ProjectKit] = []
    @Published private(set) var colorRecipes: [ColorRecipe] = []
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
    private let isRunningTests: Bool
    private var hasLoadedCurrentSessionSupplies = false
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
        let runningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        self.isRunningTests = runningTests
        self.notificationService = notificationService ?? ((isPreviewStore || runningTests) ? nil : InventoryNotificationService.shared)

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
            hasLoadedCurrentSessionSupplies = (cloudSync == nil)
            supplies = []
            monthlyStats = MonthlyStockStat.emptyBaseline()
            loadStudioWorkflows(forOwnerUID: user.uid)
            startCloudSync(for: user.uid)
        case .loading:
            break
        case .unauthenticated, .emailVerificationRequired, .accountDisabled, .authenticated:
            stopCloudSync()
            hasLoadedCurrentSessionSupplies = false
            activeUser = nil
            supplies = []
            projectKits = []
            colorRecipes = []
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
                self.hasLoadedCurrentSessionSupplies = true
                let deduplicated = Self.deduplicateSupplies(fetched)
                self.supplies = deduplicated
                self.notificationService?.syncScheduledReminders(for: deduplicated)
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

    private func syncPlatformIntegrations() {
        guard !isPreviewStore, !isRunningTests else { return }
        let signedIn = activeUser != nil
        if signedIn && !hasLoadedCurrentSessionSupplies {
            return
        }
        let currentSupplies = supplies
        let snapshot = StudioQuickSnapshotService.makeSnapshot(supplies: currentSupplies, isSignedIn: signedIn)
        StudioQuickSnapshotService.save(snapshot)
        Task {
            await SupplySpotlightIndexer.syncIndex(for: currentSupplies, isSignedIn: signedIn)
        }
    }

    // MARK: - CRUD Operations

    func supply(withID id: UUID) -> Supply? {
        supplies.first { $0.id == id }
    }

    /// Finds an owner-scoped supply matching a scanned QR payload, barcode, or SKU code.
    func findSupply(matchingScannedCode code: String) -> Supply? {
        SupplyCodeService.findSupply(forScannedCode: code, in: supplies)
    }

    /// Returns an existing supply that canonically matches `candidate` (excluding `excludingID` during edits).
    func findDuplicateSupply(for candidate: Supply, excludingID: UUID? = nil) -> Supply? {
        supplies.first { existing in
            if let excludingID, existing.id == excludingID { return false }
            return CSVImportService.isDuplicate(candidate, of: existing)
        }
    }

    /// Filters a supply list down to unique products (preserving the newest entry when duplicates exist).
    static func deduplicateSupplies(_ items: [Supply]) -> [Supply] {
        let sortedNewestFirst = items.sorted { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.quantity > rhs.quantity
        }
        var unique: [Supply] = []
        var seenIDs: Set<UUID> = []
        for item in sortedNewestFirst {
            guard !seenIDs.contains(item.id) else { continue }
            guard !unique.contains(where: { CSVImportService.isDuplicate(item, of: $0) }) else { continue }
            seenIDs.insert(item.id)
            unique.append(item)
        }
        return unique
    }

    @discardableResult
    func add(_ supply: Supply) -> Bool {
        var scopedSupply = supply
        if let activeUser {
            guard activeUser.isActive else {
                errorMessage = PermissionError.accountInactive.localizedDescription
                return false
            }
            if scopedSupply.ownerUserId.isEmpty {
                scopedSupply.ownerUserId = activeUser.uid
            }
            guard permissionService.canCreateSupply(ownerUserId: scopedSupply.ownerUserId, user: activeUser) else {
                errorMessage = PermissionError.ownershipRequired.localizedDescription
                return false
            }
        }

        if let existing = findDuplicateSupply(for: scopedSupply) {
            errorMessage = "'\(existing.name)' already exists in your inventory."
            return false
        }

        scopedSupply.stockStatus = Supply.resolvedStatus(
            quantity: scopedSupply.quantity,
            minimumStock: scopedSupply.minimumStock
        )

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
        return true
    }

    struct BatchImportResult: Equatable {
        let importedCount: Int
        let duplicateCount: Int
    }

    /// Bulk-imports parsed supplies (e.g. from CSV onboarding) while enforcing owner scoping and skipping duplicates.
    @discardableResult
    func importSupplies(_ imported: [Supply]) -> Int {
        importSuppliesWithReport(imported).importedCount
    }

    /// Bulk-imports parsed supplies while skipping items that duplicate existing inventory or earlier rows in the batch.
    @discardableResult
    func importSuppliesWithReport(_ imported: [Supply]) -> BatchImportResult {
        guard !imported.isEmpty else {
            return BatchImportResult(importedCount: 0, duplicateCount: 0)
        }

        if let activeUser {
            guard activeUser.isActive else {
                errorMessage = PermissionError.accountInactive.localizedDescription
                return BatchImportResult(importedCount: 0, duplicateCount: 0)
            }
        }

        var accepted: [Supply] = []
        var knownSupplies = supplies
        var totalUnitsAdded = 0
        var duplicateCount = 0

        for item in imported {
            var scopedSupply = item
            if let activeUser {
                if scopedSupply.ownerUserId.isEmpty {
                    scopedSupply.ownerUserId = activeUser.uid
                }
                guard permissionService.canCreateSupply(ownerUserId: scopedSupply.ownerUserId, user: activeUser) else {
                    errorMessage = PermissionError.ownershipRequired.localizedDescription
                    continue
                }
            }

            if knownSupplies.contains(where: { CSVImportService.isDuplicate(scopedSupply, of: $0) }) {
                duplicateCount += 1
                continue
            }

            knownSupplies.append(scopedSupply)
            accepted.append(scopedSupply)
            totalUnitsAdded += scopedSupply.quantity
        }

        guard !accepted.isEmpty else {
            return BatchImportResult(importedCount: 0, duplicateCount: duplicateCount)
        }

        supplies.insert(contentsOf: accepted.reversed(), at: 0)
        if totalUnitsAdded > 0, let lastIndex = monthlyStats.indices.last {
            monthlyStats[lastIndex].stockIn += totalUnitsAdded
        }

        let summaryName = accepted.count == 1 ? accepted[0].name : "\(accepted.count) CSV Supplies"
        recordActivity(
            supplyName: summaryName,
            kind: .added,
            delta: totalUnitsAdded,
            resultingQuantity: supplies.reduce(0) { $0 + $1.quantity }
        )

        if let cloudSync, activeUser != nil {
            let batch = accepted
            Task {
                do {
                    for supply in batch {
                        try await cloudSync.upsert(supply)
                    }
                } catch {
                    self.errorMessage = error.localizedDescription
                }
            }
        } else {
            persistLocal()
        }

        notificationService?.syncScheduledReminders(for: supplies)
        return BatchImportResult(importedCount: accepted.count, duplicateCount: duplicateCount)
    }

    @discardableResult
    func update(_ supply: Supply) -> Bool {
        guard let updated = applyLocalUpdate(supply) else { return false }
        persistSupply(updated)
        return true
    }

    @discardableResult
    func updateAndSync(_ supply: Supply) async -> Bool {
        guard let index = supplies.firstIndex(where: { $0.id == supply.id }) else { return false }
        let previous = supplies[index]
        guard let updated = applyLocalUpdate(supply) else { return false }

        if let cloudSync, activeUser != nil {
            do {
                try await cloudSync.upsert(updated)
                errorMessage = nil
                return true
            } catch {
                if let currentIndex = supplies.firstIndex(where: { $0.id == supply.id }) {
                    supplies[currentIndex] = previous
                }
                errorMessage = error.localizedDescription
                return false
            }
        } else {
            errorMessage = nil
            persistLocal()
            return errorMessage == nil
        }
    }

    private func applyLocalUpdate(_ supply: Supply) -> Supply? {
        guard let index = supplies.firstIndex(where: { $0.id == supply.id }) else { return nil }
        let existing = supplies[index]

        if let activeUser {
            do {
                try permissionService.requireSupplyWriteAccess(existing, user: activeUser)
            } catch {
                errorMessage = error.localizedDescription
                return nil
            }
        }

        if let colliding = findDuplicateSupply(for: supply, excludingID: supply.id) {
            errorMessage = "Another product matching '\(colliding.name)' already exists."
            return nil
        }

        var updated = supply
        updated.stockStatus = Supply.resolvedStatus(
            quantity: updated.quantity,
            minimumStock: updated.minimumStock
        )
        if updated.ownerUserId.isEmpty {
            updated.ownerUserId = existing.ownerUserId.isEmpty ? (activeOwnerUserId ?? "") : existing.ownerUserId
        }
        updated.updatedAt = Date()
        supplies[index] = updated
        notificationService?.evaluateStockTransition(previous: existing, updated: updated)
        notificationService?.syncScheduledReminders(for: supplies)
        return updated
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

    // MARK: - Batch Physical Stock Audit

    /// Applies physical shelf count results in a single batch and returns how many supplies changed.
    @discardableResult
    func applyStockAudit(_ countedQuantities: [UUID: Int]) -> Int {
        var adjustedCount = 0
        for (supplyID, rawCount) in countedQuantities {
            guard let existing = supply(withID: supplyID) else { continue }
            let targetQty = max(0, rawCount)
            let delta = targetQty - existing.quantity
            guard delta != 0 else { continue }
            adjustStock(for: supplyID, delta: delta)
            adjustedCount += 1
        }
        return adjustedCount
    }

    // MARK: - Project Kits & Recipe Deduction

    func addProjectKit(_ kit: ProjectKit) {
        if let activeUser, !activeUser.isActive {
            errorMessage = PermissionError.accountInactive.localizedDescription
            return
        }
        var scoped = kit
        if scoped.ownerUserId.isEmpty {
            scoped.ownerUserId = activeOwnerUserId ?? ""
        }
        projectKits.insert(scoped, at: 0)
        persistProjectKits()
    }

    func updateProjectKit(_ kit: ProjectKit) {
        guard let index = projectKits.firstIndex(where: { $0.id == kit.id }) else { return }
        var updated = kit
        if updated.ownerUserId.isEmpty {
            updated.ownerUserId = projectKits[index].ownerUserId.isEmpty ? (activeOwnerUserId ?? "") : projectKits[index].ownerUserId
        }
        updated.updatedAt = Date()
        projectKits[index] = updated
        persistProjectKits()
    }

    func deleteProjectKit(id: UUID) {
        projectKits.removeAll { $0.id == id }
        persistProjectKits()
    }

    /// Deducts all required recipe materials for `count` crafted kits and updates `timesCrafted`.
    @discardableResult
    func craftProjectKit(id: UUID, count: Int = 1) -> Bool {
        guard count > 0, let index = projectKits.firstIndex(where: { $0.id == id }) else { return false }
        if let activeUser, !activeUser.isActive {
            errorMessage = PermissionError.accountInactive.localizedDescription
            return false
        }

        let kit = projectKits[index]
        guard !kit.ingredients.isEmpty else {
            errorMessage = "Add at least one supply ingredient to \(kit.name) before crafting."
            return false
        }
        guard kit.canCraft(count: count, using: supplies) else {
            let missing = kit.missingIngredients(using: supplies, forKitCount: count)
                .map { "\($0.ingredient.supplyNameSnapshot) (need \($0.shortage) more)" }
                .joined(separator: ", ")
            errorMessage = "Insufficient stock for \(kit.name): \(missing)."
            return false
        }

        for ingredient in kit.ingredients {
            let deduction = max(1, ingredient.quantityRequired) * count
            adjustStock(for: ingredient.supplyID, delta: -deduction)
        }

        var updatedKit = projectKits[index]
        updatedKit.timesCrafted += count
        updatedKit.updatedAt = Date()
        projectKits[index] = updatedKit
        persistProjectKits()
        return true
    }

    // MARK: - Paint Mixing & Color Palette Recipes

    func addColorRecipe(_ recipe: ColorRecipe) {
        if let activeUser, !activeUser.isActive {
            errorMessage = PermissionError.accountInactive.localizedDescription
            return
        }
        var scoped = recipe
        if scoped.ownerUserId.isEmpty {
            scoped.ownerUserId = activeOwnerUserId ?? ""
        }
        colorRecipes.insert(scoped, at: 0)
        persistColorRecipes()
    }

    func updateColorRecipe(_ recipe: ColorRecipe) {
        guard let index = colorRecipes.firstIndex(where: { $0.id == recipe.id }) else { return }
        var updated = recipe
        if updated.ownerUserId.isEmpty {
            updated.ownerUserId = colorRecipes[index].ownerUserId.isEmpty ? (activeOwnerUserId ?? "") : colorRecipes[index].ownerUserId
        }
        updated.updatedAt = Date()
        colorRecipes[index] = updated
        persistColorRecipes()
    }

    func deleteColorRecipe(id: UUID) {
        colorRecipes.removeAll { $0.id == id }
        persistColorRecipes()
    }

    // MARK: - Excel & Restock Exports

    var excelExportDocument: InventoryExcelDocument {
        InventoryExcelDocument(supplies: supplies)
    }

    var restockSupplies: [Supply] {
        ExcelExportService.restockNeededSupplies(from: supplies)
    }

    func inventoryExcelData() -> Data {
        ExcelExportService.buildWorkbookData(supplies: supplies)
    }

    func restockExcelData() -> Data {
        ExcelExportService.buildRestockWorkbookData(supplies: supplies)
    }

    func restockSummaryText() -> String {
        let lowItems = restockSupplies

        guard !lowItems.isEmpty else {
            return "Crafto Restock Report: All products are currently above minimum stock."
        }

        var lines = ["Crafto Restock Order List:"]
        for item in lowItems {
            let suggestedOrder = item.suggestedReorderQuantity
            var line = "• \(item.name) (\(item.category.rawValue)) — \(item.quantity) left (Min \(item.minimumStock)) → Order +\(suggestedOrder)"
            if !item.supplierName.trimmed.isEmpty {
                line += " [\(item.supplierName.trimmed)]"
            }
            if let url = item.resolvedReorderURL {
                line += " — \(url.absoluteString)"
            }
            lines.append(line)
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
            supplies = Self.deduplicateSupplies(try repository.load())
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

    // MARK: - Studio Workflow Persistence (Project Kits & Color Recipes)

    private func studioFileURL(prefix: String, ownerUID: String) -> URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let sanitizedUID = ownerUID.isEmpty ? "local" : ownerUID.replacingOccurrences(of: "/", with: "_")
        return dir.appendingPathComponent("\(prefix)_\(sanitizedUID).json")
    }

    private func loadStudioWorkflows(forOwnerUID uid: String) {
        guard !isPreviewStore else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let kitsURL = studioFileURL(prefix: "craftstock_kits", ownerUID: uid),
           let data = try? Data(contentsOf: kitsURL),
           let decoded = try? decoder.decode([ProjectKit].self, from: data) {
            projectKits = decoded
        } else {
            projectKits = []
        }

        if let recipesURL = studioFileURL(prefix: "craftstock_palettes", ownerUID: uid),
           let data = try? Data(contentsOf: recipesURL),
           let decoded = try? decoder.decode([ColorRecipe].self, from: data) {
            colorRecipes = decoded
        } else {
            colorRecipes = []
        }
    }

    private func persistProjectKits() {
        guard !isPreviewStore,
              let url = studioFileURL(prefix: "craftstock_kits", ownerUID: activeOwnerUserId ?? "local") else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(projectKits) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    private func persistColorRecipes() {
        guard !isPreviewStore,
              let url = studioFileURL(prefix: "craftstock_palettes", ownerUID: activeOwnerUserId ?? "local") else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(colorRecipes) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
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
