import SwiftUI

/// Titled card container used to group related form fields.
struct FormCard<Content: View>: View {
    private let title: String
    private let systemImage: String
    private let content: Content

    init(title: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .foregroundStyle(Theme.primary)
            content
        }
        .cardStyle()
    }
}
