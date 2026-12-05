import SwiftUI

struct CardModifier: ViewModifier {
    var highlightColor: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(Theme.glassTint)
                }
            }
            .overlay {
                shape.strokeBorder(
                    Theme.glassBorderGradient(highlight: highlightColor),
                    lineWidth: highlightColor == nil ? 1 : 1.35
                )
            }
            .shadow(color: Theme.cardShadow, radius: 14, x: 0, y: 6)
    }
}

extension View {
    /// Rounded, softly shadowed surface used for every card in CraftStock.
    func cardStyle(highlight: Color? = nil) -> some View {
        modifier(CardModifier(highlightColor: highlight))
    }
}
