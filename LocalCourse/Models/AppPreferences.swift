import SwiftUI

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
        guard let path = Bundle.main.path(forResource: "en", ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            return key
        }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }

    static func diagnostic(_ message: String) -> String {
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
