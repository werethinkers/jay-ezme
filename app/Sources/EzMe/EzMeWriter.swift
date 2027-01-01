// EzMeWriter.swift
// One way to have a short text written: with the AI key the person added, else with Apple's own model on this Mac, else with the person's own Gemini page.
// Apple's model is free and nothing leaves the Mac. It needs macOS 26 with Apple Intelligence turned on. The Gemini page is off until the person turns it on.
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum KDWriterProblem: LocalizedError {
    case nothingToUse(String)
    case empty
    var errorDescription: String? {
        switch self {
        case .nothingToUse(let why): return why
        case .empty: return "Nothing was written. Try again."
        }
    }
}

@MainActor enum KDWriter {
    /// The model chosen in Settings if it has a key, else any other that has one. `cheap` puts the low-cost starter model first.
    /// A key that was connected with one press has no model of its own yet. These are the ones it gets.
    private static let ready: [CollectionAIModelProfile] = [
        CollectionAIModelProfile(id: "google-ready", name: "Gemini 3.8 Flash", provider: "Google Gemini", model: "gemini-3.8-flash", keyAccount: "google"),
        CollectionAIModelProfile(id: "claude-ready", name: "Claude Haiku 5.5", provider: "Anthropic", model: "claude-haiku-5-5", keyAccount: "anthropic"),
    ]
    /// True when something here can write: a key, Apple's model, or the Gemini page.
    static var able: Bool {
        if KeyStore.reading || keyed(true) != nil || KDGeminiPage.on { return true }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }
    private static func keyed(_ cheap: Bool) -> (CollectionAIModelProfile, String)? {
        let store = UserDefaults.standard
        let chosen = cheap ? CollectionAIModelProfile.starter.id : store.string(forKey: "ezmeSelectedAIModelProfile") ?? store.string(forKey: "ezmeCollectionSelectedProfile") ?? CollectionAIModelProfile.starter.id
        let all = AIModelProfileStore.load() + [CollectionAIModelProfile.starter] + ready
        for profile in all.filter({ $0.id == chosen }) + all.filter({ $0.id != chosen }) {
            if let key = KeyStore.load(account: profile.keyAccount), !key.isEmpty { return (profile, key) }
        }
        return nil
    }

    static func write(_ prompt: String, maxTokens: Int, cheap: Bool = false, role: String = "", free: Bool = false) async throws -> String {
        var failed: Error?
        // Small things are written on this Mac first: free, private, and without waiting for the internet.
        if free, let text = try? await onThisMac(prompt, role: role, maxTokens: maxTokens) { return text }
        await KeyStore.settle()
        if let (profile, key) = keyed(cheap) {
            do {
                let text = try await SharedAIClient.generate(profile: profile, key: key, prompt: (role.isEmpty ? "" : role + "\n\n") + prompt, maxTokens: maxTokens).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { return text }
                failed = KDWriterProblem.empty
            } catch { failed = error }
        }
        // No key, or the key did not work: this Mac writes it, and then the person's own Gemini page.
        do { return try await onThisMac(prompt, role: role, maxTokens: maxTokens) } catch {
            if KDGeminiPage.on { return try await KDGeminiPage.shared.words(prompt) }
            throw failed ?? error
        }
    }

    /// Only this Mac: Apple's model, or an Ollama that is already running here. Nothing is sent anywhere. Used for the helping look at the screen.
    static func local(_ prompt: String, role: String = "", maxTokens: Int = 300) async throws -> String { try await onThisMac(prompt, role: role, maxTokens: maxTokens) }

    /// Wakes Apple's model while the person is still typing the command, so the first words come sooner.
    static func warm() {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), case .available = SystemLanguageModel.default.availability, Date().timeIntervalSince(warmed) > 60 { warmed = Date(); LanguageModelSession().prewarm() }
        #endif
    }
    private static var warmed = Date.distantPast

    private static func onThisMac(_ prompt: String, role: String = "", maxTokens: Int = 700) async throws -> String {
        var failed: Error = KDWriterProblem.nothingToUse("Turn on Apple Intelligence in System Settings. It is free and writes on this Mac")
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), case .available = SystemLanguageModel.default.availability {
            // The newest words are at the end of a chat, so a text that is too long loses its beginning. Once more with half when it still does not fit.
            for size in [8000, 3600] {
                do {
                    // The person's own text is rewritten or answered, so Apple's setting for that is used. Words of other people never go into the instructions.
                    let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
                    let session = role.isEmpty ? LanguageModelSession(model: model) : LanguageModelSession(model: model, instructions: role)
                    let fit = prompt.count <= size ? prompt : String(prompt.prefix(size / 3)) + "\n[...]\n" + String(prompt.suffix(size * 2 / 3))
                    let text = try await session.respond(to: fit, options: GenerationOptions(maximumResponseTokens: maxTokens)).content.trimmingCharacters(in: .whitespacesAndNewlines)
                    if text.isEmpty { throw KDWriterProblem.empty }
                    return text
                } catch {
                    failed = error
                    guard String(describing: error).contains("exceededContextWindowSize") else { break }
                }
            }
        }
        #endif
        if let text = await KDOllama.write(prompt, role: role, maxTokens: maxTokens) { return text }
        throw failed
    }
}

/// Ollama, for people who already have it running: free models on this Mac, and more languages than Apple's. KeyDo never installs or starts it.
@MainActor enum KDOllama {
    private static var model: String?
    private static var looked = Date.distantPast
    private static let good = ["qwen", "gemma", "llama", "mistral", "ministral", "granite", "phi"]
    nonisolated static func pick(_ names: [String]) -> String? {
        let fit = names.filter { name in !["embed", "coder", "code", "vision", "ocr", "cloud"].contains { name.lowercased().contains($0) } }
        for family in good { if let hit = fit.first(where: { $0.lowercased().hasPrefix(family) }) { return hit } }
        return nil
    }
    private static func find() async -> String? {
        if Date().timeIntervalSince(looked) < 120 { return model }
        looked = Date(); model = nil
        guard let url = URL(string: "http://127.0.0.1:11434/api/tags") else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 0.6)), let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let list = all["models"] as? [[String: Any]] else { return nil }
        model = pick(list.compactMap { $0["name"] as? String })
        return model
    }
    static func write(_ prompt: String, role: String, maxTokens: Int) async -> String? {
        guard let name = await find(), let url = URL(string: "http://127.0.0.1:11434/api/chat") else { return nil }
        var ask = URLRequest(url: url, timeoutInterval: 60)
        ask.httpMethod = "POST"
        ask.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let words: [[String: String]] = (role.isEmpty ? [] : [["role": "system", "content": role]]) + [["role": "user", "content": String(prompt.suffix(14000))]]
        ask.httpBody = try? JSONSerialization.data(withJSONObject: ["model": name, "messages": words, "stream": false, "think": false, "options": ["num_predict": maxTokens]])
        guard let (data, answer) = try? await URLSession.shared.data(for: ask), (answer as? HTTPURLResponse)?.statusCode == 200, let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let text = (all["message"] as? [String: Any])?["content"] as? String else { return nil }
        let clean = text.replacingOccurrences(of: "(?s)<think>.*?</think>", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }
}
