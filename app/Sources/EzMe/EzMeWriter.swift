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

    static func write(_ prompt: String, maxTokens: Int, cheap: Bool = false) async throws -> String {
        var failed: Error?
        await KeyStore.settle()
        if let (profile, key) = keyed(cheap) {
            do {
                let text = try await SharedAIClient.generate(profile: profile, key: key, prompt: prompt, maxTokens: maxTokens).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { return text }
                failed = KDWriterProblem.empty
            } catch { failed = error }
        }
        // No key, or the key did not work: this Mac writes it, and then the person's own Gemini page.
        do { return try await onThisMac(prompt) } catch {
            if KDGeminiPage.on { return try await KDGeminiPage.shared.words(prompt) }
            throw failed ?? error
        }
    }

    private static func onThisMac(_ prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else {
                throw KDWriterProblem.nothingToUse("Turn on Apple Intelligence, or connect a free Google key")
            }
            let session = LanguageModelSession()
            let text = try await session.respond(to: String(prompt.prefix(9000))).content.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { throw KDWriterProblem.empty }
            return text
        }
        #endif
        throw KDWriterProblem.nothingToUse("Connect a free Google key to have this written")
    }
}
