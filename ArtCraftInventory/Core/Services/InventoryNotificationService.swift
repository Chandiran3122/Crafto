import Combine
import Foundation
import UserNotifications

enum RestockDigestFrequency: String, CaseIterable, Identifiable, Codable {
    case off = "Off"
    case daily = "Daily"
    case weekly = "Weekly"

    var id: String { rawValue }
}

/// Abstraction over `UNUserNotificationCenter` so reminder scheduling is unit-testable.
protocol NotificationCenterScheduling: AnyObject {
    func currentAuthorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
    func pendingNotificationIdentifiers() async -> [String]
}

final class SystemNotificationCenterAdapter: NotificationCenterScheduling {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func currentAuthorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        try await center.requestAuthorization(options: options)
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func pendingNotificationIdentifiers() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }
}

/// Manages local low-stock alerts, morning restock digests, and expiration reminders via `UNUserNotificationCenter`.
@MainActor
final class InventoryNotificationService: NSObject, ObservableObject {
    static let shared = InventoryNotificationService()

    enum IdentifierPrefix {
        static let lowStock = "craftstock.lowstock."
        static let digest = "craftstock.digest.morning"
        static let expiration = "craftstock.expiry."
        static let test = "craftstock.test.reminder"
    }

    private enum Keys {
        static let lowStockAlertsEnabled = "craftstock.notifications.lowStockEnabled"
        static let expirationAlertsEnabled = "craftstock.notifications.expirationEnabled"
        static let digestFrequency = "craftstock.notifications.digestFrequency"
        static let digestHour = "craftstock.notifications.digestHour"
        static let digestMinute = "craftstock.notifications.digestMinute"
    }

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    @Published var lowStockAlertsEnabled: Bool {
        didSet {
            defaults.set(lowStockAlertsEnabled, forKey: Keys.lowStockAlertsEnabled)
            if !lowStockAlertsEnabled {
                Task { await clearPendingRequests(withPrefix: IdentifierPrefix.lowStock) }
            }
        }
    }

    @Published var expirationAlertsEnabled: Bool {
        didSet {
            defaults.set(expirationAlertsEnabled, forKey: Keys.expirationAlertsEnabled)
            syncLastKnownSupplies()
        }
    }

    @Published var restockDigestFrequency: RestockDigestFrequency {
        didSet {
            defaults.set(restockDigestFrequency.rawValue, forKey: Keys.digestFrequency)
            syncLastKnownSupplies()
        }
    }

    @Published var digestHour: Int {
        didSet {
            let clamped = min(max(digestHour, 0), 23)
            if digestHour != clamped {
                digestHour = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.digestHour)
            syncLastKnownSupplies()
        }
    }

    @Published var digestMinute: Int {
        didSet {
            let clamped = min(max(digestMinute, 0), 59)
            if digestMinute != clamped {
                digestMinute = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.digestMinute)
            syncLastKnownSupplies()
        }
    }

    var digestTimeDate: Date {
        get {
            var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
            components.hour = digestHour
            components.minute = digestMinute
            return Calendar.current.date(from: components) ?? Date()
        }
        set {
            let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            digestHour = comps.hour ?? 9
            digestMinute = comps.minute ?? 0
        }
    }

    private let scheduler: NotificationCenterScheduling
    private let defaults: UserDefaults
    private var lastSyncedSupplies: [Supply] = []
    private var syncTask: Task<Void, Never>?

    init(
        scheduler: NotificationCenterScheduling = SystemNotificationCenterAdapter(),
        defaults: UserDefaults = .standard,
        registerAsDelegate: Bool = true
    ) {
        self.scheduler = scheduler
        self.defaults = defaults

        if defaults.object(forKey: Keys.lowStockAlertsEnabled) != nil {
            self.lowStockAlertsEnabled = defaults.bool(forKey: Keys.lowStockAlertsEnabled)
        } else {
            self.lowStockAlertsEnabled = true
        }

        if defaults.object(forKey: Keys.expirationAlertsEnabled) != nil {
            self.expirationAlertsEnabled = defaults.bool(forKey: Keys.expirationAlertsEnabled)
        } else {
            self.expirationAlertsEnabled = true
        }

        if let rawFreq = defaults.string(forKey: Keys.digestFrequency),
           let freq = RestockDigestFrequency(rawValue: rawFreq) {
            self.restockDigestFrequency = freq
        } else {
            self.restockDigestFrequency = .daily
        }

        self.digestHour = defaults.object(forKey: Keys.digestHour) != nil
            ? defaults.integer(forKey: Keys.digestHour)
            : 9
        self.digestMinute = defaults.object(forKey: Keys.digestMinute) != nil
            ? defaults.integer(forKey: Keys.digestMinute)
            : 0

        super.init()

        if registerAsDelegate {
            UNUserNotificationCenter.current().delegate = self
        }
    }

