import SwiftUI

/// Vector geometric 'A' brand mark matching the CraftStock app icon.
struct CraftStockLogoMark: Shape {
    func path(in rect: CGRect) -> Path {
        let size = min(rect.width, rect.height)
        let originX = rect.midX - size / 2
        let originY = rect.midY - size / 2

        func point(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            CGPoint(x: originX + nx * size, y: originY + ny * size)
        }

        var path = Path()

        // Outer 'A' silhouette (clockwise)
        path.move(to: point(0.433, 0.080))
        path.addLine(to: point(0.700, 0.080))
        path.addLine(to: point(1.000, 0.755))
        path.addLine(to: point(0.880, 0.918))
        path.addLine(to: point(0.736, 0.565))
        path.addLine(to: point(0.185, 0.918))
        path.addLine(to: point(0.000, 0.755))
        path.closeSubpath()

        // Inner triangular cutout (counter-clockwise)
        path.move(to: point(0.565, 0.215))
        path.addLine(to: point(0.268, 0.675))
        path.addLine(to: point(0.656, 0.435))
        path.closeSubpath()

        return path
    }
}

/// Brand emblem and wordmark for CraftStock, supporting both full-color and strict black-and-white offline presentation.
struct CraftStockLogoView: View {
    var badgeSize: CGFloat = 76
    var showTitle: Bool = true
    var showSubtitle: Bool = true
    var isMonochrome: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private static let brandBlue = Color(red: 0.259, green: 0.459, blue: 0.980)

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
                    Text("Crafto")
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
                .fill(isMonochrome ? monochromeBackground : Color.white)

            CraftStockLogoMark()
                .fill(
                    isMonochrome ? monochromeForeground : Self.brandBlue,
                    style: FillStyle(eoFill: true)
                )
                .padding(badgeSize * 0.16)
        }
        .frame(width: badgeSize, height: badgeSize)
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(
                    isMonochrome
                    ? monochromeForeground.opacity(0.24)
                    : Self.brandBlue.opacity(0.16),
                    lineWidth: 1.25
                )
        }
        .shadow(
            color: isMonochrome ? Color.black.opacity(0.20) : Theme.blueAccent.opacity(0.22),
            radius: badgeSize * 0.18,
            x: 0,
            y: badgeSize * 0.08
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
