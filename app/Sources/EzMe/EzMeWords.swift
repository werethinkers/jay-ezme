// EzMeWords.swift
// Spelling and translation without a key and without an account: the Mac's own spelling, and the languages that are on the Mac.
import SwiftUI
import AppKit
import NaturalLanguage
#if canImport(Translation)
import Translation
#endif

/// The first answer counts, whichever comes: the work or the time limit.
private final class KDOnce<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var next: CheckedContinuation<T?, Never>?
    init(_ next: CheckedContinuation<T?, Never>) { self.next = next }
    func end(_ value: T?) { lock.lock(); let waiting = next; next = nil; lock.unlock(); waiting?.resume(returning: value) }
}

@MainActor enum KDWords {
    typealias Made = KDBoxDo.Made

    static func language(_ text: String) -> String? { NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue }

    /// Gives up after a while, so a service of the Mac that does not answer never holds KeyDo up.
    static func within<T: Sendable>(_ seconds: Double, _ work: @escaping @Sendable () async -> T?) async -> T? {
        await withCheckedContinuation { (next: CheckedContinuation<T?, Never>) in
            let once = KDOnce(next)
            Task.detached { once.end(await work()) }
            Task.detached { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); once.end(nil) }
        }
    }

    // MARK: Spelling

    static func spelling(_ text: String) -> Made {
        let (fixed, count, known) = fix(text)
        guard known else { return Made(problem: "The Mac does not know the spelling of this language") }
        return count == 0 ? Made(note: "No mistakes found") : Made(text: fixed)
    }

    /// The languages whose spelling the Mac knows well. For others it can search for a suggestion for minutes.
    private static let spelled = ["en", "es", "fr", "de", "it", "pt", "nl", "sv", "da", "nb"]

    /// The words with their mistakes corrected, how many there were, and whether the Mac knows the language at all.
    static func fix(_ text: String) -> (String, Int, Bool) {
        let whole = text as NSString, all = NSRange(location: 0, length: whole.length)
        var words = 0
        text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { _, _, _, _ in words += 1 }
        guard words > 0 else { return (text, 0, true) }
        let judge = NLLanguageRecognizer()
        judge.processString(text)
        let guess = judge.languageHypotheses(withMaximum: 1).first, sure = guess?.value ?? 0
        // Two or three words say little about a language: then it is taken for the Mac's own, or for English.
        let code = words < 4 ? (Locale.preferredLanguages.first.map { String($0.prefix(2)) }.flatMap { spelled.contains($0) ? $0 : nil } ?? "en") : guess?.key.rawValue ?? ""
        let checker = NSSpellChecker.shared
        guard spelled.contains(code), let tongue = checker.availableLanguages.first(where: { $0 == code }) ?? checker.availableLanguages.first(where: { $0.hasPrefix(code) }) else { return (text, 0, false) }
        let tag = NSSpellChecker.uniqueSpellDocumentTag()
        defer { checker.closeSpellDocument(withTag: tag) }
        let types = NSTextCheckingResult.CheckingType.spelling.rawValue | NSTextCheckingResult.CheckingType.grammar.rawValue
        let found = checker.check(text, range: all, types: types, options: [.orthography: NSOrthography.defaultOrthography(forLanguage: tongue)], inSpellDocumentWithTag: tag, orthography: nil, wordCount: nil)
        // A name in the middle of a sentence, a code or an address stays as it is.
        let wrong = found.filter { one in
            guard one.resultType == .spelling else { return false }
            let word = whole.substring(with: one.range)
            guard word.count > 1, word.rangeOfCharacter(from: CharacterSet(charactersIn: "0123456789@/._")) == nil else { return false }
            let before = whole.substring(to: one.range.location).trimmingCharacters(in: .whitespacesAndNewlines), opens = before.isEmpty || ".!?".contains(before.last ?? " ")
            return word.first?.isUppercase != true || opens && !word.dropFirst().contains(where: \.isUppercase)
        }
        // Many words unknown: another language written with the same letters, such as Hinglish. Nothing is touched, and nothing is looked up.
        if words > 3, wrong.count * 100 > words * (sure > 0.75 ? 50 : 25) { return (text, 0, false) }
        var count = 0, changes: [(range: NSRange, words: String)] = []
        for one in wrong.prefix(200) {
            let word = whole.substring(with: one.range)
            var better = checker.correction(forWordRange: one.range, in: text, language: tongue, inSpellDocumentWithTag: tag)
            if better == nil { better = checker.guesses(forWordRange: one.range, in: text, language: tongue, inSpellDocumentWithTag: tag)?.first { near($0.lowercased(), word.lowercased()) } }
            guard var right = better, right != word else { continue }
            if word.first?.isUppercase == true { right = right.prefix(1).uppercased() + right.dropFirst() }
            changes.append((one.range, right))
        }
        for one in found where one.resultType == .grammar {
            for detail in one.grammarDetails ?? [] {
                guard let inside = (detail["NSGrammarRange"] as? NSValue)?.rangeValue, let better = (detail["NSGrammarCorrections"] as? [String])?.first else { continue }
                changes.append((NSRange(location: one.range.location + inside.location, length: inside.length), better))
            }
        }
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
        if #available(macOS 15.0, *), let from = language(text), await within(4, { await LanguageAvailability().status(from: Locale.Language(identifier: from), to: Locale.Language(identifier: code)) == .supported }) == true {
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
            guard await within(4, { await LanguageAvailability().status(from: Locale.Language(identifier: from), to: Locale.Language(identifier: code)) == .installed }) == true else { return nil }
            return await within(20) {
                let session = TranslationSession(installedSource: Locale.Language(identifier: from), target: Locale.Language(identifier: code))
                return try? await session.translate(text).targetText
            }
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
