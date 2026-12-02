import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#endif

struct ContentView: View {
    @StateObject private var library = CourseLibraryStore()
    @StateObject private var runtime = SCORMRuntimeController()
    @StateObject private var notes = CourseNotesController()

    @State private var isImporterPresented = false
    @State private var reloadToken = UUID()
    @State private var previewMode = CoursePreviewMode.web
    #if os(macOS) && !APPSTORE
    @AppStorage("browserProfile") private var browserProfile = BrowserProfile.chromium
    #else
    @State private var browserProfile = BrowserProfile.safari
    #endif
    @State private var isPlayerExpanded = false
    #if os(iOS)
    @State private var isSettingsPresented = false
    #endif

    private var selectedCourse: Course? {
        library.course(with: library.selectedCourseID)
    }

    var body: some View {
        rootContent
            .fileImporter(
                isPresented: $isImporterPresented,
                allowedContentTypes: [.zip],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    library.importCourses(from: urls)
                case .failure(let error):
                    library.errorMessage = error.localizedDescription
                }
            }
            .onChange(of: selectedCourse?.id, initial: true) {
                runtime.load(for: selectedCourse)
                notes.load(for: selectedCourse)
                if selectedCourse == nil {
                    isPlayerExpanded = false
                }
            }
            #if os(iOS)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isSettingsPresented = true
                    } label: {
                        Label("Настройки", systemImage: "gearshape")
                    }
                    .labelStyle(.iconOnly)
                }
            }
            .sheet(isPresented: $isSettingsPresented) {
                AppSettingsView()
            }
            #endif
    }

    @ViewBuilder
    private var rootContent: some View {
        if isPlayerExpanded, let selectedCourse {
            CoursePlayerView(
                course: selectedCourse,
                runtime: runtime,
                reloadToken: reloadToken,
                previewMode: $previewMode,
                browserProfile: $browserProfile,
                isExpanded: true,
                onReload: reloadCourse,
                onResetRuntime: { resetRuntime(for: selectedCourse) },
                onToggleExpanded: togglePlayerExpanded
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            navigationContent
        }
    }

    private var navigationContent: some View {
        NavigationSplitView {
            CourseSidebarView(
                library: library,
                isImporterPresented: $isImporterPresented
            )
            .navigationSplitViewColumnWidth(min: 260, ideal: 300)
        } detail: {
            if let selectedCourse {
                CourseWorkspaceView(
                    course: selectedCourse,
                    runtime: runtime,
                    notes: notes,
                    reloadToken: $reloadToken,
                    previewMode: $previewMode,
                    browserProfile: $browserProfile,
                    onReload: reloadCourse,
                    onResetRuntime: { resetRuntime(for: selectedCourse) },
                    onToggleExpanded: togglePlayerExpanded
                )
            } else {
                EmptySelectionView {
                    isImporterPresented = true
                }
            }
        }
    }

    private func reloadCourse() {
        reloadToken = UUID()
    }

    private func resetRuntime(for course: Course) {
        runtime.reset(for: course)
        reloadCourse()
    }

    private func togglePlayerExpanded() {
        let shouldExpand = !isPlayerExpanded
        isPlayerExpanded = shouldExpand

        #if os(macOS)
        DispatchQueue.main.async {
            guard let window = NSApplication.shared.keyWindow
                ?? NSApplication.shared.windows.first(where: { $0.isVisible }) else {
                return
            }
            let isFullScreen = window.styleMask.contains(.fullScreen)
            if isFullScreen != shouldExpand {
                window.toggleFullScreen(nil)
            }
        }
        #endif
    }
}
