import Foundation

enum CourseStandard: String, Codable, CaseIterable, Identifiable, Sendable {
    case scorm12
    case scorm2004
    case aicc
    case xapi
    case cmi5
    case web

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scorm12: return "SCORM 1.2"
        case .scorm2004: return "SCORM 2004"
        case .aicc: return "AICC"
        case .xapi: return "xAPI / Tin Can"
        case .cmi5: return "cmi5"
        case .web: return "HTML"
        }
    }

    var protocolTitle: String {
        switch self {
        case .scorm12, .scorm2004: return "SCORM API"
        case .aicc: return "AICC HACP"
        case .xapi: return "xAPI LRS"
        case .cmi5: return "cmi5 / xAPI LRS"
        case .web: return AppLocalization.string("Без LMS API")
        }
    }
}

struct CourseProtocolMetadata: Codable, Equatable, Hashable, Sendable {
    var descriptorRelativePath: String?
    var activityID: String?
    var launchQuery: String?
    var aiccSystemID: String?
    var masteryScore: String?
    var moveOn: String?
    var launchMethod: String?

    init(
        descriptorRelativePath: String? = nil,
        activityID: String? = nil,
        launchQuery: String? = nil,
        aiccSystemID: String? = nil,
        masteryScore: String? = nil,
        moveOn: String? = nil,
        launchMethod: String? = nil
    ) {
        self.descriptorRelativePath = descriptorRelativePath
        self.activityID = activityID
        self.launchQuery = launchQuery
        self.aiccSystemID = aiccSystemID
        self.masteryScore = masteryScore
        self.moveOn = moveOn
        self.launchMethod = launchMethod
    }
}
