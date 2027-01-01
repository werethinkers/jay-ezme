// EzMeVoiceOut.swift
// KeyDo's voice, what it calls the person, its greetings, and the languages it listens in.
// "KeyDo" is a natural voice that runs on this Mac (EzMeVoiceHere.swift). "This Mac" is Apple's. "Online" uses the person's own ElevenLabs, Google or OpenAI key;
// then the words that are read go to that company.
import SwiftUI
import AVFoundation
import Speech

enum KDMe {
    static let key = "keydoMyName"
    /// The name in Settings, else the first name of this Mac's user.
    static var name: String {
        let own = (UserDefaults.standard.string(forKey: key) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return own.isEmpty ? CelebrationCard.senderFirstName() : own
    }
}

enum KDHello {
    static let morning = ["Coffee first, then the hard one.", "One big thing before lunch.", "The inbox can wait ten minutes.", "Start with the task you keep moving.", "Fresh day, same shortcuts.", "What gets done first?"]
    static let afternoon = ["Half the day is still yours.", "Finish one thing before you start two.", "Good time to send that reply.", "Short answers count too.", "What can I take off your list?", "Stand up, then the next one."]
    static let evening = ["Close three tabs. You know which.", "Leave tomorrow a note.", "One last thing, then stop.", "It will still be there tomorrow.", "Good work. What is left?", "Send it and shut the lid."]
    static let night = ["Still here? Let us make it quick.", "Late shift. I will be brief.", "Nobody answers mail at this hour.", "Do the one thing, then sleep."]

    static func opening(_ now: Date, name: String) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        let words = hour < 5 || hour >= 22 ? "Hello" : KDFacts.greeting(now)
        return words + (name.isEmpty ? "" : ", " + name)
    }
    static func part(_ now: Date) -> String { let hour = Calendar.current.component(.hour, from: now); return hour < 12 ? "morning" : hour < 17 ? "afternoon" : "evening" }
    static func lines(_ now: Date) -> [String] {
        let hour = Calendar.current.component(.hour, from: now)
        if hour < 5 || hour >= 22 { return night }
        return hour < 12 ? morning : hour < 17 ? afternoon : evening
    }
    /// A different line each time, and never the same one twice in a row.
    static func line(_ now: Date = Date()) -> String {
        let list = lines(now), store = UserDefaults.standard, count = store.integer(forKey: "keydoHelloCount") + 1
        store.set(count, forKey: "keydoHelloCount")
        return list[count % list.count]
    }
}

// MARK: - The voice

