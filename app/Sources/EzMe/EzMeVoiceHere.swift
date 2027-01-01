// EzMeVoiceHere.swift
// A natural voice that runs on this Mac: free, private and without internet once it is here. The speech model (Supertonic 3, OpenRAIL-M, 129 MB) is fetched
// once, checked, and kept in Application Support. A small program next to the app speaks (app/Sources/VoiceHelper, built by build.sh). It starts with the first
// sentence and ends by itself after fifteen quiet minutes. The notices are in Resources/Voice/LICENSES.txt.
import SwiftUI
import CryptoKit
import NaturalLanguage

/// The small program and the two pipes to it. Everything happens on one queue, one sentence after the other.
private final class KDVoiceHelper: @unchecked Sendable {
    static var program: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/KeyDoVoice") }
    private let queue = DispatchQueue(label: "KeyDo.voice", qos: .userInitiated)
    private var process: Process?
    private var into: FileHandle?
    private var from: FileHandle?
    private var used = 0

    func wake() { queue.async { _ = self.open() } }

    func say(_ words: String, language: String, voice: Int) async -> Data? {
        await withCheckedContinuation { (next: CheckedContinuation<Data?, Never>) in queue.async { next.resume(returning: self.make(words, language, voice)) } }
    }

    private func open() -> Bool {
        rest()
        if process?.isRunning == true { return true }
        let next = Process(), to = Pipe(), back = Pipe()
        next.executableURL = Self.program
        next.arguments = [KDVoiceHere.folder.path]
        next.standardInput = to
        next.standardOutput = back
        next.standardError = FileHandle.nullDevice
        do { try next.run() } catch { return false }
        // A helper that is gone must never take KeyDo with it.
        _ = fcntl(to.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        process = next
        into = to.fileHandleForWriting
        from = back.fileHandleForReading
        guard line() == "ready" else { close(); return false }
        return true
    }
    private func make(_ words: String, _ language: String, _ voice: Int) -> Data? {
        guard open(), let into else { return nil }
        // A helper that hangs is ended, so the next sentence is spoken again.
        let stuck = process, limit = DispatchWorkItem { if stuck?.isRunning == true { stuck?.terminate() } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 14, execute: limit)
        defer { limit.cancel() }
        let clean = words.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ").decomposedStringWithCompatibilityMapping
        do { try into.write(contentsOf: Data("\(voice)\t8\t1.04\t\(language)\t\(clean)\n".utf8)) } catch { close(); return nil }
        guard let head = line() else { close(); return nil }
        guard head.hasPrefix("ok "), let count = Int(head.dropFirst(3)), count > 0, count < 60_000_000 else { return nil }
        var sound = Data(capacity: count)
        while sound.count < count { guard let part = try? from?.read(upToCount: count - sound.count), !part.isEmpty else { close(); return nil }; sound.append(part) }
        return sound
    }
    private func line() -> String? {
        var words = Data()
        while words.count < 400 {
            guard let one = try? from?.read(upToCount: 1), let letter = one.first else { return nil }
            if letter == 10 { return String(decoding: words, as: UTF8.self) }
            words.append(letter)
        }
        return nil
    }
    private func close() { try? into?.close(); if process?.isRunning == true { process?.terminate() }; process = nil; into = nil; from = nil }
    /// Nobody needs the memory while nothing is said.
    private func rest() {
        used += 1
        let mine = used
        queue.asyncAfter(deadline: .now() + 900) { if mine == self.used { self.close() } }
    }
}

@MainActor final class KDVoiceHere: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = KDVoiceHere()
    enum State: Equatable { case none, loading(Int), ready, failed(String) }
    @Published private(set) var state: State = .none

