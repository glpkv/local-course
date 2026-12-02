import Foundation

enum ManifestParser {
    static func resolveLaunchInfo(in extractedRoot: URL) throws -> CourseLaunchInfo {
        if let alternative = try AlternativePackageParser.resolveLaunchInfo(in: extractedRoot) {
            return alternative
        }

        let manifestURL = findManifest(in: extractedRoot)
        if let manifestURL {
            let parser = IMSManifestParser(manifestURL: manifestURL, extractedRoot: extractedRoot)
            if let info = try parser.parse() {
                return info
            }
        }

        if let fallback = findFallbackLaunchFile(in: extractedRoot) {
            return CourseLaunchInfo(
                title: nil,
                launchRelativePath: relativePath(from: extractedRoot, to: fallback),
                manifestRelativePath: manifestURL.map { relativePath(from: extractedRoot, to: $0) },
                scormVersionHint: nil,
                manifestMetadata: nil,
                standard: .web,
                protocolMetadata: nil
            )
        }

        throw LocalCourseError.launchFileNotFound
    }

    private static func findManifest(in root: URL) -> URL? {
        let rootManifest = root.appendingPathComponent("imsmanifest.xml")
        if FileManager.default.fileExists(atPath: rootManifest.path) {
            return rootManifest
        }

        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        for case let fileURL as URL in enumerator {
            if fileURL.lastPathComponent.lowercased() == "imsmanifest.xml" {
                return fileURL
            }
        }

        return nil
    }

    private static func findFallbackLaunchFile(in root: URL) -> URL? {
        let preferredNames = ["index.html", "story.html", "launch.html", "player.html"]
        for name in preferredNames {
            let candidate = root.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }

        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        var candidates: [URL] = []
        for case let fileURL as URL in enumerator {
            if preferredNames.contains(fileURL.lastPathComponent.lowercased()) {
                candidates.append(fileURL)
            }
        }

        return candidates.sorted { $0.pathComponents.count < $1.pathComponents.count }.first
    }

    static func relativePath(from root: URL, to file: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let filePath = file.standardizedFileURL.path
        guard filePath.hasPrefix(rootPath) else {
            return file.lastPathComponent
        }
        let relative = filePath.dropFirst(rootPath.count).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return String(relative)
    }
}

private final class IMSManifestParser: NSObject, XMLParserDelegate {
    private let manifestURL: URL
    private let extractedRoot: URL

    private var launchHrefs: [String: String] = [:]
    private var firstIdentifierRef: String?
    private var firstResourceHref: String?
    private var manifestTitle: String?
    private var manifestIdentifier: String?
    private var manifestVersion: String?
    private var schema: String?
    private var schemaVersion: String?
    private var language: String?
    private var courseDescription: String?
    private var keywords: [String] = []
    private var defaultOrganizationID: String?
    private var organizations: [ManifestOrganization] = []
    private var items: [ManifestItem] = []
    private var manifestResources: [ManifestResource] = []
    private var currentOrganization: ManifestOrganization?
    private var itemStack: [ManifestItem] = []
    private var currentResource: ManifestResource?
    private var rootAttributes: [String: String] = [:]
    private var elementCounts: [String: Int] = [:]
    private var metadataValues: [String: [String]] = [:]
    private var attributeValues: [String: [[String: String]]] = [:]

    private var elementStack: [String] = []
    private var textStack: [String] = []
    private var titleCaptureDepth: Int?
    private var titleBuffer = ""

    init(manifestURL: URL, extractedRoot: URL) {
        self.manifestURL = manifestURL
        self.extractedRoot = extractedRoot
    }

