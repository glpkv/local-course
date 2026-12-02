import SwiftUI

struct CoursePlayerView: View {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController
    let reloadToken: UUID
    @Binding var previewMode: CoursePreviewMode
    @Binding var browserProfile: BrowserProfile
    let isExpanded: Bool
    let onReload: () -> Void
    let onResetRuntime: () -> Void
    let onToggleExpanded: () -> Void

    @State private var isResetConfirmationPresented = false

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            CoursePreviewSurface(
                course: course,
                runtime: runtime,
                reloadToken: reloadToken,
                previewMode: previewMode,
                browserProfile: browserProfile
            )
        }
        .navigationTitle(course.displayTitle)
        .confirmationDialog(
            "Очистить прогресс курса?",
            isPresented: $isResetConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Очистить прогресс", role: .destructive) {
                onResetRuntime()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("LMS/LRS-состояние и сохраненная позиция этого курса будут удалены.")
        }
    }

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(course.displayTitle)
                        .font(.headline)
                        .lineLimit(1)
                    Text(course.launchRelativePath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)
            }

            HStack(spacing: 8) {
                Menu {
                    ForEach(BrowserProfile.availableCases) { profile in
                        Button {
                            browserProfile = profile
                        } label: {
                            Label(
                                "\(profile.title) - \(profile.detail)",
                                systemImage: browserProfile == profile ? "checkmark" : profile.systemImage
                            )
                        }
                    }
                } label: {
                    Label(
                        "\(AppLocalization.string("Движок")) \(browserProfile.title)",
                        systemImage: browserProfile.systemImage
                    )
                }
                .labelStyle(.iconOnly)
                .help(
                    "\(AppLocalization.string("Движок браузера")): \(browserProfile.title). \(browserProfile.detail)"
                )
                .accessibilityLabel(
                    "\(AppLocalization.string("Движок браузера")): \(browserProfile.title)"
                )

                Picker("Размер экрана", selection: $previewMode) {
                    ForEach(CoursePreviewMode.allCases) { mode in
                        Label(mode.title, systemImage: mode.systemImage)
                            .labelStyle(.iconOnly)
                            .help(mode.title)
                            .tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 280)
                .accessibilityLabel("Режим предпросмотра")

                Spacer(minLength: 4)

                Button {
                    onReload()
                } label: {
                    Label("Перезагрузить страницу", systemImage: "arrow.clockwise")
                }
                .labelStyle(.iconOnly)
                .help("Перезагрузить страницу курса")
                .keyboardShortcut("r", modifiers: .command)

                Button(role: .destructive) {
                    isResetConfirmationPresented = true
                } label: {
                    Label("Очистить прогресс", systemImage: "eraser")
                }
                .labelStyle(.iconOnly)
                .help("Очистить LMS/LRS-прогресс")

                Divider()
                    .frame(height: 20)

                Button {
                    onToggleExpanded()
                } label: {
                    Label(
                        isExpanded ? "Вернуться в рабочее окно" : "Открыть на весь экран",
                        systemImage: isExpanded
                            ? "arrow.down.right.and.arrow.up.left"
                            : "arrow.up.left.and.arrow.down.right"
                    )
                }
                .labelStyle(.iconOnly)
                .help(isExpanded ? "Вернуться в рабочее окно" : "Открыть курс на весь экран")
                .keyboardShortcut("f", modifiers: [.control, .command])
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
