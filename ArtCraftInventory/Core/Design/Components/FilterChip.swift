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
                if isSelected {
                    Capsule().fill(Theme.primaryGradient)
                } else {
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        Capsule().fill(Theme.glassTint)
                    }
                }
            }
            .overlay {
                Capsule().strokeBorder(
                    isSelected
                        ? AnyShapeStyle(Color.white.opacity(0.35))
                        : AnyShapeStyle(Theme.glassBorderGradient()),
                    lineWidth: 1
                )
            }
            .shadow(color: isSelected ? Theme.blueAccent.opacity(0.22) : Theme.cardShadow, radius: 6, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
