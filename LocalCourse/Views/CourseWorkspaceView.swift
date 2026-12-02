import SwiftUI

struct CourseWorkspaceView: View {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController
    @ObservedObject var notes: CourseNotesController
    @Binding var reloadToken: UUID
    @Binding var previewMode: CoursePreviewMode
    @Binding var browserProfile: BrowserProfile
    let onReload: () -> Void
    let onResetRuntime: () -> Void
    let onToggleExpanded: () -> Void

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    var body: some View {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            compactLayout
        } else {
            regularLayout
        }
        #else
        regularLayout
        #endif
    }

    private var regularLayout: some View {
        HStack(spacing: 0) {
            CoursePlayerView(
                course: course,
                runtime: runtime,
                reloadToken: reloadToken,
                previewMode: $previewMode,
                browserProfile: $browserProfile,
                isExpanded: false,
                onReload: onReload,
                onResetRuntime: onResetRuntime,
                onToggleExpanded: onToggleExpanded
            )
            .frame(minWidth: 520)

            Divider()

            InspectorPanelView(course: course, runtime: runtime, notes: notes)
                .frame(width: 380)
        }
    }

    private var compactLayout: some View {
        TabView {
            CoursePlayerView(
                course: course,
                runtime: runtime,
                reloadToken: reloadToken,
                previewMode: $previewMode,
                browserProfile: $browserProfile,
                isExpanded: false,
                onReload: onReload,
                onResetRuntime: onResetRuntime,
                onToggleExpanded: onToggleExpanded
            )
            .tabItem {
                Label("Курс", systemImage: "play.rectangle")
            }

            RuntimeInspectorView(course: course, runtime: runtime)
                .tabItem {
                    Label("LMS", systemImage: "waveform.path.ecg")
                }

            NotesPanelView(course: course, runtime: runtime, notes: notes)
                .tabItem {
                    Label("Заметки", systemImage: "square.and.pencil")
                }
        }
    }
}
