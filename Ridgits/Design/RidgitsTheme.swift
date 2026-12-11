import SwiftUI

// MARK: - Ridgits monochromatic palette (matches ridgits web + LinearDesign)

/// The brand palette. Use these for anything that carries colour; greys and surfaces are below.
///
/// Roles:
/// - `sand` and `thistle`: soft backgrounds (lead cards, pills, tags).
/// - `gold`: highlights that sit behind dark text or icons.
/// - `orange`: the one loud accent, for "this is you / you did this" (your bar, a sent poke).
/// - `tawny`: hairlines and borders on sand or thistle.
/// Text on any of these is black; none of them is dark enough to carry white text at small sizes.
enum RidgitsPalette {
    static let gold = Color(hex: 0xCCA250)
    static let thistle = Color(hex: 0xE2DBEE)
    static let orange = Color(hex: 0xE85B23)
    static let tawny = Color(hex: 0x9E6F3D)
    static let sand = Color(hex: 0xEBDAB9)
    static let black = Color.black
    static let white = Color.white
    static let black80 = Color(hex: 0x333333)
    static let black60 = Color(hex: 0x666666)
    static let black40 = Color(hex: 0x999999)
    static let black20 = Color(hex: 0xCCCCCC)

    /// Icon tiles cycle through these so a list of quizzes is colourful but stays on-palette.
    static func tile(_ index: Int) -> (fill: Color, icon: Color) {
        let tiles: [(Color, Color)] = [
            (orange, .white),
            (gold, .black),
            (thistle, .black),
            (tawny, .white),
            (sand, .black),
        ]
        let tile = tiles[((index % tiles.count) + tiles.count) % tiles.count]
        return (fill: tile.0, icon: tile.1)
    }
}

enum RidgitsColors {
    static let feedBackground = Color(hex: 0xFAFAFA)
    static let surface = Color.white
    static let contextBar = Color(hex: 0xF7F7F7)
    static let hoverSurface = Color(hex: 0xF5F5F5)
    static let border = Color(hex: 0xE5E5E5)
    static let optionBorder = Color(hex: 0xCCCCCC)
    static let borderLight = Color(hex: 0xEEEEEE)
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
    static let pokeOrange = RidgitsPalette.orange
    static let assistantDark = Color(hex: 0x141414)
    static let assistantPanel = Color(hex: 0x161616)
    static let dashboardBorder = Color(hex: 0xE0E0E0)
}

enum RidgitsTypography {
    // Editorial type: serif for anything that reads as a headline or a statement, a small
    // monospaced uppercase "eyebrow" for labels, and the plain system face for body and controls.

    static func display(_ size: CGFloat = 32) -> Font {
        .system(size: size, weight: .regular, design: .serif)
    }

    static func heroTitle(_ size: CGFloat = 44) -> Font {
        .system(size: size, weight: .regular, design: .serif)
    }

    /// Serif. Small sizes get a little more weight so they stay legible.
    static func headline(_ size: CGFloat = 18) -> Font {
        .system(size: size, weight: size >= 20 ? .regular : .medium, design: .serif)
    }

    /// Small monospaced label; set it uppercase with `.textCase(.uppercase)` and wide tracking.
    static func eyebrow(_ size: CGFloat = 11) -> Font {
        .system(size: size, weight: .regular, design: .monospaced)
    }

    static func body(_ size: CGFloat = 15) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }

    static func caption(_ size: CGFloat = 12) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }

    static func label(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }

    static func navLabel(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }

    static func banner(_ size: CGFloat = 10) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }

    static func cta(_ size: CGFloat = 15) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }

    static func sectionLabel(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }

    static func mono(_ size: CGFloat = 18) -> Font {
        .system(size: size, weight: .bold, design: .monospaced)
    }
}

enum RidgitsRadius {
    static let sm: CGFloat = 4
    static let md: CGFloat = 6
    static let lg: CGFloat = 8
    static let xl: CGFloat = 12
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