@MainActor final class KDVoiceOut: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let shared = KDVoiceOut()
    static let key = "keydoVoiceOut"
    /// here, mac or natural (online). Without a choice: KeyDo's own voice once it is on this Mac.
    static var kind: String {
        let chosen = UserDefaults.standard.string(forKey: key) ?? ""
        return chosen.isEmpty ? (KDVoiceHere.here ? "here" : "mac") : chosen
    }
    /// Apple's voices. macOS can take long to answer about them, or not answer at all while the screen is locked, so they are fetched in the background
    /// and nothing on the main thread ever waits for them.
    private var mac: AVSpeechSynthesizer?
    private(set) static var voices: [AVSpeechSynthesisVoice] = []
    private static var asked = false
    static func warm() {
        guard !asked else { return }
        asked = true
        DispatchQueue.global(qos: .utility).async {
            let list = AVSpeechSynthesisVoice.speechVoices(), maker = AVSpeechSynthesizer()
            DispatchQueue.main.async { MainActor.assumeIsolated { KDVoiceOut.voices = list; maker.delegate = KDVoiceOut.shared; KDVoiceOut.shared.mac = maker } }
        }
    }
    /// Waits for them, but only so long.
    static func ready(_ seconds: Double) async -> Bool {
        warm()
        let end = Date().addingTimeInterval(seconds)
        while shared.mac == nil, Date() < end { try? await Task.sleep(nanoseconds: 100_000_000) }
        return shared.mac != nil
    }
    private var player: AVAudioPlayer?
    private var done: CheckedContinuation<Void, Never>?
    private var turn = 0
    private var working = false { didSet { if oldValue != working { KDBubbleModel.shared.speaking = working } } }

    var speaking: Bool { working || mac?.isSpeaking == true || player?.isPlaying == true }

    func stop() {
        turn += 1
        working = false
        if mac?.isSpeaking == true { mac?.stopSpeaking(at: .immediate) }
        player?.stop()
        player = nil
        finished()
    }
    private func finished() { let next = done; done = nil; next?.resume() }

    /// Comes back when the last word was said, or when it was stopped.
    func say(_ words: String) async {
        stop()
        let mine = turn, text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        working = true
        defer { if mine == turn { working = false } }
        if Self.kind == "natural", let sound = await Self.sound(String(text.prefix(1200))) {
            guard mine == turn else { return }
            if await play(sound) { return }
        }
        guard mine == turn else { return }
        if Self.kind == "here", KDVoiceHere.shared.state == .ready {
            // The next sentence is made while this one is heard.
            let parts = KDVoiceHere.sentences(String(text.prefix(2400)))
            guard !parts.isEmpty else { return }
            var next: Task<Data?, Never>? = Task { @MainActor in await KDVoiceHere.shared.sound(parts[0]) }
            for (index, part) in parts.enumerated() {
                let sound = await next?.value
                guard mine == turn else { return }
                next = index + 1 < parts.count ? Task { @MainActor in await KDVoiceHere.shared.sound(parts[index + 1]) } : nil
                if let sound, await play(sound) { guard mine == turn else { return } } else { await plain(part) }
                guard mine == turn else { return }
            }
            return
        }
        await plain(text)
    }
    private func play(_ sound: Data) async -> Bool {
        guard let ready = try? AVAudioPlayer(data: sound) else { return false }
        player = ready
        ready.delegate = self
        var started = true
        await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in done = next; if !ready.play() { started = false; finished() } }
        return started
    }
    private func plain(_ text: String) async {
        let mine = turn
        guard await Self.ready(4), let mac, mine == turn else { return }
        let said = AVSpeechUtterance(string: text)
        said.voice = Self.best(for: text)
        said.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        // When macOS never says that it is done, KeyDo goes on by itself.
        let limit = Task { @MainActor in try? await Task.sleep(nanoseconds: UInt64((6 + Double(text.count) / 8) * 1_000_000_000)); if !Task.isCancelled, mine == self.turn { self.stop() } }
        await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in done = next; mac.speak(said) }
        limit.cancel()
    }

    /// The best installed voice for the language of the words. Novelty voices are left out.
    static func best(for text: String) -> AVSpeechSynthesisVoice? {
        let own = Locale.preferredLanguages.first ?? "en-US", guess = NSLinguisticTagger.dominantLanguage(for: text) ?? String(own.prefix(2))
        let language = own.hasPrefix(guess) ? own : guess
        let all = voices.filter { $0.language.hasPrefix(language) && !$0.voiceTraits.contains(.isNoveltyVoice) }
        return all.max { $0.quality.rawValue < $1.quality.rawValue } ?? voices.first { $0.language == own }
    }
    /// True when this Mac only has the small built-in voice, so a better one is worth a download.
    static var plain: Bool { (best(for: "Good morning, this is your day.")?.quality ?? .default) == .default }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { Task { @MainActor in self.finished() } }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in self.finished() } }

    // Natural voices, with the person's own key.

    static let elevenAccount = "elevenlabs"
    private static func sound(_ text: String) async -> Data? {
        if let key = KeyStore.load(account: elevenAccount), !key.isEmpty, let made = await eleven(text, key) { return made }
        if let key = KeyStore.load(account: "google"), !key.isEmpty {
            for (model, newer) in [("gemini-3.8-flash-tts", true), ("gemini-3.1-flash-tts-preview", false)] { if let made = await google(text, key, model, newer) { return made } }
        }
        if let key = KeyStore.load(account: "openai"), !key.isEmpty { return await openai(text, key) }
        return nil
    }
    private static func google(_ text: String, _ key: String, _ model: String, _ newer: Bool) async -> Data? {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/" + model + ":generateContent") else { return nil }
        var ask = URLRequest(url: url, timeoutInterval: 14)
        ask.httpMethod = "POST"
        ask.setValue("application/json", forHTTPHeaderField: "Content-Type")
        ask.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        let voice: [String: Any] = newer ? ["voice": "Kore"] : ["prebuiltVoiceConfig": ["voiceName": "Kore"]]
        ask.httpBody = try? JSONSerialization.data(withJSONObject: ["contents": [["role": "user", "parts": [["text": text]]]], "generationConfig": ["responseModalities": ["AUDIO"], "speechConfig": ["voiceConfig": voice]]])
        guard let (data, answer) = try? await URLSession.shared.data(for: ask), (answer as? HTTPURLResponse)?.statusCode == 200,
              let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let first = (all["candidates"] as? [[String: Any]])?.first,
              let parts = (first["content"] as? [String: Any])?["parts"] as? [[String: Any]] else { return nil }
        for part in parts {
            guard let sound = part["inlineData"] as? [String: Any], let code = sound["data"] as? String, let raw = Data(base64Encoded: code) else { continue }
            let kind = sound["mimeType"] as? String ?? ""
            return kind.contains("wav") || kind.contains("mp3") || kind.contains("mpeg") ? raw : wav(raw, rate: rate(kind))
        }
        return nil
    }
    nonisolated static func rate(_ kind: String) -> Int { kind.range(of: "rate=\\d+", options: .regularExpression).flatMap { Int(kind[$0].dropFirst(5)) } ?? 24000 }
    /// Bare 16-bit sound with a header in front, so the Mac can play it.
    nonisolated static func wav(_ raw: Data, rate: Int) -> Data {
        func small(_ value: Int, _ size: Int) -> Data { Data((0..<size).map { UInt8((value >> ($0 * 8)) & 255) }) }
        var made = Data("RIFF".utf8)
        made += small(36 + raw.count, 4); made += Data("WAVEfmt ".utf8)
        made += small(16, 4); made += small(1, 2); made += small(1, 2)
        made += small(rate, 4); made += small(rate * 2, 4); made += small(2, 2); made += small(16, 2)
        made += Data("data".utf8); made += small(raw.count, 4); made += raw
        return made
    }
    /// ElevenLabs. Its free plan has 10,000 characters a month, for own use only.
    private static func eleven(_ text: String, _ key: String) async -> Data? {
        guard let url = URL(string: "https://api.elevenlabs.io/v1/text-to-speech/JBFqnCBsd6RMkjVDRZzb?output_format=mp3_44100_128") else { return nil }
        var ask = URLRequest(url: url, timeoutInterval: 14)
        ask.httpMethod = "POST"
        ask.setValue("application/json", forHTTPHeaderField: "Content-Type")
        ask.setValue(key, forHTTPHeaderField: "xi-api-key")
        ask.httpBody = try? JSONSerialization.data(withJSONObject: ["text": text, "model_id": "eleven_flash_v2_5"])
        guard let (data, answer) = try? await URLSession.shared.data(for: ask), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
    private static func openai(_ text: String, _ key: String) async -> Data? {
        guard let url = URL(string: "https://api.openai.com/v1/audio/speech") else { return nil }
        var ask = URLRequest(url: url, timeoutInterval: 14)
        ask.httpMethod = "POST"
        ask.setValue("application/json", forHTTPHeaderField: "Content-Type")
        ask.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        ask.httpBody = try? JSONSerialization.data(withJSONObject: ["model": "gpt-4o-mini-tts", "voice": "coral", "input": text])
        guard let (data, answer) = try? await URLSession.shared.data(for: ask), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}

// MARK: - Languages

enum KDLanguages {
    /// Every language the Mac can listen in, by its name.
    static let all: [(id: String, name: String)] = {
        let here = Locale(identifier: "en_US")
        var seen = Set<String>()
        return SFSpeechRecognizer.supportedLocales().sorted { $0.identifier < $1.identifier }.map { locale in (id: locale.identifier.replacingOccurrences(of: "_", with: "-"), name: label(locale.identifier, here)) }.filter { seen.insert($0.name).inserted }.sorted { $0.name < $1.name }
    }()
    private static func label(_ id: String, _ here: Locale) -> String {
        if id.lowercased().contains("translit") || id.lowercased().contains("latn") { return "Hinglish" }
        return here.localizedString(forIdentifier: id) ?? id
    }
    /// "Spanish", "hindi", "hinglish" to the best match, nearest region first.
    static func find(_ said: String, among list: [(id: String, name: String)] = all, region: String = Locale.current.region?.identifier ?? "US") -> (id: String, name: String)? {
        let word = said.lowercased().trimmingCharacters(in: .whitespaces)
        guard word.count > 2 else { return nil }
        if word == "hinglish" { return list.first { $0.name == "Hinglish" } ?? list.first { $0.id == "en-IN" } }
        if word == "mandarin" { return list.first { $0.id == "zh-CN" } }
        if word == "cantonese" { return list.first { $0.id == "zh-HK" || $0.id.hasPrefix("yue") } }
        let near = list.filter { $0.name.lowercased() == word || $0.name.lowercased().hasPrefix(word + " (") }
        let usual = ["english": "en-US", "spanish": "es-ES", "french": "fr-FR", "german": "de-DE", "portuguese": "pt-BR", "italian": "it-IT", "chinese": "zh-CN", "arabic": "ar-SA", "dutch": "nl-NL"]
        return near.first { $0.id.hasSuffix("-" + region) } ?? near.first { $0.id == usual[word] } ?? near.first
    }
}
