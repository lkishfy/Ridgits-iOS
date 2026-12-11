import SwiftUI
import UIKit
import CoreText

// MARK: - Ridgits monochromatic palette (matches ridgits web + LinearDesign)

/// Colours for the tile-based Home: a warm off-white page, white cards, and a few deep, quiet
/// tile colours. Deep tiles carry white text; stone carries black. Nothing here is bright.
enum RidgitsTile {
    static let page = Color(hex: 0xF8F7F5)
    static let card = Color.white
    static let ink = Color(hex: 0x0B0B0B)
    static let graphite = Color(hex: 0x2B2B2D)
    static let forest = Color(hex: 0x1F3329)
    static let oxblood = Color(hex: 0x3F1D1D)
    static let navy = Color(hex: 0x1B2738)
    /// Light neutral for rows and quiet fills.
    static let stone = Color(hex: 0xEDEBE8)
    /// Secondary text on the page.
    static let dim = Color.black.opacity(0.55)

    /// The deep tile colours, in a fixed repeating order.
    static func deep(_ index: Int) -> Color {
        [forest, graphite, oxblood, navy][((index % 4) + 4) % 4]
    }
}

enum RidgitsColors {
    // Every page sits on the same warm off-white as Home, with white cards on top.
    static let feedBackground = Color(hex: 0xF8F7F5)
    static let surface = Color.white
    static let contextBar = Color(hex: 0xF8F7F5)
    static let hoverSurface = Color(hex: 0xF1F0ED)
    static let border = Color(hex: 0xE6E4E0)
    static let optionBorder = Color(hex: 0xCCCCCC)
    static let borderLight = Color(hex: 0xECE9E4)
    static let textPrimary = Color(hex: 0x0F1419)
    static let textHeadline = Color(hex: 0x0A0A0A)
    static let textSecondary = Color(hex: 0x666666)
    static let textMuted = Color(hex: 0x999999)
    static let timestamp = Color(hex: 0x536471)
    static let inputSurface = Color(hex: 0xF8F9FA)
    static let inputBorder = Color(hex: 0xE1E5E9)
    static let destructive = Color(hex: 0xF4212E)
    static let ctaBlack = Color.black
    /// Selected quiz answer — light grey fill with dark text.
    static let quizOptionSelected = Color(hex: 0xE8E8E8)
    static let quizOptionSelectedText = Color(hex: 0x0A0A0A)
    static let quizOptionSelectedBorder = Color(hex: 0x999999)
    static let primaryBlue = Color(hex: 0x0066FF)
    static let pendingYellow = Color(hex: 0xFFF9E6)
    static let pendingBorder = Color(hex: 0xF5E6A3)

    // Login hero
    static let charcoal = Color(hex: 0x0A0A0A)
    static let buttonPrimary = Color(hex: 0x333333)
    static let assistantGreen = Color(hex: 0x76B88E)
    /// Trie marketing accent (homepage gooey CTA — #c7e64c)
    static let trieAccent = Color(hex: 0xC7E64C)
    static let trieAccentDark = Color(hex: 0x5A6618)
    /// Forest green for nearby-match teasers and location prompts.
    static let forestGreen = Color(hex: 0x2D6A4F)
    static let forestGreenDark = Color(hex: 0x1B4332)
    static let forestGreenLight = Color(hex: 0xD8EDDF)
    static let pokeOrange = Color(hex: 0xEA580C)
    static let assistantDark = Color(hex: 0x141414)
    static let assistantPanel = Color(hex: 0x161616)
    /// Card outlines. Cards are borderless now: white on the off-white page is enough.
    static let dashboardBorder = Color.clear
}

/// IBM Plex Sans, the app's typeface. The font files live in the asset catalog as data sets and
/// are registered once at launch (see `RidgitsFont.registerAll`), so nothing needs listing in Info.plist.
enum RidgitsFont {
    private static let files = [
        "IBMPlexSans-Light", "IBMPlexSans-Regular", "IBMPlexSans-Medium", "IBMPlexSans-SemiBold",
    ]

    /// Call once before any view is drawn.
    static func registerAll() {
        for file in files {
            guard let asset = NSDataAsset(name: file),
                  let provider = CGDataProvider(data: asset.data as CFData),
                  let font = CGFont(provider) else { continue }
            CTFontManagerRegisterGraphicsFont(font, nil)
        }
    }

    /// Plex ships four weights here; heavier requests use SemiBold and lighter ones use Light.
    private static func name(for weight: Font.Weight) -> String {
        switch weight {
        case .ultraLight, .thin, .light: return "IBMPlexSans-Light"
        case .medium: return "IBMPlexSans-Medm"
        case .semibold, .bold, .heavy, .black: return "IBMPlexSans-SmBld"
        default: return "IBMPlexSans"
        }
    }

    /// Fixed-size text in the app's typeface. Sizes are fixed because the layouts were built around them.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(name(for: weight), fixedSize: size)
    }
}

enum RidgitsTypography {
    /// Page titles and large numbers: big and regular weight, as on Home.
    static func display(_ size: CGFloat = 32) -> Font { RidgitsFont.font(size, .regular) }

    static func heroTitle(_ size: CGFloat = 44) -> Font { RidgitsFont.font(size, .regular) }

    static func headline(_ size: CGFloat = 18) -> Font { RidgitsFont.font(size, .semibold) }

    /// Small secondary label above or beside content.
    static func eyebrow(_ size: CGFloat = 11) -> Font { RidgitsFont.font(size + 2, .medium) }

    static func body(_ size: CGFloat = 15) -> Font { RidgitsFont.font(size, .regular) }

    static func caption(_ size: CGFloat = 12) -> Font { RidgitsFont.font(size, .regular) }

    static func label(_ size: CGFloat = 13) -> Font { RidgitsFont.font(size, .medium) }

    static func navLabel(_ size: CGFloat = 13) -> Font { RidgitsFont.font(size, .medium) }

    static func banner(_ size: CGFloat = 10) -> Font { RidgitsFont.font(size, .medium) }

    static func cta(_ size: CGFloat = 15) -> Font { RidgitsFont.font(size, .medium) }

    static func sectionLabel(_ size: CGFloat = 13) -> Font { RidgitsFont.font(size, .medium) }

    /// Codes and other fixed-width text stay in the system monospaced face.
    static func mono(_ size: CGFloat = 18) -> Font {
        .system(size: size, weight: .bold, design: .monospaced)
    }
}

/// Corner radii. One step rounder than the app's original set, and shared by every page
/// including Home, so cards look the same everywhere.
enum RidgitsRadius {
    static let sm: CGFloat = 6
    static let md: CGFloat = 10
    static let lg: CGFloat = 14
    static let xl: CGFloat = 18
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
