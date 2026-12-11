import SwiftUI

/// KeyDo brand colours (see brand/BRAND.md). Charcoal text on cream, charcoal text on coral.
enum Brand {
    static let charcoal = Color(red: 0x1D / 255, green: 0x20 / 255, blue: 0x22 / 255)
    static let cream = Color(red: 0xF8 / 255, green: 0xEF / 255, blue: 0xE1 / 255)
    static let coral = Color(red: 0xFC / 255, green: 0x77 / 255, blue: 0x4D / 255)
    /// Darker coral for small text on cream or white.
    static let coralDark = Color(red: 0xBC / 255, green: 0x3F / 255, blue: 0x17 / 255)
    /// Quiet text on cream: dark enough to read, never a pale opacity.
    static let muted = Color(red: 0.36, green: 0.31, blue: 0.27)
    static let key = Color.white
    static let keyAlt = Color(red: 0.89, green: 0.84, blue: 0.75)
}
