import SwiftUI

struct SwatchCircle: View {
    let hex: String
    var size: CGFloat = 24

    var body: some View {
        Circle()
            .fill(Color(hex: hex))
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
            .accessibilityHidden(true)
    }
}
