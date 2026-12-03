import SwiftUI

struct RuntimeInspectorView: View {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController

    @State private var selectedView = RuntimeTab.summary

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                runtimePicker
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .fixedSize(horizontal: true, vertical: false)

                runtimePicker
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            .padding(12)

            Divider()

            Group {
                switch selectedView {
                case .summary:
                    summary
                case .values:
                    values
                case .validation:
                    validation
                case .package:
                    package
                case .log:
                    log
                }
            }
        }
    }

    private var runtimePicker: some View {
        Picker("Данные курса", selection: $selectedView) {
            ForEach(RuntimeTab.allCases) { tab in
                Text(tab.title).tag(tab)
            }
        }
        .labelsHidden()
    }

    private var summary: some View {
        List {
            Section("Ключевые статусы") {
                ForEach(runtime.state.keyStatusRows, id: \.0) { title, value in
                    LabeledContent(title, value: value)
                }
            }

            Section("Сессия") {
                LabeledContent("Формат", value: course.detectedStandard.title)
                LabeledContent("Протокол", value: course.detectedStandard.protocolTitle)
                LabeledContent("Initialize", value: runtime.state.initializedAt.map(DateFormatter.localCourseDateTime.string) ?? AppLocalization.string("Нет"))
                LabeledContent("Commit", value: runtime.state.lastCommitAt.map(DateFormatter.localCourseDateTime.string) ?? AppLocalization.string("Нет"))
                LabeledContent("Finish/Terminate", value: runtime.state.terminatedAt.map(DateFormatter.localCourseDateTime.string) ?? AppLocalization.string("Нет"))
                LabeledContent("API-вызовы", value: "\(runtime.state.events.count)")
                LabeledContent("HTTP-запросы LMS", value: "\(runtime.state.protocolEvents.count)")
            }
        }
    }

    private var values: some View {
        List {
            if runtime.state.values.isEmpty,
               runtime.state.aiccValues.isEmpty,
               runtime.state.xapiStatements.isEmpty {
                ContentUnavailableView(
                    "Пока нет значений",
                    systemImage: "list.bullet.rectangle",
                    description: Text("Когда курс начнет вызывать GetValue или SetValue, данные появятся здесь.")
                )
            } else {
                if !runtime.state.values.isEmpty {
                    Section("SCORM / LMS values") {
                        ForEach(runtime.state.values.keys.sorted(), id: \.self) { key in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(key)
                                    .font(.caption.monospaced().weight(.semibold))
                                if let title = SCORMFieldCatalog.title(for: key) {
                                    Text(title)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text(runtime.state.values[key] ?? "")
                                    .font(.caption)
                                    .textSelection(.enabled)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                if !runtime.state.aiccValues.isEmpty {
                    Section("AICC data") {
                        ForEach(runtime.state.aiccValues.keys.sorted(), id: \.self) { key in
                            manifestEntry(title: key, detail: runtime.state.aiccValues[key] ?? "")
                        }
                    }
                }

                if !runtime.state.xapiStatements.isEmpty {
                    Section("xAPI statements") {
                        ForEach(runtime.state.xapiStatements.reversed()) { statement in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(statement.verbID)
                                    .font(.caption.monospaced().weight(.semibold))
                                    .textSelection(.enabled)
                                Text(statement.actor)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(statement.activityID)
                                    .font(.caption2.monospaced())
                                    .textSelection(.enabled)
                                if let result = statement.resultSummary {
                                    Text(result)
                                        .font(.caption2.monospaced())
                                        .lineLimit(6)
                                        .textSelection(.enabled)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
    }

    private var validation: some View {
        List {
            if runtime.state.validationIssues.isEmpty {
                ContentUnavailableView(
                    "Ошибок пока нет",
                    systemImage: "checkmark.circle",
                    description: Text("Нарушения последовательности и формата LMS-вызовов появятся здесь.")
                )
            } else {
                ForEach(runtime.state.validationIssues.reversed()) { issue in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Label(issue.severity.title, systemImage: issue.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(issue.severity == .error ? .red : .orange)
                            Spacer()
                            Text(issue.protocolName)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Text("\(issue.code): \(AppLocalization.diagnostic(issue.message))")
                            .font(.caption)
                            .textSelection(.enabled)
                        if let field = issue.field {
                            Text(field)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        Text(DateFormatter.localCourseDateTime.string(from: issue.date))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var package: some View {
        List {
            Section("Курс") {
                LabeledContent("Название", value: course.displayTitle)
                LabeledContent("Архив", value: course.originalFileName)
                LabeledContent("Формат", value: course.detectedStandard.title)
                LabeledContent("Протокол", value: course.detectedStandard.protocolTitle)
                LabeledContent("Launch", value: course.launchRelativePath)
                LabeledContent("Descriptor", value: course.manifestRelativePath ?? AppLocalization.string("Не найден"))
            }

            if let metadata = course.protocolMetadata {
                Section("Параметры запуска") {
                    manifestValue("Activity ID", metadata.activityID)
                    manifestValue("System ID", metadata.aiccSystemID)
                    manifestValue("Mastery score", metadata.masteryScore)
                    manifestValue("MoveOn", metadata.moveOn)
                    manifestValue("Launch method", metadata.launchMethod)
                    manifestValue("Исходный query", metadata.launchQuery)
                }
            }

            if let metadata = course.manifestMetadata {
                Section("Manifest") {
                    manifestValue("Identifier", metadata.identifier)
                    manifestValue("Version", metadata.version)
                    manifestValue("Schema", metadata.schema)
                    manifestValue("Schema version", metadata.schemaVersion)
                    manifestValue("Language", metadata.language)
                    manifestValue("Default organization", metadata.defaultOrganizationID)
                }

                if metadata.courseDescription != nil || !metadata.keywords.isEmpty {
                    Section("Метаданные") {
                        if let description = metadata.courseDescription {
                            Text(description)
                                .font(.caption)
                                .textSelection(.enabled)
                        }
                        if !metadata.keywords.isEmpty {
                            LabeledContent("Ключевые слова", value: metadata.keywords.joined(separator: ", "))
                        }
                    }
                }

                if !metadata.organizations.isEmpty {
                    Section("Организации") {
                        ForEach(metadata.organizations) { organization in
                            manifestEntry(
                                title: organization.title ?? AppLocalization.string("Без названия"),
                                detail: organization.identifier
                            )
                        }
                    }
                }

                if !metadata.items.isEmpty {
                    Section("Элементы курса") {
                        ForEach(metadata.items) { item in
                            manifestEntry(
                                title: item.title ?? AppLocalization.string("Без названия"),
                                detail: [item.identifier, item.identifierRef].compactMap { $0 }.joined(separator: " · ")
                            )
                        }
                    }
                }

                if !metadata.resources.isEmpty {
                    Section("Ресурсы") {
                        ForEach(metadata.resources) { resource in
                            manifestEntry(
                                title: resource.href ?? resource.identifier,
                                detail: [
                                    resource.scormType,
                                    resource.type,
                                    "\(resource.fileCount) \(AppLocalization.string("файлов"))",
                                    resource.identifier
                                ].compactMap { $0 }.joined(separator: " · ")
                            )
                        }
                    }
                }

                if !metadata.metadataValues.isEmpty {
                    Section("Текстовые теги manifest") {
                        ForEach(metadata.metadataValues.keys.sorted(), id: \.self) { key in
                            manifestEntry(
                                title: key,
                                detail: metadata.metadataValues[key, default: []].joined(separator: " | ")
                            )
                        }
                    }
                }

                Section("Все теги manifest") {
                    ForEach(metadata.elementCounts.keys.sorted(), id: \.self) { tag in
                        LabeledContent(tag, value: "\(metadata.elementCounts[tag, default: 0])")
                            .font(.caption.monospaced())
                    }
                }

                if !metadata.rootAttributes.isEmpty {
                    Section("Атрибуты manifest") {
                        ForEach(metadata.rootAttributes.keys.sorted(), id: \.self) { key in
                            manifestEntry(title: key, detail: metadata.rootAttributes[key] ?? "")
                        }
                    }
                }

                if let attributeValues = metadata.attributeValues, !attributeValues.isEmpty {
                    Section("Атрибуты всех тегов") {
                        ForEach(attributeValues.keys.sorted(), id: \.self) { path in
                            manifestEntry(
                                title: path,
                                detail: formattedAttributes(attributeValues[path, default: []])
                            )
                        }
                    }
                }
            } else {
                if course.detectedStandard == .web {
                    ContentUnavailableView(
                        "Descriptor не разобран",
                        systemImage: "doc.badge.ellipsis",
                        description: Text("Для курса доступны имя архива и стартовый файл.")
                    )
                } else {
                    ContentUnavailableView(
                        "IMS manifest не используется",
                        systemImage: "doc.text.magnifyingglass",
                        description: Text("Параметры формата прочитаны из \(course.manifestRelativePath ?? "descriptor").")
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func manifestValue(_ title: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            LabeledContent(AppLocalization.string(title), value: value)
        }
    }

    private func manifestEntry(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.monospaced().weight(.semibold))
                .textSelection(.enabled)
            if !detail.isEmpty {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, 3)
    }

    private func formattedAttributes(_ groups: [[String: String]]) -> String {
        groups.map { attributes in
            attributes.keys.sorted().map { key in
                "\(key)=\(attributes[key] ?? "")"
            }.joined(separator: ", ")
        }.joined(separator: " | ")
    }

    private var log: some View {
        List {
            if runtime.state.events.isEmpty, runtime.state.protocolEvents.isEmpty {
                ContentUnavailableView(
                    "Журнал пуст",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Здесь будут Initialize, GetValue, SetValue, Commit и Finish/Terminate.")
                )
            }

            if !runtime.state.protocolEvents.isEmpty {
                Section("AICC / xAPI / cmi5") {
                    ForEach(runtime.state.protocolEvents.reversed()) { event in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(event.method) \(event.statusCode)")
                                    .font(.caption.monospaced().weight(.semibold))
                                Spacer()
                                Text(event.protocolName)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Text(event.endpoint)
                                .font(.caption2.monospaced())
                                .lineLimit(3)
                                .textSelection(.enabled)
                            if let request = event.requestBody, !request.isEmpty {
                                Text("Request: \(request)")
                                    .font(.caption2.monospaced())
                                    .lineLimit(6)
                                    .textSelection(.enabled)
                            }
                            if let response = event.responseBody, !response.isEmpty {
                                Text("Response: \(response)")
                                    .font(.caption2.monospaced())
                                    .lineLimit(6)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            if !runtime.state.events.isEmpty {
                Section("SCORM API") {
                ForEach(runtime.state.events.reversed()) { event in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(event.method)
                                .font(.caption.monospaced().weight(.semibold))
                            Spacer()
                            Text(DateFormatter.localCourseDateTime.string(from: event.date))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        if let key = event.key, !key.isEmpty {
                            Text(key)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }

                        if let value = event.value, !value.isEmpty {
                            Text(value)
                                .font(.caption)
                                .lineLimit(4)
                                .textSelection(.enabled)
                        }

                        if let result = event.result, !result.isEmpty {
                            Text("\(AppLocalization.string("Результат")): \(result)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }

                        if let code = event.errorCode, code != "0" {
                            Text(
                                "\(AppLocalization.string("Ошибка")) \(code): \(event.diagnostic ?? AppLocalization.string("без описания"))"
                            )
                                .font(.caption2)
                                .foregroundStyle(.red)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(.vertical, 4)
                }
                }
            }
        }
    }
}

private enum RuntimeTab: String, CaseIterable, Identifiable {
    case summary
    case values
    case validation
    case package
    case log

    var id: String { rawValue }

    var title: String {
        switch self {
        case .summary: AppLocalization.string("Итог")
        case .values: AppLocalization.string("Данные")
        case .validation: AppLocalization.string("Ошибки")
        case .package: AppLocalization.string("Пакет")
        case .log: AppLocalization.string("Лог")
        }
    }
}
