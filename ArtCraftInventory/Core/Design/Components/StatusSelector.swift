import SwiftUI

/// Read-only three-way stock status indicator automatically driven by stock count.
struct StatusSelector: View {
    let status: StockStatus

    var body: some View {
        HStack(spacing: 8) {
            ForEach(StockStatus.allCases) { item in
                let isActive = status == item
                VStack(spacing: 6) {
                    Image(systemName: item.icon)
                        .font(.title3)
                    Text(item.rawValue)
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(isActive ? Color.white : item.tint)
                .background(
                    isActive ? item.tint : item.tint.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .opacity(isActive ? 1.0 : 0.72)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isActive ? .isSelected : [])
            }
        }
        .allowsHitTesting(false)
        .animation(.snappy, value: status)
        .accessibilityLabel("Stock status: \(status.rawValue)")
    }
}
