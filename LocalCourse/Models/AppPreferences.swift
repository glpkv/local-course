import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    static let storageKey = "interfaceLanguage"

    case russian = "ru"
    case english = "en"

    var id: String { rawValue }

    var locale: Locale {
        Locale(identifier: rawValue)
    }

    static var current: AppLanguage {
        guard let rawValue = UserDefaults.standard.string(forKey: storageKey) else {
            return .english
        }
        return AppLanguage(rawValue: rawValue) ?? .english
    }
}

enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    static let storageKey = "appAppearance"

    case system
    case light
    case dark

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            nil
        case .light:
            .light
        case .dark:
            .dark
        }
    }
}

enum AppLocalization {
    static func string(_ key: String) -> String {
        let language = AppLanguage.current
        guard language != .russian,
              let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            return key
        }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }

    static func diagnostic(_ message: String) -> String {
        guard AppLanguage.current == .english else {
            return message
        }

        let directTranslation = string(message)
        if directTranslation != message {
            return directTranslation
        }

        let templates = [
            ("Неизвестная HACP-команда: ", "Неизвестная HACP-команда: %@"),
            ("X-Experience-API-Version отсутствует или не поддерживается: ", "X-Experience-API-Version отсутствует или не поддерживается: %@"),
            ("LRS resource не поддерживается: ", "LRS resource не поддерживается: %@"),
            ("cmi5 verb отправлен повторно: ", "cmi5 verb отправлен повторно: %@")
        ]

        for (prefix, template) in templates where message.hasPrefix(prefix) {
            let value = String(message.dropFirst(prefix.count))
            let localizedValue = value == "пусто" ? string("пусто") : value
            return String(format: string(template), localizedValue)
        }

        return message
    }
}
