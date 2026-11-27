import Foundation

extension Locale {
    /// Fixed English locale used for in-app formatting without altering system settings.
    static let appEnglish = Locale(identifier: "en_US")
}

extension Date {
    func englishFormatted(
        date: Date.FormatStyle.DateStyle,
        time: Date.FormatStyle.TimeStyle
    ) -> String {
        formatted(Date.FormatStyle(date: date, time: time).locale(.appEnglish))
    }
}
