import SwiftUI

enum OnboardingIntroPage: Int, CaseIterable, Identifiable {
    case dashboard = 0
    case inventory = 1
    case report = 2
    case logo = 3

    var id: Int { rawValue }

    var badgeTitle: String {
        switch self {
        case .dashboard: return "01 • DASHBOARD"
        case .inventory: return "02 • INVENTORY"
        case .report: return "03 • REPORT"
        case .logo: return "04 • CRAFTO STUDIO"
        }
    }

    var headline: String {
        switch self {
        case .dashboard:
            return "Your Creative Hub at a Glance"
        case .inventory:
            return "Organize Every Brush, Paint & Tool"
        case .report:
            return "Smart Insights & Instant Exports"
        case .logo:
            return "Welcome to Crafto"
        }
    }

    var subtitle: String {
        switch self {
        case .dashboard:
            return "Track total supplies, low-stock alerts, expiration badges, and studio activity in real time."
        case .inventory:
            return "Catalog art materials by shelf, color swatch, QR/barcode scan, and live stock status."
        case .report:
            return "Visualize stock trends, valuation breakdowns, and export Excel spreadsheets or printable PDFs."
        case .logo:
            return "Everything you need to craft more and search less. Ready to set up your studio?"
        }
    }

    var gradientColors: [Color] {
        switch self {
        case .dashboard:
            return [
                Color(red: 0.16, green: 0.34, blue: 0.96),
                Color(red: 0.49, green: 0.23, blue: 0.93),
                Color(red: 0.91, green: 0.27, blue: 0.60)
            ]
        case .inventory:
            return [
                Color(red: 0.04, green: 0.62, blue: 0.49),
                Color(red: 0.05, green: 0.58, blue: 0.64),
                Color(red: 0.08, green: 0.42, blue: 0.92)
            ]
        case .report:
            return [
                Color(red: 0.96, green: 0.56, blue: 0.08),
                Color(red: 0.95, green: 0.33, blue: 0.24),
                Color(red: 0.88, green: 0.20, blue: 0.48)
            ]
        case .logo:
            return [
                Color(red: 0.14, green: 0.22, blue: 0.72),
                Color(red: 0.44, green: 0.19, blue: 0.85),
                Color(red: 0.82, green: 0.22, blue: 0.78)
            ]
        }
    }

    var orbColors: (Color, Color, Color) {
        switch self {
        case .dashboard:
            return (Color.cyan, Color.pink, Color.yellow)
        case .inventory:
            return (Color.mint, Color.cyan, Color.yellow)
        case .report:
            return (Color.yellow, Color.pink, Color.orange)
        case .logo:
            return (Color.cyan, Color.purple, Color.pink)
        }
    }

    var ctaTint: Color {
        switch self {
        case .dashboard: return Color(red: 0.49, green: 0.23, blue: 0.93)
        case .inventory: return Color(red: 0.04, green: 0.62, blue: 0.49)
        case .report: return Color(red: 0.95, green: 0.33, blue: 0.24)
        case .logo: return Color(red: 0.32, green: 0.34, blue: 0.95)
        }
    }
}

/// 4-page colorful animated onboarding flow shown only to users who are new to the app.
struct OnboardingIntroView: View {
    let onGetStarted: () -> Void

    @State private var currentPageIndex = 0
    @State private var ambientPhase = false
    @State private var pageArrivalToken = 0

    private var currentPage: OnboardingIntroPage {
        OnboardingIntroPage(rawValue: currentPageIndex) ?? .dashboard
    }

    private var isFirstPage: Bool { currentPageIndex == 0 }
    private var isLastPage: Bool { currentPageIndex == OnboardingIntroPage.allCases.count - 1 }

