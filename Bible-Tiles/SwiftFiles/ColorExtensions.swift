import SwiftUI

enum DS {
    enum Color {
        static let bg = SwiftUI.Color("Background")
        static let bgElevated = SwiftUI.Color("SecondaryBackground")
        static let bgSubtle = SwiftUI.Color("BackgroundVariant")
        static let bgToolbar = SwiftUI.Color("ToolbarBackground")

        static let textPrimary = SwiftUI.Color("PrimaryText")
        static let textSecondary = SwiftUI.Color("SecondaryText")
        static let textTertiary = SwiftUI.Color("DisabledText")
        static let textOnAccent = SwiftUI.Color.white

        static let accent = SwiftUI.Color("PrimaryAction")
        static let accentMuted = SwiftUI.Color("PrimaryAction").opacity(0.12)
        static let destructive = SwiftUI.Color("lowred")

        static let border = SwiftUI.Color("ButtonOutline")
        static let borderSubtle = SwiftUI.Color("LightBorder")
        static let divider = SwiftUI.Color("LightBorder")
        static let highlight = SwiftUI.Color("HighlightColor")
        static let bookSelect = SwiftUI.Color("BookSelect")
        static let newBible = SwiftUI.Color("NewBible")
    }

    enum Font {
        static let displayLarge = SwiftUI.Font.custom("Georgia-Bold", size: 34, relativeTo: .largeTitle)
        static let display = SwiftUI.Font.custom("Georgia-Bold", size: 28, relativeTo: .title)
        static let titleLg = SwiftUI.Font.system(size: 22, weight: .bold, design: .default)
        static let title = SwiftUI.Font.system(size: 20, weight: .semibold, design: .default)
        static let headline = SwiftUI.Font.system(size: 17, weight: .semibold, design: .default)
        static let body = SwiftUI.Font.system(size: 16, weight: .regular, design: .default)
        static let bodySerif = SwiftUI.Font.custom("Georgia", size: 17, relativeTo: .body)
        static let subhead = SwiftUI.Font.system(size: 15, weight: .regular, design: .default)
        static let footnote = SwiftUI.Font.system(size: 13, weight: .regular, design: .default)
        static let caption = SwiftUI.Font.system(size: 12, weight: .regular, design: .default)
        static let mono = SwiftUI.Font.system(size: 14, weight: .regular, design: .monospaced)

        static func accessible(_ font: SwiftUI.Font, openDyslexicEnabled: Bool) -> SwiftUI.Font {
            openDyslexicEnabled ? SwiftUI.Font.custom("OpenDyslexic-Regular", size: 16, relativeTo: .body) : font
        }
    }

    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 28
        static let xxxl: CGFloat = 40
    }

    enum Radius {
        static let xs: CGFloat = 6
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let pill: CGFloat = 999
    }

    enum Shadow {
        struct Spec {
            let color: SwiftUI.Color
            let radius: CGFloat
            let x: CGFloat
            let y: CGFloat
        }

        static let none = Spec(color: .clear, radius: 0, x: 0, y: 0)
        static let sm = Spec(color: .black.opacity(0.04), radius: 2, x: 0, y: 1)
        static let md = Spec(color: .black.opacity(0.06), radius: 4, x: 0, y: 2)
        static let lg = Spec(color: .black.opacity(0.10), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func dsShadow(_ spec: DS.Shadow.Spec) -> some View {
        shadow(color: spec.color, radius: spec.radius, x: spec.x, y: spec.y)
    }
}

// MARK: - Color Extensions

extension Color {
    static let canvasPrimaryAction = DS.Color.accent
    static let canvasPrimaryBackground = DS.Color.bg
    static let canvasSecondaryBackground = DS.Color.bgElevated
    static let canvasBackgroundVariant = DS.Color.bgSubtle

    static let canvasPrimaryText = DS.Color.textPrimary
    static let canvasSecondaryText = DS.Color.textSecondary
    static let canvasDisabledText = DS.Color.textTertiary
    static let canvasLightBorder = DS.Color.borderSubtle

    static let canvasLowRed = DS.Color.destructive
    static let canvasLaunchBackground = DS.Color.bg
    static let canvasNewBible = DS.Color.newBible
    static let canvasToolbarBackground = DS.Color.bgToolbar
    static let canvasBookSelect = DS.Color.bookSelect
    static let canvasButtonOutline = DS.Color.border
    static let canvasHighlightColor = DS.Color.highlight
    static let canvasCardBackground = DS.Color.bgElevated
    static let canvasFormBackground = DS.Color.bgSubtle

    static var secondarySystemBackground: Color {
        DS.Color.bgElevated
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let red = Double((hex >> 16) & 0xff) / 255.0
        let green = Double((hex >> 8) & 0xff) / 255.0
        let blue = Double(hex & 0xff) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}
