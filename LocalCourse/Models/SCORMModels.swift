import Foundation

struct SCORMEvent: Identifiable, Codable, Equatable {
    var id: UUID
    var date: Date
    var version: String
    var method: String
    var key: String?
    var value: String?
    var result: String?
    var errorCode: String?
    var diagnostic: String?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        version: String,
        method: String,
        key: String? = nil,
        value: String? = nil,
        result: String? = nil,
        errorCode: String? = nil,
        diagnostic: String? = nil
    ) {
        self.id = id
        self.date = date
        self.version = version
        self.method = method
        self.key = key
        self.value = value
        self.result = result
        self.errorCode = errorCode
        self.diagnostic = diagnostic
    }
}

enum RuntimeIssueSeverity: String, Codable, CaseIterable, Sendable {
    case warning
    case error

    var title: String {
        switch self {
        case .warning: return AppLocalization.string("Предупреждение")
        case .error: return AppLocalization.string("Ошибка")
        }
    }
}

struct RuntimeValidationIssue: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var date: Date
    var protocolName: String
    var severity: RuntimeIssueSeverity
    var code: String
    var message: String
    var field: String?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        protocolName: String,
        severity: RuntimeIssueSeverity,
        code: String,
        message: String,
        field: String? = nil
    ) {
        self.id = id
        self.date = date
        self.protocolName = protocolName
        self.severity = severity
        self.code = code
        self.message = message
        self.field = field
    }
}

struct RuntimeProtocolEvent: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var date: Date
    var protocolName: String
    var method: String
    var endpoint: String
    var statusCode: Int
    var requestBody: String?
    var responseBody: String?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        protocolName: String,
        method: String,
        endpoint: String,
        statusCode: Int,
        requestBody: String? = nil,
        responseBody: String? = nil
    ) {
        self.id = id
        self.date = date
        self.protocolName = protocolName
        self.method = method
        self.endpoint = endpoint
        self.statusCode = statusCode
        self.requestBody = requestBody
        self.responseBody = responseBody
    }
}

struct XAPIStatementRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var receivedAt: Date
    var statementID: String
    var actor: String
    var verbID: String
    var activityID: String
    var resultSummary: String?
    var json: String

    init(
        id: UUID = UUID(),
        receivedAt: Date = Date(),
        statementID: String,
        actor: String,
        verbID: String,
        activityID: String,
        resultSummary: String? = nil,
        json: String
    ) {
        self.id = id
        self.receivedAt = receivedAt
        self.statementID = statementID
        self.actor = actor
        self.verbID = verbID
        self.activityID = activityID
        self.resultSummary = resultSummary
        self.json = json
    }
}

struct RuntimeProtocolExchange: Sendable {
    var event: RuntimeProtocolEvent
    var values: [String: String]
    var statements: [XAPIStatementRecord]
    var issues: [RuntimeValidationIssue]

    init(
        event: RuntimeProtocolEvent,
        values: [String: String] = [:],
        statements: [XAPIStatementRecord] = [],
        issues: [RuntimeValidationIssue] = []
    ) {
        self.event = event
        self.values = values
        self.statements = statements
        self.issues = issues
    }
}

struct SCORMRuntimeState: Codable, Equatable {
    var detectedVersion: String?
    var initializedAt: Date?
    var lastCommitAt: Date?
    var terminatedAt: Date?
    var lastError: String
    var values: [String: String]
    var events: [SCORMEvent]
    var protocolEvents: [RuntimeProtocolEvent]
    var validationIssues: [RuntimeValidationIssue]
    var xapiStatements: [XAPIStatementRecord]
    var aiccValues: [String: String]

    init(
        detectedVersion: String? = nil,
        initializedAt: Date? = nil,
        lastCommitAt: Date? = nil,
        terminatedAt: Date? = nil,
        lastError: String = "0",
        values: [String: String] = [:],
        events: [SCORMEvent] = [],
        protocolEvents: [RuntimeProtocolEvent] = [],
        validationIssues: [RuntimeValidationIssue] = [],
        xapiStatements: [XAPIStatementRecord] = [],
        aiccValues: [String: String] = [:]
    ) {
        self.detectedVersion = detectedVersion
        self.initializedAt = initializedAt
        self.lastCommitAt = lastCommitAt
        self.terminatedAt = terminatedAt
        self.lastError = lastError
        self.values = values
        self.events = events
        self.protocolEvents = protocolEvents
        self.validationIssues = validationIssues
        self.xapiStatements = xapiStatements
        self.aiccValues = aiccValues
    }

