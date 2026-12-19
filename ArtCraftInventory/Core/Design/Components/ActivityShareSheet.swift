import SwiftUI
import UIKit

/// Reliable UIKit-backed share sheet wrapper that works inside cards, scroll views, and menus.
struct ActivityShareSheet: UIViewControllerRepresentable {
    private enum Payload {
        case text(String)
        case fileURL(URL)
    }

    private let payload: Payload
    private let subject: String?

    init(text: String, subject: String? = nil) {
        self.payload = .text(text)
        self.subject = subject
    }

    init(fileURL: URL, subject: String? = nil) {
        self.payload = .fileURL(fileURL)
        self.subject = subject
    }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let items: [Any]
        switch payload {
        case .text(let text):
            items = [ShareTextItemSource(text: text, subject: subject)]
        case .fileURL(let fileURL):
            items = [fileURL]
        }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let subject, !subject.isEmpty {
            controller.setValue(subject, forKey: "subject")
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private final class ShareTextItemSource: NSObject, UIActivityItemSource {
    let text: String
    let subject: String?

    init(text: String, subject: String?) {
        self.text = text
        self.subject = subject
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        text
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        text
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        subject ?? ""
    }
}
