import CoreGraphics

enum CoursePreviewMode: String, CaseIterable, Identifiable {
    case web
    case iPadPortrait
    case iPadLandscape
    case iPhonePortrait
    case iPhoneLandscape

    var id: String { rawValue }

    var title: String {
        switch self {
        case .web:
            return "Web"
        case .iPadPortrait:
            return AppLocalization.string("iPad, вертикально")
        case .iPadLandscape:
            return AppLocalization.string("iPad, горизонтально")
        case .iPhonePortrait:
            return AppLocalization.string("iPhone, вертикально")
        case .iPhoneLandscape:
            return AppLocalization.string("iPhone, горизонтально")
        }
    }

    var systemImage: String {
        switch self {
        case .web:
            return "macwindow"
        case .iPadPortrait:
            return "ipad"
        case .iPadLandscape:
            return "ipad.landscape"
        case .iPhonePortrait:
            return "iphone"
        case .iPhoneLandscape:
            return "iphone.landscape"
        }
    }

    var viewportSize: CGSize? {
        switch self {
        case .web:
            return nil
        case .iPadPortrait:
            return CGSize(width: 834, height: 1194)
        case .iPadLandscape:
            return CGSize(width: 1194, height: 834)
        case .iPhonePortrait:
            return CGSize(width: 393, height: 852)
        case .iPhoneLandscape:
            return CGSize(width: 852, height: 393)
        }
    }

    var viewportDescription: String? {
        guard let viewportSize else { return nil }
        return "\(Int(viewportSize.width)) × \(Int(viewportSize.height))"
    }

    var cornerRadius: CGFloat {
        switch self {
        case .iPhonePortrait, .iPhoneLandscape:
            return 18
        case .iPadPortrait, .iPadLandscape:
            return 12
        case .web:
            return 0
        }
    }
}