    private enum CodingKeys: String, CodingKey {
        case detectedVersion
        case initializedAt
        case lastCommitAt
        case terminatedAt
        case lastError
        case values
        case events
        case protocolEvents
        case validationIssues
        case xapiStatements
        case aiccValues
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        detectedVersion = try container.decodeIfPresent(String.self, forKey: .detectedVersion)
        initializedAt = try container.decodeIfPresent(Date.self, forKey: .initializedAt)
        lastCommitAt = try container.decodeIfPresent(Date.self, forKey: .lastCommitAt)
        terminatedAt = try container.decodeIfPresent(Date.self, forKey: .terminatedAt)
        lastError = try container.decodeIfPresent(String.self, forKey: .lastError) ?? "0"
        values = try container.decodeIfPresent([String: String].self, forKey: .values) ?? [:]
        events = try container.decodeIfPresent([SCORMEvent].self, forKey: .events) ?? []
        protocolEvents = try container.decodeIfPresent([RuntimeProtocolEvent].self, forKey: .protocolEvents) ?? []
        validationIssues = try container.decodeIfPresent([RuntimeValidationIssue].self, forKey: .validationIssues) ?? []
        xapiStatements = try container.decodeIfPresent([XAPIStatementRecord].self, forKey: .xapiStatements) ?? []
        aiccValues = try container.decodeIfPresent([String: String].self, forKey: .aiccValues) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(detectedVersion, forKey: .detectedVersion)
        try container.encodeIfPresent(initializedAt, forKey: .initializedAt)
        try container.encodeIfPresent(lastCommitAt, forKey: .lastCommitAt)
        try container.encodeIfPresent(terminatedAt, forKey: .terminatedAt)
        try container.encode(lastError, forKey: .lastError)
        try container.encode(values, forKey: .values)
        try container.encode(events, forKey: .events)
        try container.encode(protocolEvents, forKey: .protocolEvents)
        try container.encode(validationIssues, forKey: .validationIssues)
        try container.encode(xapiStatements, forKey: .xapiStatements)
        try container.encode(aiccValues, forKey: .aiccValues)
    }

    var currentLocation: String? {
        value(firstOf: ["cmi.core.lesson_location", "cmi.location"])
    }

    var completionStatus: String? {
        value(firstOf: ["cmi.core.lesson_status", "cmi.completion_status"])
    }

    var successStatus: String? {
        value(firstOf: ["cmi.success_status"])
    }

    var rawScore: String? {
        value(firstOf: ["cmi.core.score.raw", "cmi.score.raw"])
    }

    var suspendData: String? {
        value(firstOf: ["cmi.suspend_data"])
    }

    func value(firstOf keys: [String]) -> String? {
        for key in keys {
            if let value = values[key], !value.isEmpty {
                return value
            }
        }
        return nil
    }

    var keyStatusRows: [(String, String)] {
        let noData = AppLocalization.string("Нет данных")
        return [
            (AppLocalization.string("Версия"), detectedVersion ?? AppLocalization.string("Пока не определена")),
            (AppLocalization.string("Ученик"), value(firstOf: ["cmi.core.student_name", "cmi.learner_name"]) ?? noData),
            (AppLocalization.string("ID ученика"), value(firstOf: ["cmi.core.student_id", "cmi.learner_id"]) ?? noData),
            ("Lesson status", value(firstOf: ["cmi.core.lesson_status"]) ?? noData),
            ("Completion", completionStatus ?? noData),
            ("Success", successStatus ?? noData),
            ("Score raw", rawScore ?? noData),
            ("Score scaled", value(firstOf: ["cmi.score.scaled"]) ?? noData),
            ("Score min", value(firstOf: ["cmi.core.score.min", "cmi.score.min"]) ?? noData),
            ("Score max", value(firstOf: ["cmi.core.score.max", "cmi.score.max"]) ?? noData),
            ("Progress", value(firstOf: ["cmi.progress_measure"]) ?? noData),
            ("Location", currentLocation ?? noData),
            ("Entry", value(firstOf: ["cmi.core.entry", "cmi.entry"]) ?? noData),
            ("Exit", value(firstOf: ["cmi.core.exit", "cmi.exit"]) ?? noData),
            ("Mode", value(firstOf: ["cmi.core.lesson_mode", "cmi.mode"]) ?? noData),
            ("Credit", value(firstOf: ["cmi.core.credit", "cmi.credit"]) ?? noData),
            ("Session time", value(firstOf: ["cmi.core.session_time", "cmi.session_time"]) ?? noData),
            ("Total time", value(firstOf: ["cmi.core.total_time", "cmi.total_time"]) ?? noData),
            ("Max time", value(firstOf: ["cmi.student_data.max_time_allowed", "cmi.max_time_allowed"]) ?? noData),
            ("Time limit", value(firstOf: ["cmi.student_data.time_limit_action", "cmi.time_limit_action"]) ?? noData),
            ("Last error", lastError),
            (AppLocalization.string("Ошибки стандарта"), "\(validationIssues.filter { $0.severity == .error }.count)"),
            (AppLocalization.string("AICC-запросы"), "\(protocolEvents.filter { $0.protocolName == "AICC" }.count)"),
            ("xAPI statements", "\(xapiStatements.count)"),
            ("Suspend data", suspendData.map { "\($0.count) \(AppLocalization.string("символов"))" } ?? noData),
            ("Launch data", value(firstOf: ["cmi.launch_data"]).map { "\($0.count) \(AppLocalization.string("символов"))" } ?? noData)
        ]
    }

