import SwiftUI

struct FilterChip: View {
    let title: String
    var systemImage: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.semibold))
                }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background {
                Capsule().fill(
                    isSelected
                        ? AnyShapeStyle(Theme.primaryGradient)
                        : AnyShapeStyle(Theme.cardBackground)
                )
            }
            .overlay {
                Capsule().strokeBorder(
                    Theme.primary.opacity(isSelected ? 0 : 0.10),
                    lineWidth: 1
                )
            }
            .shadow(color: isSelected ? Theme.blueAccent.opacity(0.22) : Theme.cardShadow, radius: 6, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
