import SwiftUI

struct CardModifier: ViewModifier {
    var highlightColor: Color?

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Theme.cardBackground,
                in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .strokeBorder(
                        (highlightColor ?? Theme.primary).opacity(highlightColor == nil ? 0.06 : 0.28),
                        lineWidth: highlightColor == nil ? 1 : 1.25
                    )
            }
            .shadow(color: Theme.cardShadow, radius: 12, x: 0, y: 5)
    }
}

extension View {
    /// Rounded, softly shadowed surface used for every card in CraftStock.
    func cardStyle(highlight: Color? = nil) -> some View {
        modifier(CardModifier(highlightColor: highlight))
    }
}