    var body: some View {
        ZStack {
            animatedBackground

            VStack(spacing: 0) {
                topBar

                TabView(selection: $currentPageIndex) {
                    ForEach(OnboardingIntroPage.allCases) { page in
                        OnboardingPageSlide(
                            page: page,
                            isActive: currentPageIndex == page.rawValue,
                            arrivalToken: pageArrivalToken,
                            ambientPhase: ambientPhase
                        )
                        .tag(page.rawValue)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                bottomControls
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 3.6).repeatForever(autoreverses: true)) {
                ambientPhase = true
            }
            pageArrivalToken += 1
        }
        .onChange(of: currentPageIndex) { _, _ in
            pageArrivalToken += 1
        }
    }

    private var animatedBackground: some View {
        ZStack {
            LinearGradient(
                colors: currentPage.gradientColors,
                startPoint: ambientPhase ? .topLeading : .top,
                endPoint: ambientPhase ? .bottomTrailing : .bottom
            )
            .ignoresSafeArea()

            let orbs = currentPage.orbColors

            Circle()
                .fill(orbs.0.opacity(0.32))
                .frame(width: 280, height: 280)
                .blur(radius: 56)
                .offset(
                    x: ambientPhase ? -110 : -45,
                    y: ambientPhase ? -240 : -175
                )

            Circle()
                .fill(orbs.1.opacity(0.34))
                .frame(width: 300, height: 300)
                .blur(radius: 64)
                .offset(
                    x: ambientPhase ? 125 : 65,
                    y: ambientPhase ? 40 : 110
                )

            Circle()
                .fill(orbs.2.opacity(0.24))
                .frame(width: 220, height: 220)
                .blur(radius: 52)
                .offset(
                    x: ambientPhase ? -85 : 30,
                    y: ambientPhase ? 260 : 210
                )
        }
        .animation(.easeInOut(duration: 0.65), value: currentPageIndex)
    }

    private var topBar: some View {
        HStack {
            HStack(spacing: 8) {
                CraftStockLogoView(badgeSize: 28, showTitle: false)
                Text("Crafto")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.white.opacity(0.16), in: Capsule())
            .overlay {
                Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 1)
            }

            Spacer()

            if !isLastPage {
                Button {
                    onGetStarted()
                } label: {
                    Text("Skip")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(.white.opacity(0.16), in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var bottomControls: some View {
        VStack(spacing: 16) {
            // Animated page indicator dots
            HStack(spacing: 8) {
                ForEach(OnboardingIntroPage.allCases) { page in
                    let selected = currentPageIndex == page.rawValue
                    Capsule()
                        .fill(selected ? Color.white : Color.white.opacity(0.36))
                        .frame(width: selected ? 28 : 8, height: 8)
                        .animation(.spring(response: 0.35, dampingFraction: 0.72), value: currentPageIndex)
                }
            }

            HStack(spacing: 12) {
                Button {
                    guard !isFirstPage else { return }
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                        currentPageIndex -= 1
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.bold))
                        Text("Previous")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(.white.opacity(isFirstPage ? 0.08 : 0.20), in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(.white.opacity(isFirstPage ? 0.14 : 0.36), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isFirstPage)
                .opacity(isFirstPage ? 0.42 : 1.0)
                .animation(.easeInOut(duration: 0.22), value: isFirstPage)

                if isLastPage {
                    Button {
                        onGetStarted()
                    } label: {
                        HStack(spacing: 8) {
                            Text("Get Started")
                                .font(.system(.headline, design: .rounded, weight: .bold))
                            Image(systemName: "sparkles")
                                .font(.subheadline.weight(.bold))
                                .symbolEffect(.bounce, value: pageArrivalToken)
                        }
                        .foregroundStyle(currentPage.ctaTint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color.white, in: Capsule())
                        .shadow(color: Color.black.opacity(0.22), radius: 14, x: 0, y: 6)
                        .scaleEffect(ambientPhase ? 1.03 : 0.99)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                            currentPageIndex += 1
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text("Next")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                            Image(systemName: "chevron.right")
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(currentPage.ctaTint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color.white, in: Capsule())
                        .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 5)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 22)
    }
}

// MARK: - Individual Animated Slide

private struct OnboardingPageSlide: View {
    let page: OnboardingIntroPage
    let isActive: Bool
    let arrivalToken: Int
    let ambientPhase: Bool

    @State private var arrived = false
    @State private var chartProgress: CGFloat = 0
    @State private var scanBeamOffset: CGFloat = -55
    @State private var ringRotation: Double = 0

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 4)

            heroIllustration
                .frame(height: 310)
                .scaleEffect(arrived ? 1.0 : 0.82)
                .opacity(arrived ? 1 : 0)
                .offset(y: arrived ? 0 : 28)

            VStack(spacing: 12) {
                Text(page.badgeTitle)
                    .font(.caption.weight(.heavy))
                    .tracking(1.1)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.20), in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(.white.opacity(0.34), lineWidth: 1)
                    }
                    .scaleEffect(arrived ? 1 : 0.88)
                    .opacity(arrived ? 1 : 0)

                Text(page.headline)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .offset(y: arrived ? 0 : 20)
                    .opacity(arrived ? 1 : 0)

                Text(page.subtitle)
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                    .foregroundStyle(.white.opacity(0.90))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .offset(y: arrived ? 0 : 24)
                    .opacity(arrived ? 1 : 0)
            }
            .padding(.horizontal, 20)

            Spacer(minLength: 4)
        }
        .onAppear {
            triggerArrivalIfNeeded()
        }
        .onChange(of: arrivalToken) { _, _ in
            triggerArrivalIfNeeded()
        }
    }

    private func triggerArrivalIfNeeded() {
        guard isActive else {
            arrived = false
            chartProgress = 0
            return
        }

        arrived = false
        chartProgress = 0
        scanBeamOffset = -55
        ringRotation = 0

        withAnimation(.spring(response: 0.62, dampingFraction: 0.76).delay(0.06)) {
            arrived = true
        }
        withAnimation(.easeOut(duration: 0.95).delay(0.22)) {
            chartProgress = 1.0
        }
        withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) {
            scanBeamOffset = 55
        }
        withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) {
            ringRotation = 360
        }
    }

