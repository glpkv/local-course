import Foundation
import SwiftUI

@MainActor
final class CourseLibraryStore: ObservableObject {
    @Published private(set) var courses: [Course] = []
    @Published private(set) var folders: [CourseFolder] = []
    @Published var selectedCourseID: Course.ID?
    @Published var isImporting = false
    @Published var errorMessage: String?

    private let storage: CourseStorage
    private let importer: CourseImporter
    private let fileManager: FileManager

    init(
        storage: CourseStorage = .shared,
        importer: CourseImporter = CourseImporter(),
        fileManager: FileManager = .default
    ) {
        self.storage = storage
        self.importer = importer
        self.fileManager = fileManager
        load()
    }

    func load() {
        do {
            try fileManager.createDirectory(at: storage.coursesURL, withIntermediateDirectories: true)
            loadFolders()
            let directories = try fileManager.contentsOfDirectory(
                at: storage.coursesURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )

            let validFolderIDs = Set(folders.map(\.id))
            let loadedCourses = directories.compactMap { directory -> Course? in
                let metadataURL = directory.appendingPathComponent("course.json")
                guard let data = try? Data(contentsOf: metadataURL) else {
                    return nil
                }
                guard var course = try? JSONDecoder.localCourse.decode(Course.self, from: data) else {
                    return nil
                }

                var needsSave = containsLegacyActivityFields(in: data)
                if let folderID = course.folderID, !validFolderIDs.contains(folderID) {
                    course.folderID = nil
                    needsSave = true
                }

                let expectsIMSManifest = course.detectedStandard == .scorm12
                    || course.detectedStandard == .scorm2004
                if course.standard == nil
                    || (expectsIMSManifest && (
                        course.manifestMetadata == nil
                        || course.manifestMetadata?.attributeValues == nil
                        || course.scormVersionHint == nil
                    )) {
                    let extractedRoot = storage.extractedDirectory(for: course)
                    if let launchInfo = try? ManifestParser.resolveLaunchInfo(in: extractedRoot) {
                        course.manifestMetadata = launchInfo.manifestMetadata
                        course.scormVersionHint = launchInfo.scormVersionHint ?? course.scormVersionHint
                        course.standard = launchInfo.standard
                        course.protocolMetadata = launchInfo.protocolMetadata
                        needsSave = true
                    }
                }

                if needsSave {
                    try? JSONEncoder.localCourse.encode(course).write(to: metadataURL, options: .atomic)
                }
                return course
            }

            courses = loadedCourses.sorted {
                let titleOrder = $0.displayTitle.localizedStandardCompare($1.displayTitle)
                if titleOrder == .orderedSame {
                    return $0.id.uuidString < $1.id.uuidString
                }
                return titleOrder == .orderedAscending
            }
            if let selectedCourseID, !courses.contains(where: { $0.id == selectedCourseID }) {
                self.selectedCourseID = courses.first?.id
            } else if selectedCourseID == nil {
                selectedCourseID = courses.first?.id
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func course(with id: Course.ID?) -> Course? {
        guard let id else {
            return nil
        }
        return courses.first { $0.id == id }
    }

    func courses(in folderID: CourseFolder.ID?) -> [Course] {
        courses.filter { $0.folderID == folderID }
    }

    func importCourses(from urls: [URL], into folderID: CourseFolder.ID? = nil) {
        guard !urls.isEmpty else {
            return
        }

        isImporting = true
        errorMessage = nil

        Task {
            var imported: [Course] = []
            var errors: [String] = []

            for url in urls {
                do {
                    var course = try await importer.importCourse(from: url)
                    course.folderID = folderID
                    try JSONEncoder.localCourse.encode(course).write(
                        to: storage.metadataURL(for: course),
                        options: .atomic
                    )
                    imported.append(course)
                } catch {
                    errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }

            load()
            if let last = imported.last {
                selectedCourseID = last.id
            }
            isImporting = false
            errorMessage = errors.isEmpty ? nil : errors.joined(separator: "\n")
        }
    }

    @discardableResult
    func createFolder(named proposedName: String) -> CourseFolder? {
        let name = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = AppLocalization.string("Введите название папки.")
            return nil
        }
        guard !folders.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            errorMessage = AppLocalization.string("Папка с таким названием уже существует.")
            return nil
        }

        let folder = CourseFolder(name: name)
        folders.append(folder)
        sortFolders()
        saveFolders()
        return folder
    }

    func rename(_ folder: CourseFolder, to proposedName: String) {
        let name = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = AppLocalization.string("Введите название папки.")
            return
        }
        guard !folders.contains(where: {
            $0.id != folder.id && $0.name.caseInsensitiveCompare(name) == .orderedSame
        }) else {
            errorMessage = AppLocalization.string("Папка с таким названием уже существует.")
            return
        }
        guard let index = folders.firstIndex(where: { $0.id == folder.id }) else { return }

        folders[index].name = name
        sortFolders()
        saveFolders()
    }

    func delete(_ folder: CourseFolder) {
        let coursesToMove = courses.filter { $0.folderID == folder.id }
        for course in coursesToMove {
            move(course, to: nil)
        }
        folders.removeAll { $0.id == folder.id }
        saveFolders()
    }

    func move(_ course: Course, to folderID: CourseFolder.ID?) {
        guard folderID == nil || folders.contains(where: { $0.id == folderID }) else { return }
        guard let index = courses.firstIndex(where: { $0.id == course.id }) else { return }

        var updated = courses[index]
        updated.folderID = folderID
        courses[index] = updated
        try? JSONEncoder.localCourse.encode(updated).write(
            to: storage.metadataURL(for: updated),
            options: .atomic
        )
    }

    func delete(_ course: Course) {
        try? fileManager.removeItem(at: storage.courseDirectory(for: course))
        if selectedCourseID == course.id {
            selectedCourseID = nil
        }
        load()
    }

    private func loadFolders() {
        guard let data = try? Data(contentsOf: storage.libraryMetadataURL),
              let metadata = try? JSONDecoder.localCourse.decode(CourseLibraryMetadata.self, from: data) else {
            folders = []
            return
        }
        folders = metadata.folders
        sortFolders()
    }

    private func saveFolders() {
        do {
            let data = try JSONEncoder.localCourse.encode(CourseLibraryMetadata(folders: folders))
            try data.write(to: storage.libraryMetadataURL, options: .atomic)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func sortFolders() {
        folders.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func containsLegacyActivityFields(in data: Data) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        return object["importedAt"] != nil || object["lastOpenedAt"] != nil
    }
}
