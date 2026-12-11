import Foundation

enum AppTheme: String, CaseIterable, Identifiable {
    case dark
    case light

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: return appLocalized("Karanlık")
        case .light: return appLocalized("Aydınlık")
        }
    }

    var icon: String {
        switch self {
        case .dark: return "moon.stars.fill"
        case .light: return "sun.max.fill"
        }
    }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case tr
    case en
    case de

    var id: String { rawValue }

    var localeIdentifier: String {
        switch self {
        case .tr: return "tr_TR"
        case .en: return "en_US"
        case .de: return "de_DE"
        }
    }

    var title: String {
        switch self {
        case .tr: return "Türkçe"
        case .en: return "English"
        case .de: return "Deutsch"
        }
    }
}

func appLocalized(_ key: String, _ arguments: CVarArg...) -> String {
    let code = UserDefaults.standard.string(forKey: "appLanguage") ?? AppLanguage.tr.rawValue
    let localizedBundle: Bundle = {
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path)
        else { return .main }
        return bundle
    }()
    let format = localizedBundle.localizedString(forKey: key, value: key, table: nil)
    guard !arguments.isEmpty else { return format }
    let locale = Locale(identifier: AppLanguage(rawValue: code)?.localeIdentifier ?? "tr_TR")
    return String(format: format, locale: locale, arguments: arguments)
}

var currentAppLocale: Locale {
    let code = UserDefaults.standard.string(forKey: "appLanguage") ?? AppLanguage.tr.rawValue
    return Locale(identifier: AppLanguage(rawValue: code)?.localeIdentifier ?? "tr_TR")
}

extension Date {
    func appFormatted(dateStyle: DateFormatter.Style = .medium, timeStyle: DateFormatter.Style = .none) -> String {
        let formatter = DateFormatter()
        formatter.locale = currentAppLocale
        formatter.dateStyle = dateStyle
        formatter.timeStyle = timeStyle
        return formatter.string(from: self)
    }
}
