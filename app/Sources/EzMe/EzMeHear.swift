// EzMeHear.swift
// Hearing well. On macOS 26 Apple's newest speech model listens on this Mac, next to the older recogniser that can be given names.
// The new one writes the sentence, the older one helps with names, and a last look puts right the name of the person and of people they write to.
// Nothing here touches the keyboard.
import SwiftUI
import AppKit
import AVFoundation
import Speech

/// Something that takes sound and gives words.
protocol KDEar: AnyObject {
    func add(_ buffer: AVAudioPCMBuffer)
    /// No more sound. The last words still come.
    func end()
    func cancel()
}

enum KDEars {
    /// What the newest model is doing, for Settings.
    enum State: String { case ready, loading, missing, old }
    @MainActor static var state: State = .old

    /// The language to listen in. A Mac set to English in India listens in Indian English unless Settings say otherwise.
    static func languages(chosen: String, here: Locale = .current) -> [String] {
        var ids: [String] = []
        if !chosen.isEmpty { ids.append(chosen) }
        let code = here.language.languageCode?.identifier ?? "en", region = here.region?.identifier ?? ""
        if !region.isEmpty { ids.append(code + "-" + region) }
        ids.append(here.identifier.components(separatedBy: "@")[0].replacingOccurrences(of: "_", with: "-"))
        if region == "IN" { ids.append("en-IN") }
        ids.append("en-US")
        var seen = Set<String>()
        return ids.filter { seen.insert($0.lowercased()).inserted }
    }
    static var chosen: String { UserDefaults.standard.string(forKey: VoiceKeys.locale) ?? "" }

    /// Gets the newest model onto this Mac before it is needed. Apple keeps it for all apps; it is free.
    @MainActor static func prepare() {
        guard #available(macOS 26.0, *) else { return }
        Task { @MainActor in state = await KDNewEar.prepare(languages(chosen: chosen)) }
    }

