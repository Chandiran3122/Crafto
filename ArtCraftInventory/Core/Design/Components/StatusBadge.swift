import SwiftUI

struct StatusBadge: View {
    let status: StockStatus

    var body: some View {
        Label(status.rawValue, systemImage: status.icon)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(status.tint)
            .background(status.tint.opacity(0.15), in: Capsule())
    }
}

#Preview {
    VStack(spacing: 12) {
        ForEach(StockStatus.allCases) { StatusBadge(status: $0) }
    }
    .padding()
}
