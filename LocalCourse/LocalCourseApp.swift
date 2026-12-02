import SwiftUI

@main
struct LocalCourseApp: App {
    @AppStorage(AppAppearance.storageKey) private var appearanceRawValue = AppAppearance.system.rawValue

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
                    Text("Settings...")
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }

        Settings {
            AppSettingsView()
                .environment(\.locale, Locale(identifier: "en"))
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
            .environment(\.locale, Locale(identifier: "en"))
            .preferredColorScheme(appearance.colorScheme)
    }
}