    @MainActor static func open(names: [String], heard: @escaping @Sendable (String) -> Void, ended: @escaping @Sendable () -> Void) async -> KDEar? {
        guard #available(macOS 26.0, *) else { return nil }
        // Apple's newest model is used when it answers at once. When it does not, the older listener does the work, and nobody waits.
        let ids = languages(chosen: chosen)
        let made = await within(2.5, Task { await KDNewEar.make(ids, names: names, heard: heard, ended: ended) })
        state = made == nil ? (state == .ready ? .missing : state) : .ready
        return made
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var used = false
        func first() -> Bool { lock.lock(); defer { lock.unlock() }; if used { return false }; used = true; return true }
    }
    @available(macOS 26.0, *)
    private static func within(_ seconds: Double, _ work: Task<KDNewEar?, Never>) async -> KDNewEar? {
        await withCheckedContinuation { (next: CheckedContinuation<KDNewEar?, Never>) in
            let once = Once()
            Task { let made = await work.value; if once.first() { next.resume(returning: made) } else { made?.cancel() } }
            Task { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); if once.first() { work.cancel(); next.resume(returning: nil) } }
        }
    }

    // MARK: Two listeners, one sentence

    private static func like(_ words: [String], _ name: [String]) -> Double {
        let a = words.joined(), b = name.joined()
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        if a == b { return 1 }
        let left = KDMatch.sound(a), right = KDMatch.sound(b)
        return max(KDMatch.close(a, b), left.count > 2 && left == right ? 0.9 : 0, KDMatch.close(left, right) * 0.8)
    }

    /// `new` is the better sentence, `old` came from the listener that knows the names. A name that only `old` has is put where `new` has something that sounds like it.
    static func join(_ new: String, _ old: String, names: [String]) -> String {
        if new.isEmpty { return old }
        if old.isEmpty { return new }
        var words = new.split(separator: " ").map(String.init)
        let other = KDMatch.split(old)
        for name in names {
            let parts = KDMatch.split(name)
            guard !parts.isEmpty, parts.joined().count > 3, other.count >= parts.count, !(" " + KDMatch.split(words.joined(separator: " ")).joined(separator: " ") + " ").contains(" " + parts.joined(separator: " ") + " ") else { continue }
            guard let at = (0...(other.count - parts.count)).first(where: { Array(other[$0..<($0 + parts.count)]) == parts }) else { continue }
            var best: (from: Int, count: Int, score: Double)?
            for count in 1...(parts.count + 2) where count <= words.count {
                for from in 0...(words.count - count) where abs(from - at) <= 3 {
                    let score = like(KDMatch.split(words[from..<(from + count)].joined(separator: " ")), parts)
                    if score > (best?.score ?? 0) { best = (from, count, score) }
                }
            }
            if let best, best.score >= 0.5 { words = put(name, in: words, best.from, best.count) }
        }
        return words.joined(separator: " ")
    }

    private static func put(_ name: String, in words: [String], _ from: Int, _ count: Int) -> [String] {
        let last = words[from + count - 1]
        var tail = String(last.reversed().prefix { ".,!?;:".contains($0) }.reversed())
        // The point after a single letter belongs to the letter, not to the sentence.
        if tail == ".", last.count == 2, from + count < words.count { tail = "" }
        let owned = last.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").hasSuffix("'s" + tail)
        return Array(words[..<from]) + [name + (owned ? "\u{2019}s" : "") + tail] + Array(words[(from + count)...])
    }

    // MARK: The name

    static let soundsKey = "keydoNameSounds"
    /// Real words that this Mac hears for the name ("orange" for Arinjay). They count only where a name belongs.
    static var sounds: [String] { UserDefaults.standard.stringArray(forKey: soundsKey) ?? [] }

    private static let before: [[String]] = [["i", "am"], ["im"], ["my", "name", "is"], ["name", "is"], ["call", "me"], ["hello"], ["hi"], ["hey"], ["morning"], ["afternoon"], ["evening"], ["regards"], ["myself"], ["dear"]]

    /// Puts the name right wherever something that is no word sounds like it, and where a name belongs also when it is a word.
    /// `known` says if something is an everyday word.
    static func name(_ name: String, in text: String, sounds: [String] = [], known: (String) -> Bool) -> String {
        let wanted = KDMatch.split(name)
        guard wanted.count == 1, let target = wanted.first, target.count > 3 else { return text }
        var words = text.split(separator: " ").map(String.init), from = 0
        while from < words.count {
            // It is right already.
            let own = KDMatch.split(words[from])
            if own == [target] || own == [target + "s"] { from += 1; continue }
            var hit: (count: Int, score: Double)?
            for count in 1...3 where from + count <= words.count {
                let parts = KDMatch.split(words[from..<(from + count)].joined(separator: " ")), joined = parts.joined()
                guard !joined.isEmpty, !parts.contains(target), abs(joined.count - target.count) <= 3 else { continue }
                // A sentence that ends in between is two things, not one name.
                if count > 1, words[from..<(from + count - 1)].contains(where: { $0.hasSuffix(".") || $0.hasSuffix(",") || $0.hasSuffix("?") }) { continue }
                let plain = joined.hasSuffix("s") && !target.hasSuffix("s") ? String(joined.dropLast()) : joined
                let left = KDMatch.sound(plain), right = KDMatch.sound(target), letters = max(KDMatch.close(joined, target), KDMatch.close(plain, target))
                let taught = sounds.contains(parts.joined(separator: " "))
                // "Marin J": a single letter that is no word is the end of a name.
                let stray = parts.count > 1 && parts.last?.count == 1 && parts.last != "a" && parts.last != "i"
                guard taught || left == right || (letters >= (stray ? 0.55 : 0.7) && KDMatch.close(left, right) >= 0.7) else { continue }
                let everyday = parts.allSatisfy { ($0.count > 1 || $0 == "a" || $0 == "i") && known($0) }
                if everyday {
                    let lead = KDMatch.split(words[..<from].suffix(3).joined(separator: " "))
                    let place = before.contains { lead.count >= $0.count && Array(lead.suffix($0.count)) == $0 }
                    guard place && (taught || left == right || letters >= 0.45) || count > 1 && letters >= 0.8 else { continue }
                }
                let score = taught ? 2 : letters + (left == right ? 0.3 : 0)
                if score > (hit?.score ?? 0) { hit = (count, score) }
            }
            if let hit { words = put(name, in: words, from, hit.count) }
            from += 1
        }
        return words.joined(separator: " ")
    }

    @MainActor static func everyday(_ word: String) -> Bool {
        NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0, language: "en", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
    }

    /// Everything that is known about names, put on one spoken sentence.
    @MainActor static func right(_ spoken: String) -> String {
        var text = KDNames.right(spoken)
        text = name(KDMe.name, in: text, sounds: sounds, known: everyday)
        // People that are written to. Only words that mean nothing else.
        for person in people where person != KDMe.name { text = name(person, in: text, known: everyday) }
        return text
    }
    /// First names from the WhatsApp book. Short ones are left alone.
    @MainActor static var people: [String] {
        var seen = Set<String>()
        return WhatsAppBook.load().compactMap { $0.name.split(separator: " ").first.map(String.init) }.filter { $0.count > 3 && seen.insert($0.lowercased()).inserted }.prefix(24).map { $0 }
    }

    /// One heard try of the name. Returns true when it was right already.
    @MainActor @discardableResult static func teach(_ heard: String, name: String) -> Bool {
        var parts = KDMatch.split(heard)
        for lead in [["my", "name", "is"], ["i", "am"], ["im"], ["this", "is"], ["it", "is"], ["its"]] where parts.count > lead.count && Array(parts.prefix(lead.count)) == lead { parts.removeFirst(lead.count); break }
        guard !parts.isEmpty, parts.count <= 4 else { return false }
        if parts == KDMatch.split(name) { return true }
        let said = parts.joined(separator: " ")
        if parts.allSatisfy({ everyday($0) }) {
            var list = sounds
            if !list.contains(said) { list.append(said) }
            UserDefaults.standard.set(Array(list.suffix(20)), forKey: soundsKey)
        } else { KDNames.learn(said, name) }
        return false
    }
}

