import Foundation

enum BrowserProfile: String, CaseIterable, Identifiable {
    case safari
    case chromium

    var id: String { rawValue }

    var title: String {
        switch self {
        case .safari:
            return "Safari"
        case .chromium:
            return "Chromium"
        }
    }

    var detail: String {
        switch self {
        case .safari:
            return AppLocalization.string("WebKit, системный движок")
        case .chromium:
            #if os(macOS) && !APPSTORE
            return AppLocalization.string("Blink/V8, встроенный CEF 150")
            #else
            return AppLocalization.string("Доступен только на macOS")
            #endif
        }
    }

    var systemImage: String {
        switch self {
        case .safari:
            return "safari"
        case .chromium:
            return "globe"
        }
    }

    static var availableCases: [BrowserProfile] {
        #if os(macOS) && !APPSTORE
        return [.safari, .chromium]
        #else
        return [.safari]
        #endif
    }
}
