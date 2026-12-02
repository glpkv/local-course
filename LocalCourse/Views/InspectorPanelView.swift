import SwiftUI

struct InspectorPanelView: View {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController
    @ObservedObject var notes: CourseNotesController

    @State private var selectedTab = InspectorTab.runtime

    var body: some View {
        VStack(spacing: 0) {
            Picker("Панель", selection: $selectedTab) {
                ForEach(InspectorTab.allCases) { tab in
                    Label(tab.title, systemImage: tab.systemImage)
                        .tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(12)

            Divider()

            switch selectedTab {
            case .runtime:
                RuntimeInspectorView(course: course, runtime: runtime)
            case .notes:
                NotesPanelView(course: course, runtime: runtime, notes: notes)
            }
        }
    }
}

private enum InspectorTab: String, CaseIterable, Identifiable {
    case runtime
    case notes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .runtime: "LMS"
        case .notes: AppLocalization.string("Заметки")
        }
    }

    var systemImage: String {
        switch self {
        case .runtime: "waveform.path.ecg"
        case .notes: "square.and.pencil"
        }
    }
}
