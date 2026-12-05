import SwiftUI

struct SupplyRowView: View {
    let supply: Supply

    private var isAlert: Bool {
        supply.stockStatus != .inStock
    }

    private var formattedPrice: String {
        String(format: "$%.2f", supply.unitPrice)
    }

    var body: some View {
        HStack(spacing: 12) {
            if isAlert {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(supply.stockStatus.tint)
                    .frame(width: 4, height: 48)
            }

            ProductThumbnailView(supply: supply, size: 50)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(supply.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    StatusBadge(status: supply.stockStatus)
                }

                HStack(spacing: 10) {
                    Text(supply.category.rawValue)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(supply.category.tint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(supply.category.tint.opacity(0.11), in: Capsule())

                    Label("\(supply.quantity) pcs", systemImage: "cube.box.fill")
                        .font(.caption.weight(isAlert ? .semibold : .medium))
                        .foregroundStyle(isAlert ? supply.stockStatus.tint : .secondary)

                    Spacer(minLength: 0)

                    Text(formattedPrice)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                }

                if let expiryBadge = ExpirationBadge(supply: supply, compact: false) {
                    expiryBadge
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(Theme.glassTint)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    Theme.glassBorderGradient(highlight: isAlert ? supply.stockStatus.tint : nil),
                    lineWidth: isAlert ? 1.35 : 1
                )
        }
        .shadow(color: Theme.cardShadow, radius: 12, x: 0, y: 5)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    VStack(spacing: 12) {
        SupplyRowView(supply: SampleData.supplies[0])
        SupplyRowView(supply: SampleData.supplies[1])
        SupplyRowView(supply: SampleData.supplies[9])
    }
    .padding()
    .background(Theme.screenBackground)
}