    func refreshAuthorizationStatus() async {
        authorizationStatus = await scheduler.currentAuthorizationStatus()
    }

    @discardableResult
    func requestPermissionIfNeeded() async -> Bool {
        let current = await scheduler.currentAuthorizationStatus()
        authorizationStatus = current

        switch current {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            do {
                let granted = try await scheduler.requestAuthorization(options: [.alert, .sound, .badge])
                authorizationStatus = await scheduler.currentAuthorizationStatus()
                if granted {
                    syncLastKnownSupplies()
                }
                return granted
            } catch {
                authorizationStatus = await scheduler.currentAuthorizationStatus()
                return false
            }
        @unknown default:
            return false
        }
    }

    // MARK: - Supply Event Evaluation

    func evaluateNewSupply(_ supply: Supply) {
        Task {
            if lowStockAlertsEnabled, supply.quantity <= supply.minimumStock {
                await scheduleLowStockNotification(for: supply)
            }
            if expirationAlertsEnabled,
               let status = supply.expirationStatus(),
               status.needsAttention {
                await scheduleImmediateExpirationAlert(for: supply, status: status)
            }
        }
    }

    func evaluateStockTransition(previous: Supply, updated: Supply) {
        Task {
            let droppedToThreshold = updated.quantity <= updated.minimumStock &&
                (previous.quantity > previous.minimumStock || updated.quantity < previous.quantity)
            if lowStockAlertsEnabled, droppedToThreshold {
                await scheduleLowStockNotification(for: updated)
            }

            if expirationAlertsEnabled,
               let updatedExpiry = updated.expirationDate,
               updatedExpiry != previous.expirationDate,
               let status = updated.expirationStatus(),
               status.needsAttention {
                await scheduleImmediateExpirationAlert(for: updated, status: status)
            }
        }
    }

