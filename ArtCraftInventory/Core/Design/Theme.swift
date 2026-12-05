import SwiftUI
import UIKit

/// Central CraftStock design tokens: soft pastel lavender-white surfaces with blue and purple accents.
enum Theme {
    static let primary = Color(red: 0.36, green: 0.34, blue: 0.94)
    static let blueAccent = Color(red: 0.19, green: 0.44, blue: 0.99)
    static let purpleAccent = Color(red: 0.52, green: 0.31, blue: 0.96)
    static let coral = Color(red: 0.96, green: 0.37, blue: 0.45)
    static let teal = Color(red: 0.13, green: 0.71, blue: 0.79)
    static let amber = Color(red: 0.96, green: 0.58, blue: 0.14)

    static let primaryGradient = LinearGradient(
        colors: [blueAccent, purpleAccent],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let heroGradient = LinearGradient(
        colors: [
            Color(red: 0.18, green: 0.33, blue: 0.90),
            Color(red: 0.45, green: 0.30, blue: 0.92),
            Color(red: 0.62, green: 0.38, blue: 0.96)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let screenBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.08, green: 0.08, blue: 0.12, alpha: 1)
            : UIColor(red: 0.955, green: 0.952, blue: 0.988, alpha: 1)
    })

    static let cardBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.13, green: 0.13, blue: 0.18, alpha: 0.72)
            : UIColor(white: 1.0, alpha: 0.72)
    })

    static let glassTint = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.16, green: 0.16, blue: 0.24, alpha: 0.36)
            : UIColor(white: 1.0, alpha: 0.42)
    })

    static let glassInputFill = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.07)
            : UIColor(white: 1.0, alpha: 0.56)
    })

    static func glassBorderGradient(highlight: Color? = nil) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(highlight == nil ? 0.68 : 0.72),
                (highlight ?? primary).opacity(highlight == nil ? 0.14 : 0.34)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static let lavenderSurface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.19, green: 0.18, blue: 0.28, alpha: 0.78)
            : UIColor(red: 0.935, green: 0.925, blue: 0.992, alpha: 0.78)
    })

    static let cardShadow = Color(red: 0.22, green: 0.20, blue: 0.48).opacity(0.10)
    static let cornerRadius: CGFloat = 20
}
