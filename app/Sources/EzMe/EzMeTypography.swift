// EzMeTypography.swift
// One type scale for KeyDo, following the Zerva design guide (brand/ZERVA-DESIGN.md):
// Plus Jakarta Sans for text, Big Shoulders Display (uppercase) for big headlines.
// If a font file is missing the system font is used, so text is never lost.
import SwiftUI
import CoreText

enum ZervaFonts {
    static func register() {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for f in files where f.pathExtension == "ttf" { CTFontManagerRegisterFontsForURL(f as CFURL, .process, nil) }
    }
    static func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .heavy, .black: name = "PlusJakartaSans-ExtraBold"
        case .bold: name = "PlusJakartaSans-Bold"
        case .semibold: name = "PlusJakartaSans-SemiBold"
        case .medium: name = "PlusJakartaSans-Medium"
        default: name = "PlusJakartaSans-Regular"
        }
        return Font.custom(name, size: size)
    }
    static func display(_ size: CGFloat) -> Font { Font.custom("BigShouldersDisplayThin-Black", size: size) }
}

enum KeyDoType {
    /// Every size below is the original size times 1.2 (+20%), all in Plus Jakarta Sans like WishStudio.
    static let scale: CGFloat = 1.2
    static let hero = ZervaFonts.display(44 * scale)
    static let title = ZervaFonts.text(26 * scale, .bold)
    static let section = ZervaFonts.text(17 * scale, .bold)
    static let rowTitle = ZervaFonts.text(16 * scale, .semibold)
    static let body = ZervaFonts.text(15 * scale)
    static let small = ZervaFonts.text(14 * scale)
    static let caption = ZervaFonts.text(13 * scale, .medium)
    static let code = Font.system(size: 13 * scale, weight: .semibold, design: .monospaced)
}