    nonisolated static let files = ["duration_predictor.int8.onnx", "text_encoder.int8.onnx", "vector_estimator.int8.onnx", "vocoder.int8.onnx", "unicode_indexer.bin", "voice.bin"]
    nonisolated static let folder = (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory).appendingPathComponent("KeyDo/Voice", isDirectory: true)
    private static let source = "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2"
    nonisolated private static let sum = "82fa96f91c4ef8abaae3a14a3f4153facf88bed821d1f7331cec2700f432c427"
    /// The languages it speaks. Others are read by the Mac's own voice.
    nonisolated static let languages: Set<String> = ["en", "ko", "ja", "ar", "bg", "cs", "da", "de", "el", "es", "et", "fi", "fr", "hi", "hr", "hu", "id", "it", "lt", "lv", "nl", "pl", "pt", "ro", "ru", "sk", "sl", "sv", "tr", "uk", "vi"]
    static let voices: [(id: Int, name: String)] = [(0, "Nora"), (3, "Lily"), (4, "Grace"), (5, "Theo"), (6, "Max"), (9, "Oscar")]
    static let voiceKey = "keydoVoiceHere"

    private let helper = KDVoiceHelper()

    override init() {
        super.init()
        if Self.here { state = .ready }
    }
    /// The program is part of the app; a build made without internet may miss it. Then the Mac's own voice speaks.
    nonisolated static var able: Bool { FileManager.default.isExecutableFile(atPath: KDVoiceHelper.program.path) }
    nonisolated static var here: Bool { able && files.allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) } }

    // MARK: Getting it

    /// The download that is running, if it waits for a better connection, and how often it broke off.
    private var task: URLSessionDownloadTask?
    private var session: URLSession?
    private var quiet = false
    private var kept: Data?
    private var breaks = 0
    /// It waits for Wi-Fi, because this connection costs money or is a phone. One press fetches it anyway.
    @Published private(set) var held = false

    /// `quietly` is for the first start: only over a normal connection, never over a phone's or a metered one. It waits for one, and it goes on where it broke off.
    func fetch(quietly: Bool = false) {
        guard Self.able else { state = .failed("This build came without the voice. The Mac\u{2019}s own voice speaks."); return }
        guard !Self.here, let url = URL(string: Self.source) else { state = .ready; return }
        if task != nil {
            // Asked for by hand now: the patient download makes room for one that starts at once.
            guard quiet, !quietly else { return }
            let old = session
            task = nil; session = nil
            old?.invalidateAndCancel()
        }
        quiet = quietly
        held = false
        if !quietly { breaks = 0 }
        if case .loading = state {} else { state = .loading(0) }
        let setup = URLSessionConfiguration.default
        setup.waitsForConnectivity = true
        setup.timeoutIntervalForRequest = 90
        setup.timeoutIntervalForResource = 60 * 60 * 24
        if quietly { setup.allowsExpensiveNetworkAccess = false; setup.allowsConstrainedNetworkAccess = false }
        let line = URLSession(configuration: setup, delegate: self, delegateQueue: nil)
        let next = kept.map { line.downloadTask(withResumeData: $0) } ?? line.downloadTask(with: url)
        kept = nil
        session = line
        task = next
        next.resume()
    }
    nonisolated func urlSession(_ session: URLSession, taskIsWaitingForConnectivity task: URLSessionTask) {
        Task { @MainActor in if session === self.session, self.quiet { self.held = true } }
    }
    private func broke(_ line: URLSession, _ rest: Data?, _ problem: String) {
        guard line === session else { return }
        task = nil; session = nil
        kept = rest
        breaks += 1
        // It tries again by itself: after ten seconds, a minute, five minutes, and then every half hour.
        let waits: [Double] = [10, 60, 300], again = quiet, wait = breaks <= waits.count ? waits[breaks - 1] : 1800
        if breaks > 1 { state = .failed(problem) }
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in MainActor.assumeIsolated { guard let self, self.task == nil, !Self.here, self.breaks < 40 else { return }; self.fetch(quietly: again) } }
    }
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let part = Int(Double(totalBytesWritten) / Double(max(totalBytesExpectedToWrite, 128_774_318)) * 100)
        Task { @MainActor in if session === self.session { if self.held { self.held = false }; if self.state != .loading(min(99, part)) { self.state = .loading(min(99, part)) } } }
    }
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let problem = Self.unpack(location)
        Task { @MainActor in
            guard session === self.session else { return }
            self.held = false
            if let problem { self.broke(session, nil, problem); return }
            self.task = nil; self.session = nil
            self.state = .ready
            self.wake()
        }
        session.finishTasksAndInvalidate()
    }
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        let rest = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
        Task { @MainActor in self.broke(session, rest, "The voice could not be downloaded. KeyDo tries again by itself.") }
        session.finishTasksAndInvalidate()
    }
    /// Only the exact file that was tested is accepted, and only the six files that are needed are kept.
    nonisolated private static func unpack(_ file: URL) -> String? {
        let store = FileManager.default
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe), SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == sum else { return "The download was not complete. Try again." }
        let work = store.temporaryDirectory.appendingPathComponent("KeyDoVoice-" + UUID().uuidString, isDirectory: true)
        defer { try? store.removeItem(at: work) }
        do {
            try store.createDirectory(at: work, withIntermediateDirectories: true)
            let tar = Process()
            tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
            tar.arguments = ["-xjf", file.path, "-C", work.path, "--strip-components", "1"]
            try tar.run()
            tar.waitUntilExit()
            guard tar.terminationStatus == 0 else { return "The voice could not be unpacked." }
            try store.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in files {
                let to = folder.appendingPathComponent(name)
                if store.fileExists(atPath: to.path) { try store.removeItem(at: to) }
                try store.moveItem(at: work.appendingPathComponent(name), to: to)
            }
            return nil
        } catch { return "The voice could not be saved. Is there space on this Mac?" }
    }

    // MARK: Speaking

    /// Loads the model, so the first sentence comes at once.
    func wake() { if state == .ready { helper.wake() } }

    /// One sentence as a sound file. Nil when it cannot be spoken here.
    func sound(_ words: String) async -> Data? {
        guard state == .ready, let language = Self.language(words) else { return nil }
        let clean = Self.speakable(words), voice = UserDefaults.standard.integer(forKey: Self.voiceKey)
        // Short answers are said again and again. They are kept, so they come at once.
        let mark = "\(voice)|" + clean
        if let kept = short[mark] { return kept }
        guard !clean.isEmpty, let raw = await helper.say(clean, language: language, voice: (0...9).contains(voice) ? voice : 0), raw.count > 4000 else { return nil }
        let made = KDVoiceOut.wav(Self.trimmed(raw), rate: 44100)
        if clean.count < 40 { if short.count > 60 { short.removeAll() }; short[mark] = made }
        return made
    }

    private var short: [String: Data] = [:]
    /// Without the silence the model leaves before and after a sentence, and with one short breath at the end, sentences follow each other like speech.
    nonisolated static func trimmed(_ raw: Data) -> Data {
        let count = raw.count / 2
        guard count > 8820 else { return raw }
        return raw.withUnsafeBytes { (room: UnsafeRawBufferPointer) -> Data in
            func loud(_ at: Int) -> Bool { abs(Int(Int16(littleEndian: room.loadUnaligned(fromByteOffset: at * 2, as: Int16.self)))) > 260 }
            guard let first = stride(from: 0, to: count, by: 4).first(where: loud), let last = stride(from: count - 1, to: first, by: -4).first(where: loud) else { return raw }
            let from = max(0, first - 900), to = min(count, last + 2200)
            return Data(room[(from * 2)..<(to * 2)]) + Data(count: 44100 / 5 * 2)
        }
    }

    nonisolated static func language(_ words: String) -> String? {
        let finder = NLLanguageRecognizer()
        finder.processString(words)
        // Short lines with a name in them are easily taken for another language.
        let guess = finder.languageHypotheses(withMaximum: 1).first, own = String((Locale.preferredLanguages.first ?? "en").prefix(2))
        let code = words.count < 40 && (guess?.value ?? 0) < 0.9 ? own : guess?.key.rawValue ?? own
        return languages.contains(code) ? code : nil
    }
    /// Signs that cannot be said are left out, so the voice does not stumble.
    nonisolated static func speakable(_ words: String) -> String {
        var text = words.replacingOccurrences(of: "https?://\\S+", with: "a link", options: .regularExpression)
        for (from, to) in [("\u{00B7}", ","), ("\u{2018}", "'"), ("\u{2019}", "'"), ("\u{201C}", "\""), ("\u{201D}", "\""), ("\u{2026}", "."), ("\u{2013}", "-"), ("\u{2014}", ", "), ("&", " and "), ("%", " percent"), ("*", ""), ("#", ""), ("_", " "), ("|", ","), ("\n", " ")] { text = text.replacingOccurrences(of: from, with: to) }
        text = String(text.unicodeScalars.filter { !$0.properties.isEmojiPresentation && $0.value != 0xFE0F && $0.value != 0x200D })
        return text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    /// Cut where a person would breathe, so the first words come quickly.
    nonisolated static func sentences(_ words: String) -> [String] {
        var list: [String] = []
        let finder = NLTokenizer(unit: .sentence)
        finder.string = words
        finder.enumerateTokens(in: words.startIndex..<words.endIndex) { range, _ in
            let one = words[range].trimmingCharacters(in: .whitespacesAndNewlines)
            if !one.isEmpty {
                // "Hi." alone sounds clipped. It goes with the next one.
                if let last = list.last, last.count < 14 { list[list.count - 1] = last + " " + one } else { list.append(one) }
            }
            return true
        }
        return list.flatMap { one -> [String] in
            guard one.count > 180 else { return [one] }
            var parts: [String] = [""]
            for bit in one.components(separatedBy: ", ") { if parts[parts.count - 1].count + bit.count > 160, !parts[parts.count - 1].isEmpty { parts.append(bit) } else { parts[parts.count - 1] += (parts[parts.count - 1].isEmpty ? "" : ", ") + bit } }
            return parts
        }
    }
}

