// EzMeZerva.swift
// Zerva design tokens (from zerva-ai.pages.dev): near-black surfaces, warm cream text, peach accent,
// big rounded cards and pill buttons. Use these for new and redesigned screens.
// Readable on its own surface: text is always cream on dark or ink on the peach accent.
import SwiftUI

enum Zerva {
    static let bg = Color(red: 0.035, green: 0.035, blue: 0.043)        // #09090b
    static let panel = Color(red: 0.071, green: 0.071, blue: 0.082)     // #121215
    static let panel2 = Color(red: 0.094, green: 0.094, blue: 0.110)    // #18181c
    static let line = Color.white.opacity(0.08)
    static let text = Color(red: 0.961, green: 0.937, blue: 0.902)      // #f5efe6
    static let muted = Color(red: 0.961, green: 0.937, blue: 0.902).opacity(0.72)
    static let accent = Color(red: 0.949, green: 0.788, blue: 0.659)    // #f2c9a8
    static let accent2 = Color(red: 0.914, green: 0.706, blue: 0.545)   // #e9b48b
    static let ink = Color(red: 0.106, green: 0.075, blue: 0.055)       // #1b130e
    static let cardRadius: CGFloat = 22
    static let fieldRadius: CGFloat = 18
    static let bigRadius: CGFloat = 28
    static let gradient = LinearGradient(colors: [Color(red: 0.969, green: 0.851, blue: 0.749), accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct ZervaPillButton: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ZervaFonts.text(13, .heavy))
            .foregroundColor(filled ? Zerva.ink : Zerva.text)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Capsule().fill(filled ? AnyShapeStyle(Zerva.gradient) : AnyShapeStyle(Color.white.opacity(0.06))))
            .overlay(Capsule().stroke(filled ? Color.clear : Zerva.line, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

extension View {
    /// Zerva card: panel surface, 22 pt corners, hairline border.
    func zervaCard(_ radius: CGFloat = Zerva.cardRadius) -> some View {
        self.padding(14)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Zerva.panel))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Zerva.line, lineWidth: 1))
    }
}

/// Look switch for WishStudio: Zerva dark (default) or light cream. Read when a screen is drawn;
/// the switch refreshes WishStudio so every colour changes at once.
enum WZ {
    static let key = Butter.darkKey
    static var light: Bool { !Butter.isDark }
    static var scheme: ColorScheme { light ? .light : .dark }
    static var bg: Color { light ? Color(red: 0.976, green: 0.969, blue: 0.953) : Zerva.bg }
    static var panel: Color { light ? Color(red: 1, green: 0.996, blue: 0.98) : Zerva.panel }
    static var panel2: Color { light ? Color(red: 0.957, green: 0.937, blue: 0.910) : Zerva.panel2 }
    static var line: Color { light ? Color(red: 0.906, green: 0.878, blue: 0.843) : Zerva.line }
    static var text: Color { light ? Color(red: 0.149, green: 0.133, blue: 0.122) : Zerva.text }
    static var muted: Color { light ? Color(red: 0.396, green: 0.373, blue: 0.345) : Zerva.muted }
    static var accent: Color { light ? Color(red: 0.663, green: 0.251, blue: 0.176) : Zerva.accent }
    /// Text and icons placed on an accent-coloured button.
    static var ink: Color { light ? .white : Zerva.ink }
    static var gradient: LinearGradient {
        light ? LinearGradient(colors: [Color(red: 0.76, green: 0.32, blue: 0.23), Color(red: 0.663, green: 0.251, blue: 0.176)], startPoint: .topLeading, endPoint: .bottomTrailing) : Zerva.gradient
    }
    static var stage: Color { light ? Color(red: 0.949, green: 0.929, blue: 0.902) : Color(red: 0.055, green: 0.055, blue: 0.065) }
    static var green: Color { light ? Color(red: 0.227, green: 0.396, blue: 0.306) : Color(red: 0.56, green: 0.83, blue: 0.66) }
    /// The royal accent: warm gold, used for hairlines and small headings.
    static var gold: Color { light ? Color(red: 0.72, green: 0.53, blue: 0.16) : Color(red: 0.85, green: 0.69, blue: 0.40) }
    static var goldLine: LinearGradient { LinearGradient(colors: [gold.opacity(0.55), gold.opacity(0.12), gold.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing) }
    static let cardRadius: CGFloat = 22
    static let bigRadius: CGFloat = 28
    static var display: (CGFloat) -> Font { { ZervaFonts.display($0) } }
}

/// Sun / moon button that switches WishStudio between the dark Zerva look and the light cream look.
struct WishThemeToggle: View {
    @AppStorage(Butter.darkKey) private var dark = false
    var body: some View {
        Button { dark.toggle(); NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua) } label: {
            Label(dark ? "Light" : "Dark", systemImage: dark ? "sun.max.fill" : "moon.fill")
                .font(ZervaFonts.text(12, .bold))
        }
        .buttonStyle(.kdBordered).controlSize(.small)
        .help(dark ? "Switch the whole app to the light look" : "Switch the whole app to the dark look")
    }
}
