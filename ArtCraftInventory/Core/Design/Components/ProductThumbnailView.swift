import SwiftUI
import UIKit

/// Rich thumbnail tile used across Dashboard, Inventory Management, and Stock Management.
struct ProductThumbnailView: View {
    let supply: Supply
    @ScaledMetric private var side: CGFloat

    init(supply: Supply, size: CGFloat = 52) {
        self.supply = supply
        _side = ScaledMetric(wrappedValue: size)
    }

    private var swatchColor: Color {
        Color(hex: supply.swatchHex)
    }

    private var customUIImage: UIImage? {
        guard let data = supply.imageData else { return nil }
        return UIImage(data: data)
    }

    private var cornerRadius: CGFloat {
        side * 0.26
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            supply.category.tint.opacity(0.18),
                            Theme.lavenderSurface
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let customUIImage {
                Image(uiImage: customUIImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else if let assetName = supply.effectiveImageAssetName, UIImage(named: assetName) != nil {
                Image(assetName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                Image(systemName: supply.thumbnailSymbol)
                    .font(.system(size: side * 0.40, weight: .semibold))
                    .foregroundStyle(supply.category.tint)
                    .frame(width: side, height: side)
            }

            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(supply.category.tint.opacity(0.22), lineWidth: 1)

            Circle()
                .fill(swatchColor)
                .frame(width: side * 0.25, height: side * 0.25)
                .overlay {
                    Circle().strokeBorder(Color.white, lineWidth: 1.5)
                }
                .offset(x: 2, y: 2)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

/// Renders a product's high-resolution image when available, with an SF Symbol fallback.
struct ProductPhotoView: View {
    let supply: Supply

    private var customUIImage: UIImage? {
        guard let data = supply.imageData else { return nil }
        return UIImage(data: data)
    }

    var body: some View {
        Group {
            if let customUIImage {
                Image(uiImage: customUIImage)
                    .resizable()
                    .scaledToFit()
            } else if let assetName = supply.effectiveImageAssetName, UIImage(named: assetName) != nil {
                Image(assetName)
                    .resizable()
                    .scaledToFit()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(supply.category.tint.opacity(0.14))
                    Image(systemName: supply.thumbnailSymbol)
                        .font(.system(size: 64, weight: .semibold))
                        .foregroundStyle(supply.category.tint)
                }
            }
        }
    }
}

#Preview {
    HStack(spacing: 12) {
        ForEach(SampleData.supplies.prefix(5)) { supply in
            ProductThumbnailView(supply: supply)
        }
    }
    .padding()
    .background(Theme.screenBackground)
}
