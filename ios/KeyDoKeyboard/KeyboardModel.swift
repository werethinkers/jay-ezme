import SwiftUI
import UIKit

/// The state behind the keyboard's screen.
final class KeyboardModel: ObservableObject {
    /// `.type` is the popup (the list of shortcuts, like the Mac popup) over the keys; `.tools` is the tools grid.
    enum Mode { case type, tools }

    @Published var mode: Mode = .type
    @Published var shifted = true
    @Published var symbols = false
    @Published var shortcuts: [Shortcut] = []
    /// What the popup lists: the shortcuts that fit the word being typed.
    @Published var results: [Shortcut] = []
    /// The word being typed, which is what the popup searches for.
    @Published var query = ""
    @Published var groups: [String] = []
    /// A group chosen in the popup, or nil for all.
    @Published var group: String?
    @Published var features: [any KeyDoFeature] = []
    @Published var notice: String?

    weak var vc: KeyboardViewController?

    private var loaded = false
    private var schemes: Set<String> = []
    /// The saved shortcuts and switches, read once each time the keyboard opens.
    func reload() { shortcuts = SharedStore.shortcuts; schemes = SharedStore.installedSchemes; loaded = true }

    /// Re-read the text field, the saved shortcuts and which features can work right now.
    func refresh() {
        guard let vc = vc else { return }
        if !loaded { reload() }

        let before = vc.textBefore
        let word = Self.currentWord(in: before)
        query = word
        groups = Array(Set(shortcuts.map { $0.group })).sorted()
        if let chosen = group, !groups.contains(chosen) { group = nil }
        let pool = group == nil ? shortcuts : shortcuts.filter { $0.group == group }
        results = Self.rank(pool, word: word)

        if before.isEmpty || before.hasSuffix(". ") || before.hasSuffix("? ") || before.hasSuffix("! ") || before.hasSuffix("\n") {
            shifted = true
        }

        let fullAccess = vc.hasFullAccess
        let environment = FeatureEnvironment(
            hasFullAccess: fullAccess,
            hasText: !vc.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            clipboardHasText: fullAccess && UIPasteboard.general.hasStrings,
            installedSchemes: schemes)
        features = FeatureRegistry.available(in: environment)
    }

    /// The letters typed since the last space.
    static func currentWord(in text: String) -> String {
        String(text.reversed().prefix(while: { !$0.isWhitespace }).reversed())
    }

    /// The shortcuts that fit the word: those whose letters start with it first, then the rest that contain it.
    static func rank(_ pool: [Shortcut], word: String) -> [Shortcut] {
        guard !word.isEmpty else { return Array(pool.prefix(60)) }
        let w = word.lowercased()
        let starts = pool.filter { $0.key.lowercased().hasPrefix(w) }
        let rest = pool.filter { !$0.key.lowercased().hasPrefix(w) && ($0.key.lowercased().contains(w) || $0.name.lowercased().contains(w)) }
        return Array((starts + rest).prefix(60))
    }

    static func fits(_ shortcut: Shortcut, word: String) -> Bool {
        let w = word.lowercased()
        return shortcut.key.lowercased().contains(w) || shortcut.name.lowercased().contains(w)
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

    /// Replace the word being typed with the shortcut's text. If the word has nothing to do with
    /// this shortcut, the text is simply inserted.
    func expand(_ shortcut: Shortcut) {
        guard let vc = vc else { return }
        let word = Self.currentWord(in: vc.textBefore)
        if !word.isEmpty, Self.fits(shortcut, word: word) {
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
