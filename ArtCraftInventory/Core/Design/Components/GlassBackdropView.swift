import SwiftUI

/// Ambient pastel backdrop that gives frosted Glassmorphism cards depth and translucency.
struct GlassBackdropView: View {
    var isMonochrome: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            (isMonochrome
             ? (colorScheme == .dark ? Color.black : Color.white)
             : Theme.screenBackground)
                .ignoresSafeArea()

            if !isMonochrome {
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height

                    ZStack {
                        Circle()
                            .fill(Theme.blueAccent.opacity(colorScheme == .dark ? 0.22 : 0.14))
                            .frame(width: w * 0.82, height: w * 0.82)
                            .blur(radius: 68)
                            .position(x: w * 0.14, y: h * 0.10)

                        Circle()
                            .fill(Theme.purpleAccent.opacity(colorScheme == .dark ? 0.22 : 0.13))
                            .frame(width: w * 0.78, height: w * 0.78)
                            .blur(radius: 74)
                            .position(x: w * 0.88, y: h * 0.34)

                        Circle()
                            .fill(Theme.teal.opacity(colorScheme == .dark ? 0.15 : 0.09))
                            .frame(width: w * 0.72, height: w * 0.72)
                            .blur(radius: 70)
                            .position(x: w * 0.24, y: h * 0.82)
                    }
                }
                .ignoresSafeArea()
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    func glassScreenBackground(monochrome: Bool = false) -> some View {
        background(GlassBackdropView(isMonochrome: monochrome))
    }
}
