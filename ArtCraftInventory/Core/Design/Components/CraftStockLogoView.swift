import SwiftUI

/// Brand emblem and wordmark for CraftStock, supporting both full-color and strict black-and-white offline presentation.
struct CraftStockLogoView: View {
    var badgeSize: CGFloat = 76
    var showTitle: Bool = true
    var showSubtitle: Bool = true
    var isMonochrome: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private var monochromeForeground: Color {
        colorScheme == .dark ? .white : .black
    }

    private var monochromeBackground: Color {
        colorScheme == .dark ? .black : .white
    }

    var body: some View {
        VStack(spacing: showTitle ? 14 : 0) {
            emblem
            if showTitle {
                VStack(spacing: 4) {
                    Text("CraftStock")
                        .font(.system(size: badgeSize * 0.42, weight: .bold, design: .rounded))
                        .foregroundStyle(isMonochrome ? AnyShapeStyle(monochromeForeground) : AnyShapeStyle(.primary))

                    if showSubtitle {
                        Text("Art & Craft Inventory")
                            .font(.system(size: max(12, badgeSize * 0.17), weight: .medium, design: .rounded))
                            .foregroundStyle(isMonochrome ? monochromeForeground.opacity(0.75) : .secondary)
                    }
                }
            }
        }
        .saturation(isMonochrome ? 0 : 1)
    }

    private var emblem: some View {
        let corner = badgeSize * 0.28
        return ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(
                    isMonochrome
                    ? AnyShapeStyle(monochromeForeground)
                    : AnyShapeStyle(Theme.heroGradient)
                )

            // Decorative subtle paint-palette arc inside the emblem
            Circle()
                .strokeBorder(
                    (isMonochrome ? monochromeBackground : Color.white).opacity(0.24),
                    lineWidth: max(1.5, badgeSize * 0.03)
                )
                .padding(badgeSize * 0.14)

            ZStack {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: badgeSize * 0.40, weight: .semibold))
                    .foregroundStyle((isMonochrome ? monochromeBackground : Color.white).opacity(0.32))
                    .offset(x: -badgeSize * 0.06, y: badgeSize * 0.05)

                Image(systemName: "paintbrush.pointed.fill")
                    .font(.system(size: badgeSize * 0.44, weight: .bold))
                    .foregroundStyle(isMonochrome ? monochromeBackground : Color.white)
                    .offset(x: badgeSize * 0.05, y: -badgeSize * 0.04)
            }
        }
        .frame(width: badgeSize, height: badgeSize)
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(
                    isMonochrome
                    ? monochromeBackground.opacity(0.35)
                    : Color.white.opacity(0.55),
                    lineWidth: 1.25
                )
        }
        .shadow(
            color: isMonochrome ? Color.black.opacity(0.22) : Theme.blueAccent.opacity(0.32),
            radius: 16,
            x: 0,
            y: 8
        )
    }
}

#Preview {
    VStack(spacing: 32) {
        CraftStockLogoView(badgeSize: 84)
        CraftStockLogoView(badgeSize: 84, isMonochrome: true)
    }
    .padding(32)
    .background(Theme.screenBackground)
}
