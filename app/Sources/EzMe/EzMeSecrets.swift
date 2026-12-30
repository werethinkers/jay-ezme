// EzMeSecrets.swift
// Keys that were copied. A key for Zerva, Google, OpenAI, Claude or ElevenLabs is noticed when it is copied, kept out of the clipboard list,
// and KeyDo offers to use it: one press, no pasting. The key goes to the Keychain of this Mac and is never shown again.
import SwiftUI
import AppKit

extension Notification.Name {
    /// The saved keys were read, or the person said no.
    static let keydoKeysReady = Notification.Name("KeyDoKeysReady")
}

enum KDSecrets {
    struct Kind: Equatable { let account: String; let name: String; let gives: String }
    private static let kinds: [(pattern: String, kind: Kind)] = [
        ("zrv_live_[A-Za-z0-9_\\-]{12,}", Kind(account: "zerva", name: "Zerva", gives: "ads and scripts")),
        ("AIza[A-Za-z0-9_\\-]{30,}", Kind(account: "google", name: "Google", gives: "answers and pictures")),
        ("AQ\\.[A-Za-z0-9_\\-]{30,}", Kind(account: "google", name: "Google", gives: "answers and pictures")),
        ("sk-ant-[A-Za-z0-9_\\-]{20,}", Kind(account: "anthropic", name: "Claude", gives: "answers")),
        ("sk-(?:proj-)?[A-Za-z0-9_\\-]{30,}", Kind(account: "openai", name: "OpenAI", gives: "answers and pictures")),
        ("sk_[a-f0-9]{40,}", Kind(account: "elevenlabs", name: "ElevenLabs", gives: "a natural voice")),
    ]
    /// Only when the whole text is one key. A sentence with a key in it is somebody's text.
    static func kind(_ text: String) -> Kind? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 20, clean.count < 300, !clean.contains(" ") else { return nil }
        return kinds.first { clean.range(of: "^" + $0.pattern + "$", options: .regularExpression) != nil }?.kind
    }

    /// Called when something new was copied. True when it is a key, and then it is not kept in the list.
    @MainActor static func copied(_ text: String) -> Bool {
        guard let kind = kind(text) else { return false }
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard KeyStore.load(account: kind.account) != key else { return true }
        // A moment later, so the offer is not covered by the app the key was copied in.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { offer(kind, key) }
        return true
    }
    @MainActor private static func offer(_ kind: Kind, _ key: String) {
        PillCenter.shared.offer("You copied a " + kind.name + " key. Use it for " + kind.gives + "?", "Use it", stay: 20) { use(kind, key) }
    }
    @MainActor static func use(_ kind: Kind, _ key: String) {
        PillCenter.shared.say("Checking the " + kind.name + " key")
        Task { @MainActor in
            await KeyStore.settle()
            if kind.account == KDZerva.account {
                do {
                    let me = try await KDZerva.join(key)
                    forgetCopy(key)
                    PillCenter.shared.offer("Zerva is connected. \(me.credits) credits", "Make an ad", stay: 12) { KDAssistant.shared.ad() }
                } catch { PillCenter.shared.say(String(error.localizedDescription.prefix(110))) }
                return
            }
            _ = KeyStore.save(key, account: kind.account)
            if kind.account == KDVoiceOut.elevenAccount { UserDefaults.standard.set("natural", forKey: KDVoiceOut.key) }
            forgetCopy(key)
            PillCenter.shared.done(kind.name + " is connected")
        }
    }
    /// The key does not stay on the clipboard, where the next app could read it.
    @MainActor private static func forgetCopy(_ key: String) {
        if NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) == key { NSPasteboard.general.clearContents() }
        KeyDoClipboard.shared.forget(key)
    }

    /// Keys that were copied before KeyDo looked for them. They leave the list, and one that is still missing is offered.
    @MainActor static func sweep() {
        let found = KeyDoClipboard.shared.entries.compactMap { entry -> (Kind, String)? in kind(entry.text).map { ($0, entry.text.trimmingCharacters(in: .whitespacesAndNewlines)) } }
        guard let first = found.first(where: { KeyStore.load(account: $0.0.account) == nil || KeyStore.load(account: $0.0.account) == "" }) else { for one in found { KeyDoClipboard.shared.forget(one.1) }; return }
        waiting = first
    }
    /// A Zerva key that is already in the clipboard list, for the button in Accounts.
    @MainActor static var waiting: (Kind, String)?
    /// What a list shows: every key in the text is covered, also in the middle of a sentence. The copied text itself stays as it was.
    static func shown(_ text: String) -> String {
        guard ["zrv_live_", "AIza", "AQ.", "sk-", "sk_"].contains(where: { text.contains($0) }) else { return text }
        return kinds.reduce(text) { $0.replacingOccurrences(of: "(?<![A-Za-z0-9])" + $1.pattern, with: $1.kind.name + " key, hidden", options: .regularExpression) }
    }
}
