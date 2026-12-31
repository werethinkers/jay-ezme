// EzMeWords.swift
// Spelling and translation without a key and without an account: the Mac's own spelling, and the languages that are on the Mac.
import SwiftUI
import AppKit
import NaturalLanguage
#if canImport(Translation)
import Translation
#endif

@MainActor enum KDWords {
    typealias Made = KDBoxDo.Made

    static func language(_ text: String) -> String? { NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue }

    // MARK: Spelling

    static func spelling(_ text: String) -> Made {
        let (fixed, count, known) = fix(text)
        guard known else { return Made(problem: "The Mac does not know the spelling of this language") }
        return count == 0 ? Made(note: "No mistakes found") : Made(text: fixed)
    }

    /// The words with their mistakes corrected, how many there were, and whether the Mac knows the language at all.
    static func fix(_ text: String) -> (String, Int, Bool) {
        let checker = NSSpellChecker.shared, whole = text as NSString, all = NSRange(location: 0, length: whole.length)
        let code = language(text) ?? "en"
        guard let tongue = checker.availableLanguages.first(where: { $0 == code }) ?? checker.availableLanguages.first(where: { $0.hasPrefix(code) }) else { return (text, 0, false) }
        let tag = NSSpellChecker.uniqueSpellDocumentTag()
        defer { checker.closeSpellDocument(withTag: tag) }
        var count = 0, changes: [(range: NSRange, words: String)] = []
        let types = NSTextCheckingResult.CheckingType.spelling.rawValue | NSTextCheckingResult.CheckingType.grammar.rawValue
        let found = checker.check(text, range: all, types: types, options: [.orthography: NSOrthography.defaultOrthography(forLanguage: tongue)], inSpellDocumentWithTag: tag, orthography: nil, wordCount: nil)
        var wrong = 0, words = 0
        text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { _, _, _, _ in words += 1 }
        for one in found {
            if one.resultType == .spelling {
                let word = whole.substring(with: one.range)
                // A name in the middle of a sentence, a code or an address stays as it is.
                guard word.count > 1, word.rangeOfCharacter(from: CharacterSet(charactersIn: "0123456789@/._")) == nil else { continue }
                let before = whole.substring(to: one.range.location).trimmingCharacters(in: .whitespacesAndNewlines), opens = before.isEmpty || ".!?\n".contains(before.last ?? " ")
                if word.first?.isUppercase == true, !opens || word.dropFirst().contains(where: \.isUppercase) { continue }
                wrong += 1
                var better = checker.correction(forWordRange: one.range, in: text, language: tongue, inSpellDocumentWithTag: tag)
                if better == nil { better = checker.guesses(forWordRange: one.range, in: text, language: tongue, inSpellDocumentWithTag: tag)?.first { near($0.lowercased(), word.lowercased()) } }
                guard var right = better, right != word else { continue }
                if word.first?.isUppercase == true { right = right.prefix(1).uppercased() + right.dropFirst() }
                changes.append((one.range, right))
            } else if one.resultType == .grammar {
                for detail in one.grammarDetails ?? [] {
                    guard let inside = (detail["NSGrammarRange"] as? NSValue)?.rangeValue, let better = (detail["NSGrammarCorrections"] as? [String])?.first else { continue }
                    changes.append((NSRange(location: one.range.location + inside.location, length: inside.length), better))
                }
            }
        }
        // Many words unknown: another language written with the same letters, such as Hinglish. Nothing is touched then.
        let judge = NLLanguageRecognizer()
        judge.processString(text)
        let sure = judge.languageHypotheses(withMaximum: 1).first?.value ?? 0
        if words > 3, wrong * 100 > words * (sure > 0.75 ? 50 : 25) { return (text, 0, false) }
        let made = NSMutableString(string: text)
        var end = Int.max
        for change in changes.sorted(by: { $0.range.location > $1.range.location }) where change.range.location + change.range.length <= min(end, made.length) {
            made.replaceCharacters(in: change.range, with: change.words); end = change.range.location; count += 1
        }
        var last = made as String
        func small(_ pattern: String, _ with: String) { let next = last.replacingOccurrences(of: pattern, with: with, options: .regularExpression); if next != last { last = next; count += 1 } }
        if tongue.hasPrefix("en") { small("(?<![\\p{L}\\p{N}.])i(?=(?:['\u{2019}](?:m|ve|ll|d))?[ ,.!?\n])", "I") }
        small("(?i)\\b(\\p{L}{2,}) \\1\\b(?<!that that|had had)", "$1")
        return (last, count, true)
    }

    /// At most two letters apart, so a guess never turns a word into another one.
    private static func near(_ one: String, _ two: String) -> Bool {
        let a = Array(one), b = Array(two)
        guard abs(a.count - b.count) <= 2, !a.isEmpty, !b.isEmpty else { return false }
        var row = Array(0...b.count)
        for i in 1...a.count { var last = row[0]; row[0] = i; for j in 1...b.count { let keep = row[j]; row[j] = min(row[j] + 1, row[j - 1] + 1, last + (a[i - 1] == b[j - 1] ? 0 : 1)); last = keep } }
        return row[b.count] <= 2
    }

    // MARK: Translation

