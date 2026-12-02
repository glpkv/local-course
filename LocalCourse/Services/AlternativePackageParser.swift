import Foundation

enum AlternativePackageParser {
    static func resolveLaunchInfo(in root: URL) throws -> CourseLaunchInfo? {
        if let descriptor = findFile(named: "cmi5.xml", in: root),
           let package = CMI5XMLParser(descriptorURL: descriptor).parse(),
           let launch = localLaunch(package.launch, relativeTo: descriptor, root: root) {
            return CourseLaunchInfo(
                title: package.title,
                launchRelativePath: launch.path,
                manifestRelativePath: ManifestParser.relativePath(from: root, to: descriptor),
                scormVersionHint: nil,
                manifestMetadata: nil,
                standard: .cmi5,
                protocolMetadata: CourseProtocolMetadata(
                    descriptorRelativePath: ManifestParser.relativePath(from: root, to: descriptor),
                    activityID: package.activityID,
                    launchQuery: launch.query,
                    masteryScore: package.masteryScore,
                    moveOn: package.moveOn,
                    launchMethod: package.launchMethod
                )
            )
        }

        if let descriptor = findFile(named: "tincan.xml", in: root),
           let package = TinCanXMLParser(descriptorURL: descriptor).parse(),
           let launch = localLaunch(package.launch, relativeTo: descriptor, root: root) {
            return CourseLaunchInfo(
                title: package.title,
                launchRelativePath: launch.path,
                manifestRelativePath: ManifestParser.relativePath(from: root, to: descriptor),
                scormVersionHint: nil,
                manifestMetadata: nil,
                standard: .xapi,
                protocolMetadata: CourseProtocolMetadata(
                    descriptorRelativePath: ManifestParser.relativePath(from: root, to: descriptor),
                    activityID: package.activityID,
                    launchQuery: launch.query
                )
            )
        }

        if let descriptor = findFirstFile(withExtension: "au", in: root),
           let package = try AICCPackageParser(descriptorURL: descriptor, root: root).parse(),
           let launch = localLaunch(package.launch, relativeTo: descriptor, root: root) {
            return CourseLaunchInfo(
                title: package.title,
                launchRelativePath: launch.path,
                manifestRelativePath: ManifestParser.relativePath(from: root, to: descriptor),
                scormVersionHint: nil,
                manifestMetadata: nil,
                standard: .aicc,
                protocolMetadata: CourseProtocolMetadata(
                    descriptorRelativePath: ManifestParser.relativePath(from: root, to: descriptor),
                    launchQuery: launch.query,
                    aiccSystemID: package.systemID,
                    masteryScore: package.masteryScore
                )
            )
        }

        return nil
    }

    private static func findFile(named name: String, in root: URL) -> URL? {
        allFiles(in: root).first { $0.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static func findFirstFile(withExtension extensionName: String, in root: URL) -> URL? {
        allFiles(in: root).first { $0.pathExtension.caseInsensitiveCompare(extensionName) == .orderedSame }
    }

    private static func allFiles(in root: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return enumerator.compactMap { $0 as? URL }.sorted {
            if $0.pathComponents.count == $1.pathComponents.count {
                return $0.path.localizedStandardCompare($1.path) == .orderedAscending
            }
            return $0.pathComponents.count < $1.pathComponents.count
        }
    }

    private static func localLaunch(
        _ rawValue: String,
        relativeTo descriptor: URL,
        root: URL
    ) -> (path: String, query: String?)? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, URL(string: trimmed)?.scheme == nil else {
            return nil
        }

        let parts = trimmed.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let rawPath = String(parts[0]).removingPercentEncoding ?? String(parts[0])
        let launchURL = descriptor.deletingLastPathComponent()
            .appendingPathComponent(rawPath)
            .standardizedFileURL
        guard FileManager.default.fileExists(atPath: launchURL.path),
              launchURL.path.hasPrefix(root.standardizedFileURL.path + "/") else {
            return nil
        }
        return (
            ManifestParser.relativePath(from: root, to: launchURL),
            parts.count == 2 ? String(parts[1]) : nil
        )
    }
}

private struct XMLLaunchPackage {
    var title: String?
    var launch: String
    var activityID: String?
    var masteryScore: String?
    var moveOn: String?
    var launchMethod: String?
}

private final class CMI5XMLParser: NSObject, XMLParserDelegate {
    private let descriptorURL: URL
    private var stack: [String] = []
    private var text = ""
    private var title: String?
    private var launch: String?
    private var activityID: String?
    private var masteryScore: String?
    private var moveOn: String?
    private var launchMethod: String?
    private var isInsideFirstAU = false
    private var foundAU = false

    init(descriptorURL: URL) {
        self.descriptorURL = descriptorURL
    }

