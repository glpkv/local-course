import Foundation

@MainActor
final class CourseNotesController: ObservableObject {
    @Published private(set) var notes: [CourseNote] = []
    @Published var draftText = ""
    @Published var errorMessage: String?

    private let storage: CourseStorage
    private var activeCourse: Course?

    init(storage: CourseStorage = .shared) {
        self.storage = storage
    }

    func load(for course: Course?) {
        guard let course else {
            activeCourse = nil
            notes = []
            draftText = ""
            return
        }

        activeCourse = course
        do {
            let notesURL = storage.notesURL(for: course)
            guard FileManager.default.fileExists(atPath: notesURL.path) else {
                notes = []
                return
            }
            let data = try Data(contentsOf: notesURL)
            notes = try JSONDecoder.localCourse.decode([CourseNote].self, from: data)
                .sorted { $0.createdAt > $1.createdAt }
        } catch {
            errorMessage = error.localizedDescription
            notes = []
        }
    }

    func addNote(for course: Course, runtimeState: SCORMRuntimeState, screenOverride: String?) {
        let trimmedText = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            return
        }

        let trimmedScreen = screenOverride?.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = CourseNote(
            courseID: course.id,
            courseTitle: course.displayTitle,
            screen: trimmedScreen?.isEmpty == false ? trimmedScreen : runtimeState.currentLocation,
            text: trimmedText,
            statusSnapshot: runtimeState.noteSnapshot
        )

        notes.insert(note, at: 0)
        draftText = ""
        save(for: course)
    }

    func markdownURL(for course: Course) -> URL {
        storage.notesMarkdownURL(for: course)
    }

    #if os(macOS)
    func exportMarkdown(for course: Course, to directory: URL) {
        do {
            let fileName = "\(course.displayTitle.safeFileName)-notes.md"
            let destinationURL = directory.appendingPathComponent(fileName)
            let markdown = markdown(for: course, notes: notes.sorted { $0.createdAt > $1.createdAt })

            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }

            try markdown.write(to: destinationURL, atomically: true, encoding: .utf8)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    #endif

    private func save(for course: Course) {
        do {
            let sortedNotes = notes.sorted { $0.createdAt > $1.createdAt }
            let data = try JSONEncoder.localCourse.encode(sortedNotes)
            try data.write(to: storage.notesURL(for: course), options: .atomic)
            try markdown(for: course, notes: sortedNotes).write(
                to: storage.notesMarkdownURL(for: course),
                atomically: true,
                encoding: .utf8
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func markdown(for course: Course, notes: [CourseNote]) -> String {
        var result = "# \(AppLocalization.string("Заметки по курсу")): \(course.displayTitle)\n\n"
        result += "- \(AppLocalization.string("Исходный архив")): \(course.originalFileName)\n"
        result += "- \(AppLocalization.string("ID курса")): \(course.id.uuidString)\n\n"

        if notes.isEmpty {
            result += "\(AppLocalization.string("Заметок пока нет."))\n"
            return result
        }

        for note in notes {
            result += "## \(DateFormatter.localCourseDateTime.string(from: note.createdAt))\n\n"
            result += "- \(AppLocalization.string("Экран/слайд")): \(note.screen?.isEmpty == false ? note.screen! : AppLocalization.string("Не указан"))\n"
            if !note.statusSnapshot.isEmpty {
                result += "- \(AppLocalization.string("LMS/LRS-данные")):\n"
                for key in note.statusSnapshot.keys.sorted() {
                    result += "  - `\(key)`: \(note.statusSnapshot[key] ?? "")\n"
                }
            }
            result += "\n\(note.text)\n\n"
        }

        return result
    }
}

private extension String {
    var safeFileName: String {
        let forbidden = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let components = self.components(separatedBy: forbidden)
        let joined = components.joined(separator: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? "course" : joined
    }
}

extension DateFormatter {
    static var localCourseDateTime: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }
}
