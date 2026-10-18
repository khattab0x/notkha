import SwiftUI

/// Supported application languages.
enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case arabic = "ar"
    case kurdish = "ckb"

    var id: String { rawValue }

    var locale: Locale { self == .kurdish ? Locale(identifier: "ar") : Locale(identifier: rawValue) }
    var layoutDirection: LayoutDirection {
        self == .english ? .leftToRight : .rightToLeft
    }

    var displayName: LocalizedStringKey {
        switch self {
        case .english: return "English"
        case .arabic: return "Arabic"
        case .kurdish: return "Kurdish"
        }
    }
}

private struct AppLanguageKey: EnvironmentKey {
    static let defaultValue: AppLanguage = .arabic
}

extension EnvironmentValues {
    var appLanguage: AppLanguage {
        get { self[AppLanguageKey.self] }
        set { self[AppLanguageKey.self] = newValue }
    }
}

extension AppLanguage {
    /// Arabic and Kurdish (Sorani) both use Arabic-script text, so screens
    /// without a Kurdish translation fall back to the Arabic strings.
    static func usesArabicScript(_ code: String) -> Bool {
        code == AppLanguage.arabic.rawValue || code == AppLanguage.kurdish.rawValue
    }

    static func pick(_ code: String, en: String, ar: String, ku: String? = nil) -> String {
        switch AppLanguage(rawValue: code) ?? .english {
        case .english: return en
        case .arabic: return ar
        case .kurdish: return ku ?? ar
        }
    }
}
