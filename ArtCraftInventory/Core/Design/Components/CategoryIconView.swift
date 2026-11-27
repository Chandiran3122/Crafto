import SwiftUI

struct CategoryIconView: View {
    let category: SupplyCategory
    @ScaledMetric private var side: CGFloat

    init(category: SupplyCategory, size: CGFloat = 46) {
        self.category = category
        _side = ScaledMetric(wrappedValue: size)
    }

    var body: some View {
        Image(systemName: category.icon)
            .font(.system(size: side * 0.42, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: side, height: side)
            .background(
                category.tint.gradient,
                in: RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}
