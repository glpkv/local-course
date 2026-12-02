import SwiftUI
#if os(macOS)
import AppKit
#endif

struct NotesPanelView: View {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController
    @ObservedObject var notes: CourseNotesController

    @State private var screenOverride = ""

    private var currentScreen: String {
        let trimmedOverride = screenOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedOverride.isEmpty {
            return trimmedOverride
        }
        return runtime.state.currentLocation ?? ""
    }

    var body: some View {
        VStack(spacing: 0) {
            form
            Divider()
            notesList
        }
        .onChange(of: course.id, initial: true) {
            screenOverride = ""
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Новая заметка")
                .font(.headline)

            TextField(
                "Экран или слайд",
                text: $screenOverride,
                prompt: Text(runtime.state.currentLocation ?? AppLocalization.string("Экран/слайд"))
            )
                .textFieldStyle(.roundedBorder)

            TextEditor(text: $notes.draftText)
                .frame(minHeight: 96)
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.secondary.opacity(0.22))
                }

            HStack {
                Button {
                    notes.addNote(
                        for: course,
                        runtimeState: runtime.state,
                        screenOverride: currentScreen
                    )
                } label: {
                    Label("Добавить", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .disabled(notes.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Spacer()

                ShareLink(item: notes.markdownURL(for: course)) {
                    Label("Экспорт", systemImage: "square.and.arrow.up")
                }
                .labelStyle(.iconOnly)
                .help("Экспортировать Markdown с заметками")

                #if os(macOS)
                Button {
                    exportToProjectFolder()
                } label: {
                    Label("В папку проекта", systemImage: "folder.badge.plus")
                }
                .labelStyle(.iconOnly)
                .help("Экспортировать Markdown в выбранную папку проекта")

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([notes.markdownURL(for: course)])
                } label: {
                    Label("Показать файл", systemImage: "folder")
                }
                .labelStyle(.iconOnly)
                .help("Показать файл заметок")
                #endif
            }

            if let errorMessage = notes.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(12)
    }

    private var notesList: some View {
        List {
            if notes.notes.isEmpty {
                ContentUnavailableView(
                    "Заметок пока нет",
                    systemImage: "square.and.pencil",
                    description: Text("Опишите правку, и Local Course сохранит ее рядом с курсом.")
                )
            } else {
                ForEach(notes.notes) { note in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(note.screen?.isEmpty == false ? note.screen! : AppLocalization.string("Экран не указан"))
                                .font(.caption.monospaced().weight(.semibold))
                            Spacer()
                            Text(DateFormatter.localCourseDateTime.string(from: note.createdAt))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Text(note.text)
                            .font(.subheadline)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 5)
                }
            }
        }
    }

    #if os(macOS)
    private func exportToProjectFolder() {
        let panel = NSOpenPanel()
        panel.title = AppLocalization.string("Выберите папку проекта")
        panel.prompt = AppLocalization.string("Экспортировать")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        if panel.runModal() == .OK, let url = panel.url {
            notes.exportMarkdown(for: course, to: url)
        }
    }
    #endif
}
