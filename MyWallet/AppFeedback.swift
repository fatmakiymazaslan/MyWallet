import UIKit

extension Notification.Name {
    static let appSuccessMessage = Notification.Name("appSuccessMessage")
}

enum AppFeedback {
    static func success(_ message: String = appLocalized("Başarıyla kaydedildi.")) {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        NotificationCenter.default.post(name: .appSuccessMessage, object: message)
    }

    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
