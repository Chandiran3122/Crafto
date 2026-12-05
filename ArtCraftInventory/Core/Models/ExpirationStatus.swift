import Foundation
import SwiftUI

/// Represents shelf-life status for supplies that carry an optional `expirationDate`.
enum ExpirationStatus: Equatable {
    case expired(daysAgo: Int)
    case expiringSoon(daysRemaining: Int)
    case fresh(daysRemaining: Int)

    var badgeTitle: String {
        switch self {
        case .expired:
            return "Expired"
        case .expiringSoon:
            return "Expiring Soon"
        case .fresh:
            return "Fresh"
        }
    }

    var detailLabel: String {
        switch self {
        case .expired(let daysAgo):
            if daysAgo <= 0 {
                return "Expired today"
            }
            return daysAgo == 1 ? "Expired 1 day ago" : "Expired \(daysAgo) days ago"
        case .expiringSoon(let daysRemaining):
            if daysRemaining <= 0 {
                return "Expires today"
            }
            return daysRemaining == 1 ? "Expires in 1 day" : "Expires in \(daysRemaining) days"
        case .fresh(let daysRemaining):
            return daysRemaining == 1 ? "1 day remaining" : "\(daysRemaining) days remaining"
        }
    }

    var icon: String {
        switch self {
        case .expired:
            return "exclamationmark.octagon.fill"
        case .expiringSoon:
            return "clock.badge.exclamationmark.fill"
        case .fresh:
            return "checkmark.seal.fill"
        }
    }

    var tint: Color {
        switch self {
        case .expired:
            return .red
        case .expiringSoon:
            return .orange
        case .fresh:
            return .green
        }
    }

    var needsAttention: Bool {
        switch self {
        case .expired, .expiringSoon:
            return true
        case .fresh:
            return false
        }
    }
}

extension Supply {
    static let defaultExpirationWarningDays = 30

    func expirationStatus(
        relativeTo referenceDate: Date = Date(),
        soonThresholdDays: Int = Supply.defaultExpirationWarningDays,
        calendar: Calendar = .current
    ) -> ExpirationStatus? {
        guard let expirationDate else { return nil }
        let startOfToday = calendar.startOfDay(for: referenceDate)
        let startOfExpiry = calendar.startOfDay(for: expirationDate)
        let dayDiff = calendar.dateComponents([.day], from: startOfToday, to: startOfExpiry).day ?? 0

        if dayDiff < 0 {
            return .expired(daysAgo: abs(dayDiff))
        } else if dayDiff <= soonThresholdDays {
            return .expiringSoon(daysRemaining: dayDiff)
        } else {
            return .fresh(daysRemaining: dayDiff)
        }
    }

    var isExpired: Bool {
        if case .expired = expirationStatus() { return true }
        return false
    }

    var isExpiringSoon: Bool {
        if case .expiringSoon = expirationStatus() { return true }
        return false
    }

    var needsExpirationAttention: Bool {
        expirationStatus()?.needsAttention == true
    }
}
