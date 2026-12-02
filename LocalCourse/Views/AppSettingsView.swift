import SwiftUI

struct AppSettingsView: View {
    @AppStorage(AppAppearance.storageKey) private var appearanceRawValue = AppAppearance.system.rawValue

    #if os(iOS)
    @Environment(\.dismiss) private var dismiss
    #endif

    var body: some View {
        #if os(macOS)
        settingsForm
            .formStyle(.grouped)
            .frame(width: 460, height: 210)
            .padding(.vertical, 8)
        #else
        NavigationStack {
            settingsForm
                .navigationTitle("Настройки")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") {
                            dismiss()
                        }
                    }
                }
        }
        #endif
    }

    private var settingsForm: some View {
        Form {
            Section {
                Picker("Оформление", selection: $appearanceRawValue) {
                    Label("Системная", systemImage: "circle.lefthalf.filled")
                        .tag(AppAppearance.system.rawValue)
                    Label("Светлая", systemImage: "sun.max")
                        .tag(AppAppearance.light.rawValue)
                    Label("Тёмная", systemImage: "moon")
                        .tag(AppAppearance.dark.rawValue)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Тема")
            } footer: {
                Text("Системная тема следует настройкам оформления устройства.")
            }
        }
    }
}
