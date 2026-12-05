import SwiftUI

/// Centered monochrome Black & White CraftStock logo state shown whenever the app experiences a network issue.
struct NetworkOfflineOverlayView: View {
    var onRetry: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var primaryMonochrome: Color {
        colorScheme == .dark ? .white : .black
    }

    var body: some View {
        ZStack {
            GlassBackdropView(isMonochrome: true)

            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                CraftStockLogoView(
                    badgeSize: 96,
                    showTitle: true,
                    showSubtitle: true,
                    isMonochrome: true
                )

                VStack(spacing: 8) {
                    Label("Network Unavailable", systemImage: "wifi.slash")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(primaryMonochrome)

                    Text("CraftStock is offline. Reconnect to Wi-Fi or cellular data to resume syncing.")
                        .font(.caption)
                        .foregroundStyle(primaryMonochrome.opacity(0.72))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(primaryMonochrome.opacity(0.22), lineWidth: 1)
                }

                Button(action: onRetry) {
                    Label("Retry Connection", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(primaryMonochrome, in: Capsule())
                }
                .buttonStyle(.plain)

                Spacer()
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .saturation(0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Network unavailable. CraftStock logo displayed in black and white.")
    }
}

#Preview {
    NetworkOfflineOverlayView(onRetry: {})
}