    static let codes = ["English": "en", "Spanish": "es", "French": "fr", "German": "de", "Italian": "it", "Portuguese": "pt", "Dutch": "nl", "Polish": "pl", "Turkish": "tr", "Russian": "ru", "Ukrainian": "uk", "Arabic": "ar", "Hindi": "hi", "Chinese": "zh-Hans", "Japanese": "ja", "Korean": "ko", "Vietnamese": "vi", "Thai": "th", "Indonesian": "id"]

    static func translate(_ text: String, to name: String) async -> Made {
        guard let code = codes[name] else { return Made(problem: "I do not know that language yet") }
        if let from = language(text), from == code || from.prefix(2) == code.prefix(2) { return Made(problem: "This is " + name + " already") }
        if let made = await here(text, code) { return Made(text: made) }
        #if canImport(Translation)
        // The Mac fetches a language once, when the person agrees in Apple's own window. After that it works without the internet.
        if #available(macOS 15.0, *), let from = language(text), await LanguageAvailability().status(from: Locale.Language(identifier: from), to: Locale.Language(identifier: code)) != .unsupported {
            switch await KDTranslateWindow.ask(text, from: from, to: code, name: name) {
            case .made(let words): return Made(text: words)
            case .closed: return Made(quiet: true)
            case .web: break
            }
        }
        #endif
        // Google's page, with the words already in it.
        var page = URLComponents(string: "https://translate.google.com/")
        page?.queryItems = [URLQueryItem(name: "sl", value: "auto"), URLQueryItem(name: "tl", value: code == "zh-Hans" ? "zh-CN" : code), URLQueryItem(name: "text", value: String(text.prefix(4000))), URLQueryItem(name: "op", value: "translate")]
        guard let url = page?.url, NSWorkspace.shared.open(url) else { return Made(problem: "That did not work") }
        return Made(quiet: true)
    }

    /// Apple's translation on this Mac, when both languages are there.
    static func here(_ text: String, _ code: String) async -> String? {
        #if canImport(Translation)
        if #available(macOS 26.0, *), let from = language(text) {
            let one = Locale.Language(identifier: from), two = Locale.Language(identifier: code)
            guard await LanguageAvailability().status(from: one, to: two) == .installed else { return nil }
            let session = TranslationSession(installedSource: one, target: two)
            return try? await session.translate(text).targetText
        }
        #endif
        return nil
    }
}

#if canImport(Translation)
/// Apple's translation needs a window for its question about fetching a language. This is that window.
@available(macOS 15.0, *)
@MainActor final class KDTranslateWindow: NSObject, NSWindowDelegate {
    enum End { case made(String), closed, web }
    private static var now: KDTranslateWindow?
    private var window: NSWindow?
    private var next: CheckedContinuation<End, Never>?

    static func ask(_ text: String, from: String, to: String, name: String) async -> End {
        now?.finish(.closed)
        let one = KDTranslateWindow()
        now = one
        return await withCheckedContinuation { next in one.next = next; one.show(text, from, to, name) }
    }

    private func show(_ text: String, _ from: String, _ to: String, _ name: String) {
        let made = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 230), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        made.titlebarAppearsTransparent = true
        made.title = "Translate"
        made.titleVisibility = .hidden
        made.isReleasedWhenClosed = false
        made.delegate = self
        made.contentView = NSHostingView(rootView: KDTranslateView(text: text, from: from, to: to, name: name) { [weak self] end in self?.finish(end) })
        made.center()
        window = made
        NSApp.activate(ignoringOtherApps: true)
        made.makeKeyAndOrderFront(nil)
    }
    private func finish(_ end: End) {
        guard let next else { return }
        self.next = nil
        window?.delegate = nil
        window?.close()
        window = nil
        if KDTranslateWindow.now === self { KDTranslateWindow.now = nil }
        next.resume(returning: end)
    }
    func windowWillClose(_ notification: Notification) { finish(.closed) }
}

@available(macOS 15.0, *)
private struct KDTranslateView: View {
    var text: String, from: String, to: String, name: String
    var done: (KDTranslateWindow.End) -> Void
    @State private var wanted: TranslationSession.Configuration?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Translate into " + name).font(ZervaFonts.text(19, .bold)).tracking(-0.4).foregroundStyle(Butter.cocoa)
            Text(failed ? "That did not work here." : "Your Mac gets this language once. After that it works without the internet.").font(ZervaFonts.text(14.5)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                if failed { Button("Try again") { failed = false; wanted?.invalidate() }.buttonStyle(.kdProminent) } else { ProgressView().controlSize(.small) }
                Spacer(minLength: 0)
                Button("Use Google Translate") { done(.web) }.buttonStyle(.kdBordered)
            }
        }
        .padding(.horizontal, 24).padding(.top, 40).padding(.bottom, 22).frame(width: 400, height: 230, alignment: .topLeading).background(Butter.butter)
        .onAppear { wanted = TranslationSession.Configuration(source: Locale.Language(identifier: from), target: Locale.Language(identifier: to)) }
        .translationTask(wanted) { session in
            do { let made = try await session.translate(text); done(.made(made.targetText)) } catch is CancellationError {} catch { failed = true }
        }
    }
}
#endif
