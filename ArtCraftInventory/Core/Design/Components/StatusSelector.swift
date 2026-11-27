import SwiftUI

/// Three-way stock status picker used on the detail and form screens.
struct StatusSelector: View {
    @Binding var selection: StockStatus

    var body: some View {
        HStack(spacing: 8) {
            ForEach(StockStatus.allCases) { status in
                let isSelected = selection == status
                Button {
                    withAnimation(.snappy) { selection = status }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: status.icon)
                            .font(.title3)
                        Text(status.rawValue)
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundStyle(isSelected ? Color.white : status.tint)
                    .background(
                        isSelected ? status.tint : status.tint.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}
