import Foundation
import ZIPFoundation

final class CourseImporter: @unchecked Sendable {
    private let storage: CourseStorage
    private let fileManager: FileManager

    init(storage: CourseStorage = .shared, fileManager: FileManager = .default) {
        self.storage = storage
        self.fileManager = fileManager
    }

    func importCourse(from sourceURL: URL) async throws -> Course {
        try await Task.detached(priority: .userInitiated) {
            let didAccess = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    sourceURL.stopAccessingSecurityScopedResource()
                }
            }

            let courseID = UUID()
            let directoryName = courseID.uuidString
            let courseDirectory = self.storage.coursesURL.appendingPathComponent(directoryName, isDirectory: true)
            let extractedDirectory = courseDirectory.appendingPathComponent("Extracted", isDirectory: true)
            let archiveDirectory = courseDirectory.appendingPathComponent("Archive", isDirectory: true)

            do {
                try self.fileManager.createDirectory(at: extractedDirectory, withIntermediateDirectories: true)
                try self.fileManager.createDirectory(at: archiveDirectory, withIntermediateDirectories: true)

                let copiedArchiveURL = archiveDirectory.appendingPathComponent(sourceURL.lastPathComponent)
                if self.fileManager.fileExists(atPath: copiedArchiveURL.path) {
                    try self.fileManager.removeItem(at: copiedArchiveURL)
                }
                try self.fileManager.copyItem(at: sourceURL, to: copiedArchiveURL)
                try self.fileManager.unzipItem(at: copiedArchiveURL, to: extractedDirectory)

                let launchInfo = try ManifestParser.resolveLaunchInfo(in: extractedDirectory)
                let fallbackTitle = sourceURL.deletingPathExtension().lastPathComponent
                let course = Course(
                    id: courseID,
                    title: launchInfo.title ?? fallbackTitle,
                    originalFileName: sourceURL.lastPathComponent,
                    directoryName: directoryName,
                    launchRelativePath: launchInfo.launchRelativePath,
                    manifestRelativePath: launchInfo.manifestRelativePath,
                    scormVersionHint: launchInfo.scormVersionHint,
                    folderID: nil,
                    manifestMetadata: launchInfo.manifestMetadata,
                    standard: launchInfo.standard,
                    protocolMetadata: launchInfo.protocolMetadata
                )

                let data = try JSONEncoder.localCourse.encode(course)
                try data.write(to: self.storage.metadataURL(for: course), options: .atomic)
                return course
            } catch {
                try? self.fileManager.removeItem(at: courseDirectory)
                throw LocalCourseError.importFailed(error.localizedDescription)
            }
        }.value
    }
}
