// EzMeQuiet.swift
// "Don't interrupt me". On from the start: KeyDo appears only when it is called.
// While it is on: no questions at launch, no repeated notifications, no window from an accidental second copy,
// the small bar waits for the pointer to rest on it, and it stays out of full-screen films, games and slides.
import Foundation

enum KDQuiet {
    static let key = "keydoQuiet"
    static let doubleCopyKey = "keydoClipboardDoubleCopy"
    static var on: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    /// How long the pointer has to rest on the small bar before it opens.
    static var rest: Double { on ? 0.7 : 0.16 }
    static var doubleCopy: Bool { UserDefaults.standard.bool(forKey: doubleCopyKey) }
}
