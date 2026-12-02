import SwiftUI

struct EmptySelectionView: View {
    let onImport: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Выберите курс", systemImage: "play.rectangle")
        } description: {
            Text("Импортируйте ZIP-пакет SCORM, AICC, xAPI или cmi5 и откройте его из библиотеки.")
        } actions: {
            Button {
                onImport()
            } label: {
                Label("Открыть ZIP", systemImage: "folder")
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
