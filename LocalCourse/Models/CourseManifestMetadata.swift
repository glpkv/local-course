import Foundation

struct CourseManifestMetadata: Codable, Equatable, Hashable {
    var identifier: String?
    var version: String?
    var schema: String?
    var schemaVersion: String?
    var title: String?
    var language: String?
    var courseDescription: String?
    var keywords: [String]
    var defaultOrganizationID: String?
    var organizations: [ManifestOrganization]
    var items: [ManifestItem]
    var resources: [ManifestResource]
    var rootAttributes: [String: String]
    var elementCounts: [String: Int]
    var metadataValues: [String: [String]]
    var attributeValues: [String: [[String: String]]]?
}

struct ManifestOrganization: Codable, Equatable, Hashable, Identifiable {
    var identifier: String
    var title: String?

    var id: String { identifier }
}

struct ManifestItem: Codable, Equatable, Hashable, Identifiable {
    var identifier: String
    var identifierRef: String?
    var title: String?

    var id: String { identifier }
}

struct ManifestResource: Codable, Equatable, Hashable, Identifiable {
    var identifier: String
    var type: String?
    var scormType: String?
    var href: String?
    var fileCount: Int

    var id: String { identifier }
}
