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
}

/// Consistent floating iOS bottom navigation bar with a blue rounded pill for the active tab.
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = selection == tab
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        selection = tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 16, weight: .semibold))
                        Text(tab.rawValue)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? Color.white : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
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
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background {
            ZStack {
                Capsule().fill(.ultraThinMaterial)
                Capsule().fill(Theme.glassTint)
            }
        }
        .overlay {
            Capsule()
                .strokeBorder(Theme.glassBorderGradient(), lineWidth: 1)
        }
        .shadow(color: Color(red: 0.16, green: 0.14, blue: 0.38).opacity(0.16), radius: 20, x: 0, y: 9)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}

#Preview {
    VStack {
        Spacer()
        FloatingTabBar(selection: .constant(.home))
    }
    .background(Theme.screenBackground)
}
