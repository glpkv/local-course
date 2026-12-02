import Foundation

struct CourseFolder: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String
    var createdAt: Date

    init(id: UUID = UUID(), name: String, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

struct CourseLibraryMetadata: Codable, Equatable {
    var folders: [CourseFolder]

    init(folders: [CourseFolder] = []) {
        self.folders = folders
    }
}