// MARK: - Apple's newest model

@available(macOS 26.0, *)
final class KDNewEar: KDEar, @unchecked Sendable {
    private let lock = NSLock()
    private let analyzer: SpeechAnalyzer
    private let feed: AsyncStream<AnalyzerInput>.Continuation
    private let format: AVAudioFormat
    private var converter: AVAudioConverter?
    private var reader: Task<Void, Never>?
    private var over = false

    private init(_ analyzer: SpeechAnalyzer, _ feed: AsyncStream<AnalyzerInput>.Continuation, _ format: AVAudioFormat) {
        self.analyzer = analyzer
        self.feed = feed
        self.format = format
    }

    private static func model(_ ids: [String]) async -> SpeechTranscriber? {
        guard SpeechTranscriber.isAvailable else { return nil }
        for (index, id) in ids.enumerated() {
            // Only the first choice and its near relatives: an English model must not write Hindi.
            if index > 0, id.prefix(2) != ids[0].prefix(2) { continue }
            if let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: id)) {
                return SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
            }
        }
        return nil
    }

    static func prepare(_ ids: [String]) async -> KDEars.State {
        guard let model = await model(ids) else { return .old }
        if await AssetInventory.status(forModules: [model]) == .installed { return .ready }
        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [model]) { try await request.downloadAndInstall() }
            return await AssetInventory.status(forModules: [model]) == .installed ? .ready : .missing
        } catch { return .missing }
    }

    static func make(_ ids: [String], names: [String], heard: @escaping @Sendable (String) -> Void, ended: @escaping @Sendable () -> Void) async -> KDNewEar? {
        guard let model = await model(ids), await AssetInventory.status(forModules: [model]) == .installed,
              let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [model]) else { return nil }
        let analyzer = SpeechAnalyzer(modules: [model], options: SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .processLifetime))
        let context = AnalysisContext()
        context.contextualStrings[.general] = names
        try? await analyzer.setContext(context)
        let (stream, feed) = AsyncStream<AnalyzerInput>.makeStream()
        let ear = KDNewEar(analyzer, feed, format)
        ear.reader = Task {
            var fixed = ""
            do {
                for try await one in model.results {
                    let words = String(one.text.characters)
                    if one.isFinal { fixed += words; heard(fixed) } else { heard(fixed + words) }
                }
            } catch {}
            ended()
        }
        do { try await analyzer.start(inputSequence: stream) } catch { ear.reader?.cancel(); feed.finish(); return nil }
        return ear
    }

    func add(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard !over, let ready = turn(buffer) else { return }
        feed.yield(AnalyzerInput(buffer: ready))
    }
    /// The microphone's sound in the form the model wants. Quiet voices are lifted a little.
    private func turn(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if buffer.format == format { return buffer }
        if converter == nil || converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none
        }
        guard let converter else { return nil }
        let room = AVAudioFrameCount((Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate).rounded(.up)) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: room) else { return nil }
        var given = false, problem: NSError?
        let state = converter.convert(to: out, error: &problem) { _, status in
            if given { status.pointee = .noDataNow; return nil }
            given = true
            status.pointee = .haveData
            return buffer
        }
        return state == .error || out.frameLength == 0 ? nil : out
    }
    func end() {
        lock.lock()
        let first = !over
        over = true
        lock.unlock()
        guard first else { return }
        feed.finish()
        let analyzer = analyzer
        Task { try? await analyzer.finalizeAndFinishThroughEndOfInput() }
    }
    func cancel() {
        lock.lock(); over = true; lock.unlock()
        feed.finish()
        reader?.cancel()
        let analyzer = analyzer
        Task { await analyzer.cancelAndFinishNow() }
    }

    /// Writes down a sound file. For the tests.
    static func read(_ file: URL, ids: [String]) async -> String? {
        guard let model = await model(ids), await AssetInventory.status(forModules: [model]) == .installed, let sound = try? AVAudioFile(forReading: file) else { return nil }
        let analyzer = SpeechAnalyzer(modules: [model])
        let reader = Task { () -> String in
            var text = ""
            do { for try await one in model.results where one.isFinal { text += String(one.text.characters) } } catch {}
            return text
        }
        do {
            if let last = try await analyzer.analyzeSequence(from: sound) { try await analyzer.finalizeAndFinish(through: last) } else { await analyzer.cancelAndFinishNow() }
        } catch { return nil }
        return await reader.value
    }
}