    func parse() -> XMLLaunchPackage? {
        let parser = XMLParser(contentsOf: descriptorURL)
        parser?.delegate = self
        guard parser?.parse() == true, let launch else { return nil }
        return XMLLaunchPackage(
            title: title,
            launch: launch,
            activityID: activityID,
            masteryScore: masteryScore,
            moveOn: moveOn,
            launchMethod: launchMethod
        )
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = normalized(elementName)
        stack.append(name)
        text = ""
        if name == "au", !foundAU {
            foundAU = true
            isInsideFirstAU = true
            activityID = attributeDict.value(named: "id")
            masteryScore = attributeDict.value(named: "masteryScore")
            moveOn = attributeDict.value(named: "moveOn")
        }
        if name == "url", isInsideFirstAU {
            launchMethod = attributeDict.value(named: "launchMethod")
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text.append(string)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = normalized(elementName)
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if title == nil, (name == "langstring" || name == "title"), !value.isEmpty {
            title = value
        }
        if isInsideFirstAU, name == "url", launch == nil, !value.isEmpty {
            launch = value
        }
        if name == "au", isInsideFirstAU {
            isInsideFirstAU = false
        }
        _ = stack.popLast()
        text = ""
    }

    private func normalized(_ name: String) -> String {
        (name.split(separator: ":").last.map(String.init) ?? name).lowercased()
    }
}

private final class TinCanXMLParser: NSObject, XMLParserDelegate {
    private let descriptorURL: URL
    private var text = ""
    private var title: String?
    private var launch: String?
    private var activityID: String?
    private var insideFirstActivity = false

    init(descriptorURL: URL) {
        self.descriptorURL = descriptorURL
    }

    func parse() -> XMLLaunchPackage? {
        let parser = XMLParser(contentsOf: descriptorURL)
        parser?.delegate = self
        guard parser?.parse() == true, let launch else { return nil }
        return XMLLaunchPackage(title: title, launch: launch, activityID: activityID)
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = normalized(elementName)
        text = ""
        if name == "activity", activityID == nil {
            insideFirstActivity = true
            activityID = attributeDict.value(named: "id")
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text.append(string)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = normalized(elementName)
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if insideFirstActivity, name == "name", title == nil, !value.isEmpty {
            title = value
        }
        if insideFirstActivity, name == "launch", launch == nil, !value.isEmpty {
            launch = value
        }
        if name == "activity", insideFirstActivity {
            insideFirstActivity = false
        }
        text = ""
    }

    private func normalized(_ name: String) -> String {
        (name.split(separator: ":").last.map(String.init) ?? name).lowercased()
    }
}

private struct AICCPackage {
    var title: String?
    var launch: String
    var systemID: String?
    var masteryScore: String?
}

private struct AICCPackageParser {
    let descriptorURL: URL
    let root: URL

    func parse() throws -> AICCPackage? {
        let rows = try CSVTable(contentsOf: descriptorURL).records
        guard let first = rows.first,
              let launch = first.value(named: "command_line"),
              !launch.isEmpty else {
            return nil
        }

        let title = courseTitle() ?? first.value(named: "system_id")
        return AICCPackage(
            title: title,
            launch: launch,
            systemID: first.value(named: "system_id"),
            masteryScore: first.value(named: "mastery_score")
        )
    }

    private func courseTitle() -> String? {
        let baseName = descriptorURL.deletingPathExtension().lastPathComponent
        let candidates = [
            descriptorURL.deletingPathExtension().appendingPathExtension("crs"),
            root.appendingPathComponent(baseName).appendingPathExtension("crs")
        ]
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            if let record = try? CSVTable(contentsOf: url).records.first,
               let title = record.value(named: "course_title"), !title.isEmpty {
                return title
            }
        }
        return nil
    }
}

private struct CSVTable {
    let records: [[String: String]]

    init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url)
        let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
        let rows = Self.parse(text)
        guard let header = rows.first else {
            records = []
            return
        }
        let keys = header.map(Self.normalizedKey)
        records = rows.dropFirst().filter { !$0.allSatisfy { $0.isEmpty } }.map { values in
            Dictionary(uniqueKeysWithValues: keys.enumerated().map { index, key in
                (key, index < values.count ? values[index] : "")
            })
        }
    }

    private static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "\"" {
                if quoted, index + 1 < characters.count, characters[index + 1] == "\"" {
                    field.append("\"")
                    index += 1
                } else {
                    quoted.toggle()
                }
            } else if character == ",", !quoted {
                row.append(field.trimmingCharacters(in: .whitespacesAndNewlines))
                field = ""
            } else if (character == "\n" || character == "\r"), !quoted {
                if character == "\r", index + 1 < characters.count, characters[index + 1] == "\n" {
                    index += 1
                }
                row.append(field.trimmingCharacters(in: .whitespacesAndNewlines))
                if !row.isEmpty { rows.append(row) }
                row = []
                field = ""
            } else {
                field.append(character)
            }
            index += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field.trimmingCharacters(in: .whitespacesAndNewlines))
            rows.append(row)
        }
        return rows
    }

    private static func normalizedKey(_ value: String) -> String {
        value.trimmingCharacters(in: CharacterSet(charactersIn: "\" \t\r\n"))
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
    }
}

private extension Dictionary where Key == String, Value == String {
    func value(named name: String) -> String? {
        let normalized = name.lowercased().replacingOccurrences(of: " ", with: "_")
        return first { key, _ in
            key.lowercased().replacingOccurrences(of: " ", with: "_") == normalized
        }?.value
    }
}
