import Foundation

struct CourseNote: Identifiable, Codable, Equatable {
    var id: UUID
    var createdAt: Date
    var courseID: UUID
    var courseTitle: String
    var screen: String?
    var text: String
    var statusSnapshot: [String: String]

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        courseID: UUID,
        courseTitle: String,
        screen: String?,
        text: String,
        statusSnapshot: [String: String]
    ) {
        self.id = id
        self.createdAt = createdAt
        self.courseID = courseID
        self.courseTitle = courseTitle
        self.screen = screen
        self.text = text
        self.statusSnapshot = statusSnapshot
    }
}

