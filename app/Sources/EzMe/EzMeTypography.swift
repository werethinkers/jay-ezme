// EzMeTypography.swift
// One type scale for KeyDo, following the Zerva design guide (brand/ZERVA-DESIGN.md):
// Inter for text and Inter Tight ExtraBold for big headlines (the VideoCat-style look; the older Plus Jakarta Sans and Big Shoulders files stay in the bundle).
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
        // Inter for reading, Inter Tight (the tight, heavy grotesque of the headlines) for bold text from 18 pt up.
        let name: String
        let tight = size >= 18
        switch weight {
        case .heavy, .black: name = tight ? "InterTight-ExtraBold" : "Inter-Bold"
        case .bold: name = tight ? "InterTight-Bold" : "Inter-Bold"
        case .semibold: name = tight ? "InterTight-SemiBold" : "Inter-SemiBold"
        case .medium: name = "Inter-Medium"
        default: name = "Inter-Regular"
        }
        return Font.custom(name, size: size)
    }
    static func display(_ size: CGFloat) -> Font { Font.custom("InterTight-ExtraBold", size: size) }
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
