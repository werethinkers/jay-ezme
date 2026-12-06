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
    static let hero = ZervaFonts.display(40)
    static let title = ZervaFonts.text(22, .bold)
    static let section = ZervaFonts.text(15, .bold)
    static let rowTitle = ZervaFonts.text(14, .semibold)
    static let body = ZervaFonts.text(13)
    static let small = ZervaFonts.text(12)
    static let caption = ZervaFonts.text(11, .medium)
    static let code = Font.system(size: 13, weight: .semibold, design: .monospaced)
}
