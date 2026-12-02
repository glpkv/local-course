import SwiftUI

@main
struct LocalCourseApp: App {
    @AppStorage(AppLanguage.storageKey) private var languageRawValue = AppLanguage.english.rawValue
    @AppStorage(AppAppearance.storageKey) private var appearanceRawValue = AppAppearance.system.rawValue

    private var language: AppLanguage {
        AppLanguage(rawValue: languageRawValue) ?? .english
    }

    private var appearance: AppAppearance {
        AppAppearance(rawValue: appearanceRawValue) ?? .system
    }

    var body: some Scene {
        #if os(macOS)
        WindowGroup {
            appContent
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .appSettings) {
                SettingsLink {
                    Text(language == .russian ? "Настройки..." : "Settings...")
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }

        Settings {
            AppSettingsView()
                .environment(\.locale, language.locale)
                .preferredColorScheme(appearance.colorScheme)
        }
        #else
        WindowGroup {
            appContent
        }
        #endif
    }

    private var appContent: some View {
        ContentView()
            .id(languageRawValue)
            .environment(\.locale, language.locale)
            .preferredColorScheme(appearance.colorScheme)
    }
}
