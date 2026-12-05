import SwiftUI

/// Compact pill badge showing expiration or shelf-life attention status.
struct ExpirationBadge: View {
    let status: ExpirationStatus
    var compact: Bool = true

    init(status: ExpirationStatus, compact: Bool = true) {
        self.status = status
        self.compact = compact
    }

    init?(supply: Supply, compact: Bool = true, showWhenFresh: Bool = false) {
        guard let resolved = supply.expirationStatus() else { return nil }
        if !showWhenFresh && !resolved.needsAttention {
            return nil
        }
        self.status = resolved
        self.compact = compact
    }

    var body: some View {
        Label(compact ? status.badgeTitle : status.detailLabel, systemImage: status.icon)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(status.tint)
            .background(status.tint.opacity(0.15), in: Capsule())
    }
}