/// What gets ready in the background a few seconds after KeyDo opened, one thing after the other, so opening stays quick.
@MainActor enum KDWakeUp {
    private static var watch: Any?

    static func run() {
        KDEars.prepare()
        KDVoiceOut.warm()
        KDBubble.shared.apply()
        KDWake.shared.begin()
        // KeyDo's own voice comes back once for everybody who was left with the Mac's small one.
        let store = UserDefaults.standard
        if !store.bool(forKey: "keydoOwnVoiceBack") { store.set(true, forKey: "keydoOwnVoiceBack"); if store.string(forKey: KDVoiceOut.key) == "mac" { store.removeObject(forKey: KDVoiceOut.key) } }
        KDCircle.apply()
        Task { @MainActor in await KeyStore.settle(); KDSecrets.sweep(); SiteIconCache.freshen() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            MainActor.assumeIsolated { if KDVoiceHere.here { if KDVoiceOut.kind == "here" { KDVoiceHere.shared.wake() } } else if KDVoiceHere.able, KDVoiceOut.kind != "natural" { KDVoiceHere.shared.fetch(quietly: true) } }
        }
        // The signs of the apps on the Tools page, fetched once.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { MainActor.assumeIsolated { SiteIconStore.shared.prefetch(KDToolShelf.place(KDToolShelf.apps, KDToolBox.all).compactMap { $0.site }) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { MainActor.assumeIsolated { KDAssistant.shared.welcome() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { MainActor.assumeIsolated { if !KDTalk.shared.on, !KDSheet.shared.on { KDHearing.askAboutOther() } } }
        watch = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated {
                // Only when the person opened it. A window that came forward to show something they asked for says nothing.
                guard let window, window === KDMainWindow.window, Date().timeIntervalSince(KDAssistant.spokenAt) > 20 else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { MainActor.assumeIsolated { if window.isKeyWindow { KDAssistant.shared.welcome() } } }
            }
        }
    }
}
