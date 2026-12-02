import Foundation

struct Course: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var title: String
    var originalFileName: String
    var directoryName: String
    var launchRelativePath: String
    var manifestRelativePath: String?
    var scormVersionHint: String?
    var folderID: UUID?
    var manifestMetadata: CourseManifestMetadata?
    var standard: CourseStandard?
    var protocolMetadata: CourseProtocolMetadata?

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? originalFileName : trimmed
    }

    var detectedStandard: CourseStandard {
        if let standard {
            return standard
        }
        let hint = scormVersionHint?.lowercased() ?? ""
        if hint.contains("2004") || hint.contains("1.3") {
            return .scorm2004
        }
        if hint.contains("1.2") {
            return .scorm12
        }
        return .web
    }
}

struct CourseLaunchInfo: Equatable {
    var title: String?
    var launchRelativePath: String
    var manifestRelativePath: String?
    var scormVersionHint: String?
    var manifestMetadata: CourseManifestMetadata?
    var standard: CourseStandard
    var protocolMetadata: CourseProtocolMetadata?
}