// MARK: - Can KeyDo hear you?

/// One small window: the microphone in use, what was heard, and the name, said three times.
@MainActor final class KDHearing: ObservableObject {
    static let shared = KDHearing()
    static let doneKey = "keydoNameTaught"
    @Published var name = KDMe.name
    @Published private(set) var heard: [(words: String, right: Bool)] = []
    @Published private(set) var sentence = ""
    @Published private(set) var busy = false

    static var microphone: String { AVCaptureDevice.default(for: .audio)?.localizedName ?? "No microphone" }
    /// Other dictation apps hold the same key and the same microphone.
    static var rival: String? { other?.name }
    static var other: (name: String, app: NSRunningApplication)? {
        let others = ["wispr": "Wispr Flow", "superwhisper": "Superwhisper", "macwhisper": "MacWhisper", "aqua": "Aqua Voice", "willow": "Willow Voice"]
        for app in NSWorkspace.shared.runningApplications {
            let id = (app.bundleIdentifier ?? "").lowercased()
            if let hit = others.first(where: { id.contains($0.key) }) { return (hit.value, app) }
        }
        return nil
    }
    /// Once a day at most: two apps on one key hear only half of it each. It is closed only after a press.
    static func askAboutOther() {
        let store = UserDefaults.standard, today = KDDay.stamp(Date())
        guard KDFnKey.isOn, let found = other, store.string(forKey: "keydoRivalDay") != today else { return }
        store.set(today, forKey: "keydoRivalDay")
        PillCenter.shared.offer(found.name + " uses the same key as KeyDo. Close it so I hear you?", "Close it", stay: 20) { found.app.terminate(); PillCenter.shared.done("Closed") }
    }

