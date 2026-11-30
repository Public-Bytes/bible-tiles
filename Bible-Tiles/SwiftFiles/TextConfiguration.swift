import Foundation
import SwiftUI

// New enum for canvas movement
enum CanvasMovement: String, Codable, CaseIterable, Equatable {
    case left
    case free
    case right
}

struct TextConfiguration: Codable, Equatable {
    var guideLines: GuideLineType = .none
    var showVerseNumbers: Bool = true
    var organizedBooks: Bool = false
    var fontSize: FontSize = .large
    var fontFamily: FontFamily = .georgia
    var redLetterText: Bool = false
    var canvasMovement: CanvasMovement = .left
    var drawWithFinger: Bool = false // Default to standard behavior


    enum GuideLineType: Int, CaseIterable, Codable {
        case none = 0
        case wide = 3
        case medium = 4
        case narrow = 5

        var iconName: String {
            switch self {
            case .none: return "line.horizontal.3.decrease.circle"
            case .wide: return "list.bullet"
            case .medium: return "list.dash"
            case .narrow: return "list.bullet.indent"
            }
        }

        var displayName: String {
            switch self {
            case .none: return "None"
            case .wide: return "Wide"
            case .medium: return "Medium"
            case .narrow: return "Narrow"
            }
        }
    }

    enum FontSize: Int, CaseIterable, Identifiable, Codable {
        case tiny = 0, extraSmall = 1, small = 2, mediumSmall = 3, medium = 4, mediumLarge = 5, large = 6

        var id: Int { self.rawValue }
        
        // Always use a much larger measurement size to guarantee enough space
        static let measurementSize: CGFloat = 24.0

        var size: CGFloat {
            switch self {
            case .tiny: return 13
            case .extraSmall: return 14
            case .small: return 15
            case .mediumSmall: return 16
            case .medium: return 17
            case .mediumLarge: return 18
            case .large: return 19
            }
        }

        var displayName: String {
            switch self {
            case .tiny: return "Tiny"
            case .extraSmall: return "Extra Small"
            case .small: return "Small"
            case .mediumSmall: return "Medium Small"
            case .medium: return "Medium"
            case .mediumLarge: return "Medium Large"
            case .large: return "Large"
            }
        }
    }

    enum FontFamily: String, CaseIterable, Identifiable, Codable {
        case georgia = "Georgia"
        case helvetica = "Helvetica"
        case baskerville = "Baskerville"
        case palatino = "Palatino"
        case timesNewRoman = "Times New Roman"
        case garamond = "EB Garamond"
        case optima = "Optima"
        case openDyslexic = "OpenDyslexic"

        var id: String { self.rawValue }

        var displayName: String {
            switch self {
            case .timesNewRoman: return "Times New Roman"
            case .openDyslexic: return "OpenDyslexic"
            default: return self.rawValue
            }
        }

        var font: Font {
            switch self {
            case .openDyslexic:
                return Font.custom("OpenDyslexic", size: 19)
            default:
                return Font.custom(self.rawValue, size: 19)
            }
        }

        func uiFont(withSize size: CGFloat) -> UIFont {
            let systemFallback = UIFont.systemFont(ofSize: size)
            switch self {
            case .timesNewRoman:
                return UIFont(name: "TimesNewRomanPSMT", size: size) ?? systemFallback
            case .garamond:
                return UIFont(name: "EBGaramond-Regular", size: size) ?? systemFallback
            case .openDyslexic:
                return UIFont(name: "OpenDyslexic", size: size) ?? systemFallback
            default:
                return UIFont(name: self.rawValue, size: size) ?? systemFallback
            }
        }
    }
}