    func parse() throws -> CourseLaunchInfo? {
        let parser = XMLParser(contentsOf: manifestURL)
        parser?.delegate = self
        guard parser?.parse() == true else {
            return nil
        }

        let href = firstIdentifierRef.flatMap { launchHrefs[$0] } ?? firstResourceHref
        guard let href, !href.isEmpty else {
            return nil
        }

        let manifestFolder = manifestURL.deletingLastPathComponent()
        let launchURL = URL(fileURLWithPath: href, relativeTo: manifestFolder).standardizedFileURL
        guard FileManager.default.fileExists(atPath: launchURL.path) else {
            return nil
        }

        let versionHint = normalizedSCORMVersion(schemaVersion ?? manifestVersion)
        let standard: CourseStandard
        if versionHint == "SCORM 2004" {
            standard = .scorm2004
        } else if versionHint == "SCORM 1.2" || schema?.lowercased().contains("scorm") == true {
            standard = .scorm12
        } else {
            standard = .web
        }
        let metadata = CourseManifestMetadata(
            identifier: manifestIdentifier,
            version: manifestVersion,
            schema: schema,
            schemaVersion: schemaVersion,
            title: manifestTitle,
            language: language,
            courseDescription: courseDescription,
            keywords: Array(Set(keywords)).sorted(),
            defaultOrganizationID: defaultOrganizationID,
            organizations: organizations,
            items: items,
            resources: manifestResources,
            rootAttributes: rootAttributes,
            elementCounts: elementCounts,
            metadataValues: metadataValues,
            attributeValues: attributeValues
        )

        return CourseLaunchInfo(
            title: manifestTitle,
            launchRelativePath: ManifestParser.relativePath(from: extractedRoot, to: launchURL),
            manifestRelativePath: ManifestParser.relativePath(from: extractedRoot, to: manifestURL),
            scormVersionHint: versionHint,
            manifestMetadata: metadata,
            standard: standard,
            protocolMetadata: nil
        )
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = normalizedName(elementName)
        elementStack.append(name)
        textStack.append("")
        elementCounts[name, default: 0] += 1
        if !attributeDict.isEmpty {
            attributeValues[elementStack.joined(separator: "."), default: []].append(attributeDict)
        }

        if name == "manifest" {
            rootAttributes = attributeDict
            manifestIdentifier = attributeDict.value(named: "identifier")
            manifestVersion = attributeDict.value(named: "version")
        }

        if name == "organizations" {
            defaultOrganizationID = attributeDict.value(named: "default")
        }

        if name == "organization" {
            currentOrganization = ManifestOrganization(
                identifier: attributeDict.value(named: "identifier") ?? UUID().uuidString,
                title: nil
            )
        }

        if name == "item" {
            itemStack.append(
                ManifestItem(
                    identifier: attributeDict.value(named: "identifier") ?? UUID().uuidString,
                    identifierRef: attributeDict.value(named: "identifierref"),
                    title: nil
                )
            )
        }

        if name == "resource" {
            guard let identifier = attributeDict.value(named: "identifier"),
                  let href = attributeDict.value(named: "href"),
                  !href.isEmpty else {
                return
            }
            launchHrefs[identifier] = href
            if firstResourceHref == nil {
                firstResourceHref = href
            }

            currentResource = ManifestResource(
                identifier: identifier,
                type: attributeDict.value(named: "type"),
                scormType: attributeDict.value(named: "scormType"),
                href: href,
                fileCount: 0
            )
        }

        if name == "file", currentResource != nil {
            currentResource?.fileCount += 1
        }

        if name == "item",
           firstIdentifierRef == nil,
           let identifierRef = attributeDict.value(named: "identifierref"),
           !identifierRef.isEmpty {
            firstIdentifierRef = identifierRef
        }

        if name == "title" {
            titleCaptureDepth = elementStack.count
            titleBuffer = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if !textStack.isEmpty {
            textStack[textStack.count - 1].append(string)
        }
        if titleCaptureDepth != nil {
            titleBuffer.append(string)
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = normalizedName(elementName)
        let path = elementStack.joined(separator: ".")
        let text = (textStack.popLast() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            var values = metadataValues[path, default: []]
            if !values.contains(text) {
                values.append(text)
            }
            metadataValues[path] = values

            switch name {
            case "schema":
                schema = text
            case "schemaversion":
                schemaVersion = text
            case "language" where language == nil:
                language = text
            case "string" where elementStack.contains("description") && courseDescription == nil:
                courseDescription = text
            case "string" where elementStack.contains("keyword"):
                keywords.append(text)
            default:
                break
            }
        }

        if name == "title", titleCaptureDepth == elementStack.count {
            let title = titleBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty {
                if !itemStack.isEmpty {
                    itemStack[itemStack.count - 1].title = title
                } else if currentOrganization != nil {
                    currentOrganization?.title = title
                }
                if manifestTitle == nil {
                    manifestTitle = title
                }
            }
            titleCaptureDepth = nil
            titleBuffer = ""
        }

        if name == "resource", let resource = currentResource {
            manifestResources.append(resource)
            currentResource = nil
        }

        if name == "item", let item = itemStack.popLast() {
            items.append(item)
        }

        if name == "organization", let organization = currentOrganization {
            organizations.append(organization)
            currentOrganization = nil
        }

        _ = elementStack.popLast()
    }

    private func normalizedName(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }

    private func normalizedSCORMVersion(_ source: String?) -> String? {
        guard let source else { return nil }
        let normalized = source.lowercased()
        if normalized.contains("2004") {
            return "SCORM 2004"
        }
        if normalized.contains("1.2") {
            return "SCORM 1.2"
        }
        return source
    }
}

private extension Dictionary where Key == String, Value == String {
    func value(named wantedName: String) -> String? {
        first { key, _ in
            key.split(separator: ":").last.map(String.init) == wantedName
        }?.value
    }
}