    func say() {
        guard !busy else { KDTalk.shared.finish(); return }
        busy = true
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !clean.isEmpty { UserDefaults.standard.set(clean, forKey: KDMe.key) }
        Task { @MainActor in
            let words = await KDTalk.shared.listen()
            busy = false
            guard !words.isEmpty, !clean.isEmpty else { return }
            heard.append((words, KDEars.teach(words, name: clean)))
            if heard.count >= 3 { UserDefaults.standard.set(true, forKey: Self.doneKey) }
        }
    }
    func test() {
        guard !busy else { KDTalk.shared.finish(); return }
        busy = true
        sentence = ""
        Task { @MainActor in
            let words = await KDTalk.shared.listen()
            busy = false
            sentence = words.isEmpty ? "Nothing was heard. Check the microphone in System Settings, Sound." : KDEars.right(words)
        }
    }
    func again() { heard = [] }
}

struct KDHearingView: View {
    @ObservedObject private var hearing = KDHearing.shared
    var done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Teach KeyDo your name").font(ZervaFonts.display(28)).tracking(-1).foregroundStyle(Butter.cocoa)
                Spacer()
                Button("Done", action: done).buttonStyle(.kdBordered).keyboardShortcut(.cancelAction)
            }
            if let rival = KDHearing.rival {
                HStack(spacing: 12) {
                    Text(rival + " is open too and uses the same key and microphone. Close it while you use KeyDo.").font(ZervaFonts.text(14, .medium)).foregroundStyle(Butter.onCoral).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Close it") { KDHearing.other?.app.terminate(); DispatchQueue.main.asyncAfter(deadline: .now() + 1) { hearing.objectWillChange.send() } }.buttonStyle(.plain).font(ZervaFonts.text(14, .bold)).foregroundStyle(Color.white).padding(.horizontal, 14).frame(height: 34).background(Butter.onCoral, in: Capsule())
                }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Butter.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("How it is written").font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
                TextField("Your first name", text: $hearing.name).textFieldStyle(.plain).font(ZervaFonts.text(17, .medium)).foregroundStyle(Butter.cocoa).padding(.horizontal, 14).frame(height: 44)
                    .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.panelLine, lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(hearing.heard.count >= 3 ? "KeyDo knows it now" : "Say only your name, \(3 - hearing.heard.count) more time" + (hearing.heard.count == 2 ? "" : "s")).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { index in
                        let item = index < hearing.heard.count ? hearing.heard[index] : nil
                        VStack(spacing: 6) {
                            Image(systemName: item == nil ? "mic" : "checkmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(item == nil ? Butter.inkMuted : Butter.cocoa)
                            Text(item?.words ?? "Try \(index + 1)").font(ZervaFonts.text(13, .medium)).foregroundStyle(item == nil ? Butter.inkMuted : Butter.cocoa).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity).frame(height: 74).background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Butter.panelLine, lineWidth: 1))
                    }
                }
                HStack(spacing: 10) {
                    Button { hearing.say() } label: { Label(hearing.busy ? "Listening. Press when done" : "Say it", systemImage: "mic") }.buttonStyle(.kdProminent).controlSize(.large).disabled(hearing.heard.count >= 3 || hearing.name.isEmpty)
                    if !hearing.heard.isEmpty { Button("Start again") { hearing.again() }.buttonStyle(.kdBordered) }
                }
            }
            Rectangle().fill(Butter.panelLine).frame(height: 1)
            VStack(alignment: .leading, spacing: 8) {
                Text("Now read this aloud: \u{201C}Hello, I am " + (hearing.name.isEmpty ? "Emma" : hearing.name) + ". Make a poster for the winter sale.\u{201D}").font(ZervaFonts.text(15, .medium)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(hearing.busy ? "Listening" : "Read it") { hearing.test() }.buttonStyle(.kdBordered)
                    Text(hearing.sentence.isEmpty ? "Microphone: " + KDHearing.microphone : hearing.sentence).font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(28).frame(width: 540).background(Butter.cream)
    }
}
