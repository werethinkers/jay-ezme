import SwiftUI
import UIKit

/// The state behind the keyboard's screen.
final class KeyboardModel: ObservableObject {
    enum Mode { case type, shortcuts, features }

    @Published var mode: Mode = .type
    @Published var shifted = true
    @Published var symbols = false
    @Published var shortcuts: [Shortcut] = []
    @Published var suggestions: [Shortcut] = []
    @Published var features: [any KeyDoFeature] = []
    @Published var notice: String?

    weak var vc: KeyboardViewController?

    /// Re-read the text field, the saved shortcuts and which features can work right now.
    func refresh() {
        guard let vc = vc else { return }
        shortcuts = SharedStore.shortcuts

        let before = vc.textBefore
        let word = Self.currentWord(in: before)
        if word.isEmpty {
            suggestions = []
        } else {
            let lowered = word.lowercased()
            suggestions = Array(shortcuts.filter { $0.key.lowercased().hasPrefix(lowered) }.prefix(6))
        }

        if before.isEmpty || before.hasSuffix(". ") || before.hasSuffix("? ") || before.hasSuffix("! ") || before.hasSuffix("\n") {
            shifted = true
        }

        let fullAccess = vc.hasFullAccess
        let environment = FeatureEnvironment(
            hasFullAccess: fullAccess,
            hasText: !vc.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            clipboardHasText: fullAccess && UIPasteboard.general.hasStrings,
            installedSchemes: SharedStore.installedSchemes)
        features = FeatureRegistry.available(in: environment)
    }

    /// The letters typed since the last space.
    static func currentWord(in text: String) -> String {
        String(text.reversed().prefix(while: { !$0.isWhitespace }).reversed())
    }

    func type(_ text: String) {
        vc?.insert(text)
        if shifted, text.first?.isLetter == true { shifted = false }
        refresh()
    }

    func backspace() {
        vc?.deleteBackward(count: 1)
        refresh()
    }

    func space() { type(" ") }
    func newline() { type("\n") }

    /// Replace the word being typed with the shortcut's text. If the word does not belong to
    /// this shortcut, the text is simply inserted.
    func expand(_ shortcut: Shortcut) {
        guard let vc = vc else { return }
        let word = Self.currentWord(in: vc.textBefore)
        if !word.isEmpty, shortcut.key.lowercased().hasPrefix(word.lowercased()) {
            vc.deleteBackward(count: word.count)
        }
        vc.insert(shortcut.text)
        refresh()
    }

    func run(_ feature: any KeyDoFeature) {
        guard let vc = vc else { return }
        feature.perform(host: vc)
        refresh()
    }

    func nextKeyboard() {
        vc?.nextKeyboard()
    }

    func notify(_ message: String) {
        notice = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.notice == message { self?.notice = nil }
        }
    }
}