    var noteSnapshot: [String: String] {
        var snapshot: [String: String] = [:]
        for key in [
            "cmi.core.lesson_status",
            "cmi.completion_status",
            "cmi.success_status",
            "cmi.core.score.raw",
            "cmi.score.raw",
            "cmi.core.lesson_location",
            "cmi.location",
            "cmi.progress_measure",
            "cmi.core.exit",
            "cmi.exit"
        ] {
            if let value = values[key], !value.isEmpty {
                snapshot[key] = value
            }
        }
        for (key, value) in aiccValues where !value.isEmpty {
            snapshot["aicc.\(key)"] = value
        }
        if let statement = xapiStatements.last {
            snapshot["xapi.statement_id"] = statement.statementID
            snapshot["xapi.actor"] = statement.actor
            snapshot["xapi.verb"] = statement.verbID
            snapshot["xapi.activity"] = statement.activityID
            if let result = statement.resultSummary, !result.isEmpty {
                snapshot["xapi.result"] = result
            }
        }
        if !validationIssues.isEmpty {
            snapshot["local_course.validation_errors"] = String(
                validationIssues.filter { $0.severity == .error }.count
            )
        }
        return snapshot
    }
}

enum SCORMFieldCatalog {
    private static let titles: [String: String] = [
        "cmi.core.student_id": "ID ученика",
        "cmi.learner_id": "ID ученика",
        "cmi.core.student_name": "Имя ученика",
        "cmi.learner_name": "Имя ученика",
        "cmi.core.lesson_status": "Статус урока",
        "cmi.completion_status": "Статус завершения",
        "cmi.success_status": "Статус успеха",
        "cmi.core.score.raw": "Балл",
        "cmi.score.raw": "Балл",
        "cmi.score.scaled": "Нормализованный балл",
        "cmi.core.score.min": "Минимальный балл",
        "cmi.score.min": "Минимальный балл",
        "cmi.core.score.max": "Максимальный балл",
        "cmi.score.max": "Максимальный балл",
        "cmi.progress_measure": "Прогресс",
        "cmi.core.lesson_location": "Позиция",
        "cmi.location": "Позиция",
        "cmi.core.entry": "Тип входа",
        "cmi.entry": "Тип входа",
        "cmi.core.exit": "Причина выхода",
        "cmi.exit": "Причина выхода",
        "cmi.core.lesson_mode": "Режим прохождения",
        "cmi.mode": "Режим прохождения",
        "cmi.core.credit": "Зачётность",
        "cmi.credit": "Зачётность",
        "cmi.core.session_time": "Время сессии",
        "cmi.session_time": "Время сессии",
        "cmi.core.total_time": "Общее время",
        "cmi.total_time": "Общее время",
        "cmi.suspend_data": "Данные продолжения",
        "cmi.launch_data": "Стартовые данные",
        "cmi.student_data.mastery_score": "Проходной балл",
        "cmi.scaled_passing_score": "Проходной балл",
        "cmi.completion_threshold": "Порог завершения",
        "cmi.student_data.max_time_allowed": "Максимальное время",
        "cmi.max_time_allowed": "Максимальное время",
        "cmi.student_data.time_limit_action": "Действие по лимиту времени",
        "cmi.time_limit_action": "Действие по лимиту времени",
        "cmi.objectives._count": "Количество целей",
        "cmi.interactions._count": "Количество взаимодействий",
        "cmi.comments_from_learner._count": "Количество комментариев ученика",
        "cmi.comments_from_lms._count": "Количество комментариев LMS",
        "adl.nav.request": "Навигационный запрос"
    ]

    static func title(for key: String) -> String? {
        if let title = titles[key] {
            return AppLocalization.string(title)
        }
        if key.hasPrefix("cmi.objectives.") {
            return AppLocalization.string("Цель обучения")
        }
        if key.hasPrefix("cmi.interactions.") {
            return AppLocalization.string("Взаимодействие")
        }
        if key.hasPrefix("cmi.comments_from_learner.") {
            return AppLocalization.string("Комментарий ученика")
        }
        if key.hasPrefix("cmi.comments_from_lms.") {
            return AppLocalization.string("Комментарий LMS")
        }
        return nil
    }
}
