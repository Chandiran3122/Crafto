import SwiftUI

/// 5-second login buffering screen where an animated paintbrush progressively paints the CraftStock logo onto the canvas.
struct LoginPaintBufferingView: View {
    var duration: TimeInterval = 5.0

    @State private var startDate = Date()
    @State private var hasAppeared = false

    var body: some View {
        ZStack {
            GlassBackdropView()

            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !hasAppeared)) { context in
                let elapsed = max(0, context.date.timeIntervalSince(startDate))
                let progress = min(1.0, elapsed / max(0.1, duration))

                VStack(spacing: 28) {
                    Spacer()

                    ZStack {
                        // Frosted glass canvas frame
                        RoundedRectangle(cornerRadius: 34, style: .continuous)
                            .fill(.ultraThinMaterial)
                            .frame(width: 248, height: 248)
                            .overlay {
                                RoundedRectangle(cornerRadius: 34, style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [Color.white.opacity(0.75), Theme.primary.opacity(0.18)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        lineWidth: 1.25
                                    )
                            }
                            .shadow(color: Theme.blueAccent.opacity(0.16), radius: 26, x: 0, y: 12)

                        // Faint sketch underdrawing visible before paint covers it
                        CraftStockLogoView(badgeSize: 98, showTitle: true, showSubtitle: false)
                            .opacity(0.14)
                            .saturation(0.1)

                        // Painted full-color logo revealed progressively by sweeping brush strokes
                        CraftStockLogoView(badgeSize: 98, showTitle: true, showSubtitle: false)
                            .mask {
                                PaintSweepMask(progress: progress)
                                    .frame(width: 220, height: 220)
                            }

                        // Animated paintbrush gliding across the active stroke tip
                        if progress < 0.995 {
                            paintBrushTip(progress: progress)
                        }
                    }

                    VStack(spacing: 12) {
                        Text("Painting Your Workspace")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(.primary)

                        Text("Preparing your craft inventory & studio tools...")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        // Glass progress bar
                        VStack(spacing: 6) {
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(.ultraThinMaterial)
                                        .overlay {
                                            Capsule().strokeBorder(Color.white.opacity(0.5), lineWidth: 1)
                                        }

                                    Capsule()
                                        .fill(Theme.primaryGradient)
                                        .frame(width: max(12, proxy.size.width * progress))
                                }
                            }
                            .frame(width: 220, height: 9)

                            Text("\(Int((progress * 100).rounded()))%")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(Theme.blueAccent)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
                    }

                    Spacer()
                }
                .padding(.horizontal, 24)
            }
        }
        .onAppear {
            startDate = Date()
            hasAppeared = true
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Signing in and painting CraftStock workspace")
    }

    @ViewBuilder
    private func paintBrushTip(progress: Double) -> some View {
        let strokeState = PaintSweepMask.brushPosition(for: progress, in: CGSize(width: 196, height: 196))
        let wobble = sin(progress * .pi * 16) * 8

        ZStack {
            Circle()
                .fill(Theme.purpleAccent.opacity(0.28))
                .frame(width: 26, height: 26)
                .blur(radius: 4)

            Image(systemName: "paintbrush.pointed.fill")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Theme.blueAccent, Theme.purpleAccent],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Theme.blueAccent.opacity(0.35), radius: 6, x: 0, y: 3)
                .rotationEffect(.degrees(-24 + wobble))
                .offset(x: 10, y: -14)
        }
        .position(x: strokeState.x + 26, y: strokeState.y + 26)
    }
}

/// Sweeps horizontal zig-zag brush bands from top to bottom as `progress` goes 0 -> 1.
private struct PaintSweepMask: Shape {
    var progress: Double

    static let bandCount = 5

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    static func brushPosition(for progress: Double, in size: CGSize) -> CGPoint {
        let clamped = max(0, min(1, progress))
        let scaled = clamped * Double(bandCount)
        let bandIndex = min(bandCount - 1, Int(scaled))
        let bandProgress = min(1.0, scaled - Double(bandIndex))

        let bandHeight = size.height / CGFloat(bandCount)
        let y = (CGFloat(bandIndex) + 0.5) * bandHeight + sin(bandProgress * .pi * 2) * 5
        let leftToRight = bandIndex.isMultiple(of: 2)
        let xFraction = leftToRight ? bandProgress : (1.0 - bandProgress)
        let x = xFraction * size.width
        return CGPoint(x: x, y: y)
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let clamped = max(0, min(1, progress))
        guard clamped > 0 else { return path }

        let bands = Self.bandCount
        let bandHeight = rect.height / CGFloat(bands)
        let scaled = clamped * Double(bands)

        for index in 0..<bands {
            let bandProgress = max(0, min(1, scaled - Double(index)))
            guard bandProgress > 0 else { continue }

            let overlap: CGFloat = 10
            let y = rect.minY + CGFloat(index) * bandHeight - overlap * 0.5
            let h = bandHeight + overlap
            let width = rect.width * CGFloat(bandProgress)
            let leftToRight = index.isMultiple(of: 2)
            let x = leftToRight ? rect.minX : rect.maxX - width

            let strokeRect = CGRect(x: x, y: y, width: width, height: h)
            path.addRoundedRect(in: strokeRect, cornerSize: CGSize(width: h * 0.45, height: h * 0.45))
        }

        return path
    }
}

#Preview {
    LoginPaintBufferingView(duration: 5.0)
}
