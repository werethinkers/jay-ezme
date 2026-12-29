// EzMeWriter.swift
// One way to have a short text written: with the AI key the person added, or with Apple's own model on this Mac when there is no key.
// Apple's model is free and nothing leaves the Mac. It needs macOS 26 with Apple Intelligence turned on.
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
    private static func keyed(_ cheap: Bool) -> (CollectionAIModelProfile, String)? {
        let store = UserDefaults.standard
        let chosen = cheap ? CollectionAIModelProfile.starter.id : store.string(forKey: "ezmeSelectedAIModelProfile") ?? store.string(forKey: "ezmeCollectionSelectedProfile") ?? CollectionAIModelProfile.starter.id
        let all = AIModelProfileStore.load() + [CollectionAIModelProfile.starter]
        for profile in all.filter({ $0.id == chosen }) + all.filter({ $0.id != chosen }) {
            if let key = KeyStore.load(account: profile.keyAccount), !key.isEmpty { return (profile, key) }
        }
        return nil
    }

    static func write(_ prompt: String, maxTokens: Int, cheap: Bool = false) async throws -> String {
        var failed: Error?
        if let (profile, key) = keyed(cheap) {
            do {
                let text = try await SharedAIClient.generate(profile: profile, key: key, prompt: prompt, maxTokens: maxTokens).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { return text }
                failed = KDWriterProblem.empty
            } catch { failed = error }
        }
        // No key, or the key did not work: this Mac writes it.
        do { return try await onThisMac(prompt) } catch { throw failed ?? error }
    }

    private static func onThisMac(_ prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else {
                throw KDWriterProblem.nothingToUse("Turn on Apple Intelligence, or add an AI key")
            }
            let session = LanguageModelSession()
            let text = try await session.respond(to: String(prompt.prefix(9000))).content.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { throw KDWriterProblem.empty }
            return text
        }
        #endif
        throw KDWriterProblem.nothingToUse("Add an AI key to have this written")
    }
}