    func syncScheduledReminders(for supplies: [Supply]) {
        lastSyncedSupplies = supplies
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            guard let self else { return }
            await self.performReminderSync(for: supplies)
        }
    }

    func performReminderSync(for supplies: [Supply]) async {
        lastSyncedSupplies = supplies
        let status = await scheduler.currentAuthorizationStatus()
        authorizationStatus = status

        let canSchedule = status == .authorized || status == .provisional || status == .ephemeral

        await clearPendingRequests(withPrefix: IdentifierPrefix.digest)
        await clearPendingRequests(withPrefix: IdentifierPrefix.expiration)

        guard canSchedule else { return }

        if restockDigestFrequency != .off {
            await scheduleDigestNotification(for: supplies)
        }

        if expirationAlertsEnabled {
            await scheduleExpirationNotifications(for: supplies)
        }
    }

    func sendTestNotification() async -> Bool {
        let granted = await requestPermissionIfNeeded()
        guard granted else { return false }

        let content = UNMutableNotificationContent()
        content.title = "CraftStock Alerts Active"
        content.body = "You will receive low-stock alerts, morning restock digests, and shelf-life reminders here."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let request = UNNotificationRequest(
            identifier: IdentifierPrefix.test,
            content: content,
            trigger: trigger
        )
        try? await scheduler.add(request)
        return true
    }

    // MARK: - Scheduling Helpers

    private func syncLastKnownSupplies() {
        syncScheduledReminders(for: lastSyncedSupplies)
    }

    private func ensureAuthorizedForScheduledAlert() async -> Bool {
        let status = await scheduler.currentAuthorizationStatus()
        authorizationStatus = status
        switch status {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return await requestPermissionIfNeeded()
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    private func scheduleLowStockNotification(for supply: Supply) async {
        guard await ensureAuthorizedForScheduledAlert() else { return }

        let content = UNMutableNotificationContent()
        if supply.quantity <= 0 {
            content.title = "Out of Stock Alert"
            content.body = "'\(supply.name)' is out of stock (0 left, minimum \(supply.minimumStock)). Time to restock."
        } else {
            content.title = "Low Stock Alert"
            content.body = "'\(supply.name)' is down to \(supply.quantity) left (minimum \(supply.minimumStock))."
        }
        content.sound = .default
        content.userInfo = ["supplyID": supply.supplyId]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "\(IdentifierPrefix.lowStock)\(supply.supplyId)",
            content: content,
            trigger: trigger
        )
        try? await scheduler.add(request)
    }

    private func scheduleImmediateExpirationAlert(for supply: Supply, status: ExpirationStatus) async {
        guard await ensureAuthorizedForScheduledAlert() else { return }

        let content = UNMutableNotificationContent()
        content.title = status.badgeTitle == "Expired" ? "Supply Expired" : "Supply Expiring Soon"
        content.body = "'\(supply.name)' — \(status.detailLabel)."
        content.sound = .default
        content.userInfo = ["supplyID": supply.supplyId]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let request = UNNotificationRequest(
            identifier: "\(IdentifierPrefix.expiration)immediate.\(supply.supplyId)",
            content: content,
            trigger: trigger
        )
        try? await scheduler.add(request)
    }

    private func scheduleDigestNotification(for supplies: [Supply]) async {
        let lowItems = supplies.filter { $0.quantity <= $0.minimumStock }
        let expiringItems = supplies.filter { $0.needsExpirationAttention }

        guard !lowItems.isEmpty || !expiringItems.isEmpty else { return }

        var parts: [String] = []
        if !lowItems.isEmpty {
            let sampleNames = lowItems.prefix(2).map(\.name).joined(separator: ", ")
            let suffix = lowItems.count > 2 ? " and \(lowItems.count - 2) more" : ""
            parts.append("\(lowItems.count) item(s) need restock (\(sampleNames)\(suffix))")
        }
        if !expiringItems.isEmpty {
            parts.append("\(expiringItems.count) item(s) expiring soon or expired")
        }

        let content = UNMutableNotificationContent()
        content.title = restockDigestFrequency == .weekly
            ? "Weekly Restock & Shelf-Life Digest"
            : "Morning Restock Digest"
        content.body = parts.joined(separator: " • ")
        content.sound = .default

        var dateComponents = DateComponents()
        dateComponents.hour = digestHour
        dateComponents.minute = digestMinute
        if restockDigestFrequency == .weekly {
            dateComponents.weekday = 2 // Monday morning
        }

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(
            identifier: IdentifierPrefix.digest,
            content: content,
            trigger: trigger
        )
        try? await scheduler.add(request)
    }

    private func scheduleExpirationNotifications(for supplies: [Supply], now: Date = Date()) async {
        let calendar = Calendar.current

        for supply in supplies {
            guard let expirationDate = supply.expirationDate else { continue }
            let expiryStart = calendar.startOfDay(for: expirationDate)

            // 7-day advance warning at morning reminder time
            if let sevenDaysBefore = calendar.date(byAdding: .day, value: -7, to: expiryStart),
               let warnTriggerDate = calendar.date(bySettingHour: digestHour, minute: digestMinute, second: 0, of: sevenDaysBefore),
               warnTriggerDate > now {
                let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: warnTriggerDate)
                let content = UNMutableNotificationContent()
                content.title = "Shelf-Life Reminder"
                content.body = "'\(supply.name)' expires in 7 days on \(expirationDate.englishFormatted(date: .abbreviated, time: .omitted))."
                content.sound = .default
                content.userInfo = ["supplyID": supply.supplyId]

                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let request = UNNotificationRequest(
                    identifier: "\(IdentifierPrefix.expiration)7d.\(supply.supplyId)",
                    content: content,
                    trigger: trigger
                )
                try? await scheduler.add(request)
            }

            // Day-of-expiration alert at morning reminder time
            if let expiryTriggerDate = calendar.date(bySettingHour: digestHour, minute: digestMinute, second: 0, of: expiryStart),
               expiryTriggerDate > now {
                let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: expiryTriggerDate)
                let content = UNMutableNotificationContent()
                content.title = "Expiration Alert"
                content.body = "'\(supply.name)' expires today. Check shelf life before your next project."
                content.sound = .default
                content.userInfo = ["supplyID": supply.supplyId]

                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let request = UNNotificationRequest(
                    identifier: "\(IdentifierPrefix.expiration)day.\(supply.supplyId)",
                    content: content,
                    trigger: trigger
                )
                try? await scheduler.add(request)
            }
        }
    }

    private func clearPendingRequests(withPrefix prefix: String) async {
        let ids = await scheduler.pendingNotificationIdentifiers().filter { $0.hasPrefix(prefix) }
        if !ids.isEmpty {
            scheduler.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }
}

extension InventoryNotificationService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