    @ViewBuilder
    private var heroIllustration: some View {
        switch page {
        case .dashboard:
            dashboardHero
        case .inventory:
            inventoryHero
        case .report:
            reportHero
        case .logo:
            logoHero
        }
    }

    // MARK: 1. Dashboard Illustration + Crafting Tools

    private var dashboardHero: some View {
        ZStack {
            // Floating crafting tools around Dashboard card
            FloatingCraftToolBadge(
                systemName: "paintbrush.pointed.fill",
                colors: [Color(red: 1.0, green: 0.45, blue: 0.62), Color(red: 0.96, green: 0.25, blue: 0.46)],
                size: 56,
                rotation: arrived ? (ambientPhase ? -12 : -4) : -40,
                offset: CGSize(width: -124, height: ambientPhase ? -104 : -92),
                arrived: arrived,
                delay: 0.14
            )
            .zIndex(2)

            FloatingCraftToolBadge(
                systemName: "paintpalette.fill",
                colors: [Color(red: 1.0, green: 0.76, blue: 0.22), Color(red: 0.98, green: 0.45, blue: 0.16)],
                size: 58,
                rotation: arrived ? (ambientPhase ? 14 : 6) : 45,
                offset: CGSize(width: 126, height: ambientPhase ? -94 : -108),
                arrived: arrived,
                delay: 0.20
            )
            .zIndex(2)

            FloatingCraftToolBadge(
                systemName: "swatchpalette.fill",
                colors: [Color(red: 0.18, green: 0.85, blue: 0.82), Color(red: 0.12, green: 0.56, blue: 0.96)],
                size: 48,
                rotation: arrived ? (ambientPhase ? 10 : -2) : 30,
                offset: CGSize(width: 122, height: ambientPhase ? 102 : 114),
                arrived: arrived,
                delay: 0.26
            )
            .zIndex(2)

            // Main frosted dashboard preview card
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 9, height: 9)
                            .scaleEffect(ambientPhase ? 1.35 : 0.9)
                        Text("Studio Dashboard")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    Text("Live")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.22), in: Capsule())
                }

                HStack(spacing: 10) {
                    dashboardStatPill(title: "Supplies", value: "128", icon: "shippingbox.fill", tint: .cyan)
                    dashboardStatPill(title: "Low Stock", value: "4", icon: "exclamationmark.triangle.fill", tint: .yellow)
                    dashboardStatPill(title: "Value", value: "$2.4k", icon: "sparkles", tint: .pink)
                }

                VStack(alignment: .leading, spacing: 8) {
                    dashboardMeterRow(label: "Acrylic Paints", progress: 0.84 * chartProgress, color: Color.cyan)
                    dashboardMeterRow(label: "Fine Brushes", progress: 0.62 * chartProgress, color: Color.yellow)
                    dashboardMeterRow(label: "Craft Papers", progress: 0.45 * chartProgress, color: Color.pink)
                }
            }
            .padding(18)
            .frame(width: 286)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(.white.opacity(0.45), lineWidth: 1.2)
            }
            .shadow(color: .black.opacity(0.24), radius: 22, x: 0, y: 12)
        }
    }

    private func dashboardStatPill(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.white.opacity(0.78))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func dashboardMeterRow(label: String, progress: CGFloat, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.9))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.18))
                    Capsule()
                        .fill(color)
                        .frame(width: max(8, proxy.size.width * progress))
                }
            }
            .frame(height: 7)
        }
    }

    // MARK: 2. Inventory Illustration + Crafting Tools

    private var inventoryHero: some View {
        ZStack {
            FloatingCraftToolBadge(
                systemName: "scissors",
                colors: [Color(red: 0.99, green: 0.45, blue: 0.40), Color(red: 0.95, green: 0.25, blue: 0.56)],
                size: 56,
                rotation: arrived ? (ambientPhase ? -18 : -6) : -45,
                offset: CGSize(width: -124, height: ambientPhase ? -96 : -108),
                arrived: arrived,
                delay: 0.14
            )
            .zIndex(2)

            FloatingCraftToolBadge(
                systemName: "pencil.and.ruler.fill",
                colors: [Color(red: 0.99, green: 0.75, blue: 0.18), Color(red: 0.95, green: 0.48, blue: 0.12)],
                size: 56,
                rotation: arrived ? (ambientPhase ? 16 : 6) : 45,
                offset: CGSize(width: 126, height: ambientPhase ? -90 : -104),
                arrived: arrived,
                delay: 0.20
            )
            .zIndex(2)

            FloatingCraftToolBadge(
                systemName: "barcode.viewfinder",
                colors: [Color(red: 0.36, green: 0.46, blue: 0.99), Color(red: 0.58, green: 0.28, blue: 0.96)],
                size: 50,
                rotation: arrived ? (ambientPhase ? -8 : 4) : -25,
                offset: CGSize(width: -116, height: ambientPhase ? 104 : 92),
                arrived: arrived,
                delay: 0.26
            )
            .zIndex(2)

            VStack(spacing: 10) {
                inventoryCardRow(
                    title: "Cobalt Blue Acrylic",
                    subtitle: "Shelf A2 • In Stock (14)",
                    swatch: Color(red: 0.16, green: 0.48, blue: 0.98),
                    icon: "drop.fill",
                    badgeText: "In Stock",
                    badgeColor: .green,
                    rowOffset: arrived ? 0 : -24,
                    delay: 0.12
                )
                inventoryCardRow(
                    title: "Sable Round Brush #6",
                    subtitle: "Drawer B1 • Low (2 left)",
                    swatch: Color(red: 0.98, green: 0.65, blue: 0.18),
                    icon: "paintbrush.pointed.fill",
                    badgeText: "Low",
                    badgeColor: .yellow,
                    rowOffset: arrived ? 0 : 24,
                    delay: 0.20
                )
                inventoryCardRow(
                    title: "Cold-Press Watercolor Pad",
                    subtitle: "Rack C4 • Ready (9)",
                    swatch: Color(red: 0.95, green: 0.36, blue: 0.62),
                    icon: "square.stack.3d.up.fill",
                    badgeText: "Scanned",
                    badgeColor: .cyan,
                    rowOffset: arrived ? 0 : -24,
                    delay: 0.28
                )
            }
            .padding(16)
            .frame(width: 288)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(.white.opacity(0.45), lineWidth: 1.2)
            }
            .overlay {
                // Animated scanner sweep beam across inventory items
                RoundedRectangle(cornerRadius: 2)
                    .fill(
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.78), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 250, height: 3)
                    .shadow(color: .cyan.opacity(0.9), radius: 8)
                    .offset(y: scanBeamOffset)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.24), radius: 22, x: 0, y: 12)
        }
    }

    private func inventoryCardRow(
        title: String,
        subtitle: String,
        swatch: Color,
        icon: String,
        badgeText: String,
        badgeColor: Color,
        rowOffset: CGFloat,
        delay: Double
    ) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(swatch.gradient)
                    .frame(width: 38, height: 38)
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(badgeText)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(badgeColor.opacity(0.55), in: Capsule())
        }
        .padding(10)
        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .offset(x: rowOffset)
        .animation(.spring(response: 0.55, dampingFraction: 0.78).delay(delay), value: arrived)
    }

    // MARK: 3. Report Illustration + Crafting Tools

    private var reportHero: some View {
        ZStack {
            FloatingCraftToolBadge(
                systemName: "pencil.and.ruler.fill",
                colors: [Color(red: 0.24, green: 0.62, blue: 0.99), Color(red: 0.45, green: 0.30, blue: 0.96)],
                size: 56,
                rotation: arrived ? (ambientPhase ? -12 : -2) : -40,
                offset: CGSize(width: -124, height: ambientPhase ? -104 : -92),
                arrived: arrived,
                delay: 0.14
            )
            .zIndex(2)

            FloatingCraftToolBadge(
                systemName: "paintbrush.fill",
                colors: [Color(red: 0.12, green: 0.80, blue: 0.62), Color(red: 0.05, green: 0.62, blue: 0.86)],
                size: 54,
                rotation: arrived ? (ambientPhase ? 16 : 6) : 42,
                offset: CGSize(width: 126, height: ambientPhase ? -94 : -106),
                arrived: arrived,
                delay: 0.20
            )
            .zIndex(2)

            FloatingCraftToolBadge(
                systemName: "doc.richtext.fill",
                colors: [Color(red: 0.96, green: 0.34, blue: 0.52), Color(red: 0.75, green: 0.22, blue: 0.88)],
                size: 50,
                rotation: arrived ? (ambientPhase ? 10 : -2) : 30,
                offset: CGSize(width: 120, height: ambientPhase ? 104 : 92),
                arrived: arrived,
                delay: 0.26
            )
            .zIndex(2)

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Analytics & Reports", systemImage: "chart.xyaxis.line")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("+24%")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.65), in: Capsule())
                }

                // Animated colorful bar chart + overlay line
                ZStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: 12) {
                        reportBar(height: 54, label: "Mon", colors: [.yellow, .orange])
                        reportBar(height: 82, label: "Tue", colors: [.cyan, .blue])
                        reportBar(height: 66, label: "Wed", colors: [.pink, .purple])
                        reportBar(height: 102, label: "Thu", colors: [.mint, .teal])
                        reportBar(height: 90, label: "Fri", colors: [.yellow, .pink])
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 122, alignment: .bottom)

                    ReportTrendLineShape()
                        .trim(from: 0, to: chartProgress)
                        .stroke(
                            Color.white,
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                        )
                        .frame(height: 90)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 22)
                        .shadow(color: .white.opacity(0.6), radius: 5)
                }

                HStack(spacing: 10) {
                    Label("Excel .xlsx", systemImage: "tablecells.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(.white.opacity(0.18), in: Capsule())

                    Label("PDF Labels", systemImage: "qrcode")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(.white.opacity(0.18), in: Capsule())
                }
            }
            .padding(18)
            .frame(width: 288)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(.white.opacity(0.45), lineWidth: 1.2)
            }
            .shadow(color: .black.opacity(0.24), radius: 22, x: 0, y: 12)
        }
    }

    private func reportBar(height: CGFloat, label: String, colors: [Color]) -> some View {
        VStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                .frame(width: 30, height: max(8, height * chartProgress))
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
        }
    }

    // MARK: 4. App Logo Showcase + Orbiting Crafting Tools

    private var logoHero: some View {
        ZStack {
            // Rotating prismatic outer halo
            Circle()
                .strokeBorder(
                    AngularGradient(
                        colors: [.cyan, .pink, .yellow, .mint, .purple, .cyan],
                        center: .center
                    ),
                    lineWidth: 4
                )
                .frame(width: 230, height: 230)
                .rotationEffect(.degrees(ringRotation))
                .opacity(arrived ? 0.85 : 0)
                .scaleEffect(arrived ? (ambientPhase ? 1.04 : 0.98) : 0.65)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [.white.opacity(0.32), .clear],
                        center: .center,
                        startRadius: 20,
                        endRadius: 130
                    )
                )
                .frame(width: 250, height: 250)
                .scaleEffect(ambientPhase ? 1.08 : 0.92)

            // 6 colorful crafting tools orbiting the Crafto App Logo
            FloatingCraftToolBadge(
                systemName: "paintbrush.pointed.fill",
                colors: [.pink, .red],
                size: 46,
                rotation: ambientPhase ? -14 : 4,
                offset: CGSize(width: -116, height: ambientPhase ? -82 : -70),
                arrived: arrived,
                delay: 0.10
            )
            FloatingCraftToolBadge(
                systemName: "paintpalette.fill",
                colors: [.orange, .yellow],
                size: 48,
                rotation: ambientPhase ? 14 : -4,
                offset: CGSize(width: 118, height: ambientPhase ? -76 : -88),
                arrived: arrived,
                delay: 0.16
            )
            FloatingCraftToolBadge(
                systemName: "scissors",
                colors: [.mint, .teal],
                size: 44,
                rotation: ambientPhase ? -18 : -6,
                offset: CGSize(width: -124, height: ambientPhase ? 34 : 22),
                arrived: arrived,
                delay: 0.22
            )
            FloatingCraftToolBadge(
                systemName: "pencil.and.ruler.fill",
                colors: [.cyan, .blue],
                size: 46,
                rotation: ambientPhase ? 14 : 2,
                offset: CGSize(width: 122, height: ambientPhase ? 40 : 28),
                arrived: arrived,
                delay: 0.28
            )
            FloatingCraftToolBadge(
                systemName: "swatchpalette.fill",
                colors: [.purple, .pink],
                size: 44,
                rotation: ambientPhase ? -10 : 6,
                offset: CGSize(width: -66, height: ambientPhase ? 118 : 108),
                arrived: arrived,
                delay: 0.34
            )
            FloatingCraftToolBadge(
                systemName: "sparkles",
                colors: [.yellow, .orange],
                size: 44,
                rotation: ambientPhase ? 12 : -8,
                offset: CGSize(width: 68, height: ambientPhase ? 114 : 124),
                arrived: arrived,
                delay: 0.40
            )

            // Central Crafto Logo Badge
            VStack(spacing: 12) {
                CraftStockLogoView(badgeSize: 108, showTitle: false)
                    .scaleEffect(ambientPhase ? 1.04 : 0.98)

                Text("Art & Craft Inventory")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.20), in: Capsule())
            }
            .scaleEffect(arrived ? 1.0 : 0.55)
        }
    }
}

