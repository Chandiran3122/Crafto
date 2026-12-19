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

                    Text("Crafto is offline. Reconnect to Wi-Fi or cellular data to resume syncing.")
                        .font(.caption)
                        .foregroundStyle(primaryMonochrome.opacity(0.72))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                .liquidGlassRoundedRect(cornerRadius: 20)

                Button(action: onRetry) {
                    Label("Retry Connection", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(primaryMonochrome)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .liquidGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)

                Spacer()
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .saturation(0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Network unavailable. Crafto logo displayed in black and white.")
    }
}

#Preview {
    NetworkOfflineOverlayView(onRetry: {})
}
