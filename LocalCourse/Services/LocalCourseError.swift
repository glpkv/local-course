import Foundation

enum LocalCourseError: LocalizedError {
    case launchFileNotFound
    case cannotReadDroppedFile
    case importFailed(String)

    var errorDescription: String? {
        switch self {
        case .launchFileNotFound:
            AppLocalization.string("Не удалось найти стартовый HTML-файл курса.")
        case .cannotReadDroppedFile:
            AppLocalization.string("Не удалось прочитать перетянутый файл.")
        case .importFailed(let message):
            "\(AppLocalization.string("Импорт не удался")): \(message)"
        }
    }
}
