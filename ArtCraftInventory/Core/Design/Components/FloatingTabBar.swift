import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case inventory = "Inventory"
    case stock = "Stock"
    case reports = "Reports"
    case profile = "Profile"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .inventory: return "shippingbox.fill"
        case .stock: return "chart.bar.doc.horizontal.fill"
        case .reports: return "chart.xyaxis.line"
        case .profile: return "person.fill"
        }
    }

    var outlineSymbol: String {
        switch self {
        case .home: return "house"
        case .inventory: return "shippingbox"
        case .stock: return "chart.bar.doc.horizontal"
        case .reports: return "chart.xyaxis.line"
        case .profile: return "person"
        }
    }
}

/// Consistent floating iOS bottom navigation bar with Liquid Glass pill morphing for the active tab.
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var pillNamespace

    var body: some View {
        LiquidGlassContainerView(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(AppTab.allCases) { tab in
                    let isSelected = selection == tab
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            selection = tab
                        }
                    } label: {
                        tabLabel(for: tab, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.rawValue)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .liquidGlassCapsule()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func tabLabel(for tab: AppTab, isSelected: Bool) -> some View {
        let base = VStack(spacing: 3) {
            Image(systemName: isSelected ? tab.symbol : tab.outlineSymbol)
                .font(.system(size: 16, weight: .semibold))
            Text(tab.rawValue)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(isSelected ? Color.white : Color.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)

        if #available(iOS 26.0, *) {
            base
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Theme.primaryGradient)
                            .glassEffect(.regular.tint(Theme.blueAccent).interactive(), in: Capsule())
                            .glassEffectID("ActiveTabPill", in: pillNamespace)
                    }
                }
        } else {
            base
                .background {
                    if isSelected {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Theme.blueAccent, Theme.primary],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .matchedGeometryEffect(id: "ActiveTabPill", in: pillNamespace)
                            .shadow(color: Theme.blueAccent.opacity(0.32), radius: 8, x: 0, y: 4)
                    }
                }
        }
    }
}

#Preview {
    VStack {
        Spacer()
        FloatingTabBar(selection: .constant(.home))
    }
    .background(Theme.screenBackground)
}