// MARK: - Helper Components

private struct FloatingCraftToolBadge: View {
    let systemName: String
    let colors: [Color]
    let size: CGFloat
    let rotation: Double
    let offset: CGSize
    let arrived: Bool
    let delay: Double

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size, height: size)
                .overlay {
                    RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                        .strokeBorder(.white.opacity(0.60), lineWidth: 1.2)
                }
                .shadow(color: colors.first?.opacity(0.45) ?? .black.opacity(0.25), radius: 10, x: 0, y: 5)

            Image(systemName: systemName)
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundStyle(.white)
        }
        .rotationEffect(.degrees(rotation))
        .scaleEffect(arrived ? 1.0 : 0.25)
        .opacity(arrived ? 1.0 : 0)
        .offset(offset)
        .animation(.spring(response: 0.62, dampingFraction: 0.68).delay(delay), value: arrived)
    }
}

private struct ReportTrendLineShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let pts = [
            CGPoint(x: rect.minX, y: rect.maxY * 0.82),
            CGPoint(x: rect.width * 0.25, y: rect.maxY * 0.45),
            CGPoint(x: rect.width * 0.50, y: rect.maxY * 0.62),
            CGPoint(x: rect.width * 0.75, y: rect.maxY * 0.14),
            CGPoint(x: rect.maxX, y: rect.maxY * 0.26)
        ]
        guard let first = pts.first else { return path }
        path.move(to: first)
        for pt in pts.dropFirst() {
            path.addLine(to: pt)
        }
        return path
    }
}

#Preview {
    OnboardingIntroView {}
}
