import Foundation

enum AppAccountMode: String, CaseIterable, Identifiable {
    case personal
    case business

    var id: String { rawValue }

    var title: String {
        switch self {
        case .personal: return appLocalized("Bireysel Cüzdan")
        case .business: return appLocalized("Ticari Cüzdan")
        }
    }

    var shortTitle: String {
        switch self {
        case .personal: return appLocalized("Bireysel")
        case .business: return appLocalized("Ticari")
        }
    }

    var icon: String {
        switch self {
        case .personal: return "person.crop.circle.fill"
        case .business: return "building.2.crop.circle.fill"
        }
    }
}

enum AppStorageKey {
    static let accountMode = "accountMode"
    static let hasCompletedOnboarding = "hasCompletedOnboarding"
}
