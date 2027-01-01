import CoreText
import SwiftUI
import UIKit

/// KeyDo's look on iPhone, taken from the new Mac app (EzMeButter.swift, EzMePill.swift): a soft grey page, white cards,
/// a charcoal dock, coral for the one thing to press, and the always-dark panel the popup uses. It follows the phone's
/// light or dark setting, and the keyboard is always dark like the Mac popup.
enum Butter {
    static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        func make(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let day = make(light), night = make(dark)
        return Color(UIColor { $0.userInterfaceStyle == .dark ? night : day })
    }
    /// The page.
    static let butter = pair(0xE9EDEF, 0x17191D)
    /// Bars and sheets.
    static let cream = pair(0xF6F8F9, 0x1D2024)
    /// Text and icons.
    static let cocoa = pair(0x1D2022, 0xEDEFF1)
    static let coral = pair(0xFC774D, 0xFF835C)
    /// Hairlines and borders.
    static let honey = pair(0xD5DADE, 0x363B42)
    /// Cards and fields.
    static let surface = pair(0xFFFFFF, 0x23272C)
    /// Quiet tiles on a card.
    static let tile = pair(0xE9EDEF, 0x2E3339)
    /// Quiet text: dark enough to read in both looks.
    static let inkMuted = pair(0x535A60, 0xB5BDC3)
    /// Text and icons on coral (white on coral is too pale).
    static let onCoral = Color(red: 0.114, green: 0.125, blue: 0.133)
    /// The chosen chip or tab, and its text.
    static let chosen = pair(0x1D2022, 0x454C55)
    static let chosenInk = Color.white
    static let leaf = pair(0x2F7A5C, 0x74C7A2)
    /// The dock.
    static let deep = pair(0x1D2022, 0x0E1012)
    static let dockChosen = pair(0xFFFFFF, 0x363C44)
    static let dockInk = pair(0x1D2022, 0xFFFFFF)
    static let dockLine = pair(0x1D2022, 0x2C3137)
}

/// The popup's own colours: always dark, whatever the phone is set to.
enum PillLook {
    static let coral = Color(red: 0.988, green: 0.467, blue: 0.302)
    static let cream = Color.white
    static let quiet = Color(red: 0.710, green: 0.741, blue: 0.765)
    static let ink = Color(red: 0.114, green: 0.125, blue: 0.133)
    static let panel = Color(red: 0.086, green: 0.094, blue: 0.106)
    static let floor = Color(red: 0.047, green: 0.051, blue: 0.059)
}

/// Instrument Sans, the Mac app's font. If the files are missing the system font is used.
enum ZervaFonts {
    private static var registered = false

    static func register() {
        guard !registered else { return }
        registered = true
        for name in ["InstrumentSans-Regular", "InstrumentSans-Medium", "InstrumentSans-SemiBold", "InstrumentSans-Bold"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    static func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "InstrumentSans-Bold"
        case .semibold: name = "InstrumentSans-SemiBold"
        case .medium: name = "InstrumentSans-Medium"
        default: name = "InstrumentSans-Regular"
        }
        return Font.custom(name, size: size)
    }
}

/// The KeyDo mark: a key with a K and a coral arrow. Same drawing as the Mac app.
struct KDMark: View {
    var size: CGFloat = 32
    /// True on charcoal and other dark surfaces: a white key with a charcoal K.
    var onDark = false

    var body: some View {
        Canvas { context, canvas in
            let unit = canvas.width / 96
            let top: Color = onDark ? .white : Color(red: 0.114, green: 0.125, blue: 0.133)
            let edge: Color = onDark ? Color(red: 0.682, green: 0.714, blue: 0.737) : .black
            let letter: Color = onDark ? Color(red: 0.114, green: 0.125, blue: 0.133) : .white
            func key(_ y: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: 4 * unit, y: y * unit, width: 88 * unit, height: 84 * unit), cornerRadius: 24 * unit, style: .continuous)
            }
            func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> Path {
                var path = Path()
                path.move(to: CGPoint(x: x1 * unit, y: y1 * unit))
                path.addLine(to: CGPoint(x: x2 * unit, y: y2 * unit))
                return path
            }
            let stroke = StrokeStyle(lineWidth: 12 * unit, lineCap: .round)
            context.fill(key(10), with: .color(edge))
            context.fill(key(2), with: .color(top))
            context.stroke(line(62, 23, 43, 41), with: .color(letter), style: stroke)
            context.stroke(line(47, 47, 64, 65), with: .color(top), style: StrokeStyle(lineWidth: 20 * unit, lineCap: .round))
            context.stroke(line(33, 23, 33, 65), with: .color(letter), style: stroke)
            context.stroke(line(48, 48, 64, 65), with: .color(Butter.coral), style: stroke)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("KeyDo")
    }
}

extension View {
    /// A white card with a hairline border.
    func kdCard(padding: CGFloat = 16, radius: CGFloat = 20) -> some View {
        self.padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Butter.surface))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Butter.honey, lineWidth: 1))
    }

    /// A text field: white (or dark grey) field, hairline border, clear text.
    func kdField() -> some View {
        self.font(ZervaFonts.text(16, .medium))
            .foregroundColor(Butter.cocoa)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Butter.surface))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Butter.honey, lineWidth: 1))
    }
}

/// A small chip: charcoal when chosen, white with a hairline otherwise.
struct KDChip: View {
    let title: String
    var symbol: String? = nil
    var chosen = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol = symbol { Image(systemName: symbol).font(.system(size: 12, weight: .semibold)) }
                Text(title).font(ZervaFonts.text(14, .semibold)).lineLimit(1)
            }
            .foregroundColor(chosen ? Butter.chosenInk : Butter.cocoa)
            .padding(.horizontal, 13).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(chosen ? Butter.chosen : Butter.surface))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(chosen ? Color.clear : Butter.honey, lineWidth: 1))
        }
        .buttonStyle(KDPressStyle(scale: 0.93))
    }
}

/// The page behind every screen.
struct KDScreen<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            Butter.butter.ignoresSafeArea()
            content()
        }
        .foregroundColor(Butter.cocoa)
    }
}

/// The heading of a block on a page.
struct KDHeading: View {
    let text: String
    var body: some View {
        Text(text).font(ZervaFonts.text(13, .bold)).foregroundColor(Butter.inkMuted).textCase(.uppercase).tracking(0.6)
    }
}
