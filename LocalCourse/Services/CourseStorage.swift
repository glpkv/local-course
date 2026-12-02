import Foundation

final class CourseStorage: @unchecked Sendable {
    static let shared = CourseStorage()

    let rootURL: URL
    let coursesURL: URL

    var libraryMetadataURL: URL {
        rootURL.appendingPathComponent("library.json")
    }

    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let applicationSupport = try! fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        rootURL = applicationSupport.appendingPathComponent("Local Course", isDirectory: true)
        coursesURL = rootURL.appendingPathComponent("Courses", isDirectory: true)
        try? fileManager.createDirectory(at: coursesURL, withIntermediateDirectories: true)
    }

    func courseDirectory(for course: Course) -> URL {
        coursesURL.appendingPathComponent(course.directoryName, isDirectory: true)
    }

    func extractedDirectory(for course: Course) -> URL {
        courseDirectory(for: course).appendingPathComponent("Extracted", isDirectory: true)
    }

    func metadataURL(for courseDirectoryName: String) -> URL {
        coursesURL
            .appendingPathComponent(courseDirectoryName, isDirectory: true)
            .appendingPathComponent("course.json")
    }

    func metadataURL(for course: Course) -> URL {
        metadataURL(for: course.directoryName)
    }

    func runtimeURL(for course: Course) -> URL {
        courseDirectory(for: course).appendingPathComponent("runtime.json")
    }

    func notesURL(for course: Course) -> URL {
        courseDirectory(for: course).appendingPathComponent("notes.json")
    }

    func notesMarkdownURL(for course: Course) -> URL {
        courseDirectory(for: course).appendingPathComponent("notes.md")
    }
}
