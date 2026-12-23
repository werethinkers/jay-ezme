// EzMeAppStudioChecks.swift
// App Studio safety nets: every app gets its own shortcut word and name (a clash becomes hbd2, hbd3 ...), every spoken phrase
// is listed so two apps never answer the same words, and Fn + Space starts or stops listening.
import SwiftUI
import AppKit

enum AppStudioNames {
    private static func installedApps() -> [String] {
        (try? JSONDecoder().decode([String].self, from: Data((UserDefaults.standard.string(forKey: "ezmeCustomBuilderAppsJSON") ?? "[]").utf8))) ?? []
    }

    static func prefix(ofApp app: String) -> String {
        if let saved = UserDefaults.standard.string(forKey: "ezmeBuilderPrefix." + app) { return saved }
        return String(app.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression).prefix(12))
    }

    /// The app that already uses this shortcut word, or nil. `excluding` is the card id being edited.
    static func owner(of word: String, excluding cardID: String) -> String? {
        let wanted = word.lowercased()
        guard !wanted.isEmpty else { return nil }
        let own = CardTemplateStore.load().first { $0.id == cardID }.map { CardTemplateStore.appName(for: $0) }
        for app in installedApps() where app != own && prefix(ofApp: app).lowercased() == wanted { return app }
        for card in CardTemplateStore.load() where card.id != cardID && card.prefix.lowercased() == wanted { return card.name }
        return nil
    }

    /// "hbd" stays "hbd" when free, otherwise "hbd2", "hbd3" ...
    static func uniquePrefix(_ word: String, excluding cardID: String) -> String {
        let base = word.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !base.isEmpty else { return "app" }
        if owner(of: base, excluding: cardID) == nil { return base }
        var number = 2
        while owner(of: base + "\(number)", excluding: cardID) != nil { number += 1 }
        return base + "\(number)"
    }

    static func uniqueCardName(_ name: String) -> String {
        let taken = Set(CardTemplateStore.load().map { $0.name.lowercased() })
        if !taken.contains(name.lowercased()) { return name }
        var number = 2
        while taken.contains("\(name) \(number)".lowercased()) { number += 1 }
        return "\(name) \(number)"
    }

    static func uniqueAppName(_ name: String) -> String {
        let taken = Set(installedApps().map { $0.lowercased() })
        if !taken.contains(name.lowercased()) { return name }
        var number = 2
        while taken.contains("\(name) \(number)".lowercased()) { number += 1 }
        return "\(name) \(number)"
    }

    /// Gives every card its own word, keeping the first one that has it. Returns the cards that were renumbered.
    @discardableResult static func fixClashes() -> [String] {
        var cards = CardTemplateStore.load()
        var changed: [String] = []
        var seen = Set<String>()
        for index in cards.indices {
            let word = cards[index].prefix.lowercased().filter { $0.isLetter || $0.isNumber }
            var final = word.isEmpty ? "app" : word
            var number = 2
            while seen.contains(final) || otherAppOwns(final, cards[index]) { final = (word.isEmpty ? "app" : word) + "\(number)"; number += 1 }
            seen.insert(final)
            if final != cards[index].prefix { cards[index].prefix = final; changed.append(cards[index].name) }
        }
        if !changed.isEmpty { CardTemplateStore.save(cards); CardTemplateStore.shared.templates = cards }
        return changed
    }

    private static func otherAppOwns(_ word: String, _ card: CardTemplate) -> Bool {
        let own = CardTemplateStore.appName(for: card)
        let cardApps = Set(CardTemplateStore.load().map { CardTemplateStore.appName(for: $0) })
        return installedApps().contains { $0 != own && !cardApps.contains($0) && prefix(ofApp: $0).lowercased() == word }
    }
}

enum AppStudioVoice {
    struct Entry: Identifiable { let id = UUID(); let app: String; let word: String; let phrase: String }

    static func entries() -> [Entry] {
        let apps = (try? JSONDecoder().decode([String].self, from: Data((UserDefaults.standard.string(forKey: "ezmeCustomBuilderAppsJSON") ?? "[]").utf8))) ?? []
        var result: [Entry] = []
        for app in apps where !AppDeletion.isDeleted(app) {
            for phrase in BuilderPhrases.phrases(for: app) { result.append(Entry(app: app, word: AppStudioNames.prefix(ofApp: app), phrase: phrase)) }
        }
        return result
    }

    static func key(_ phrase: String) -> String { BuilderPhrases.normalize(phrase).lowercased() }

    /// The apps that answer the same words, by phrase.
    static func clashes() -> [String: [String]] {
        var byPhrase: [String: Set<String>] = [:]
        for entry in entries() { byPhrase[key(entry.phrase), default: []].insert(entry.app) }
        return byPhrase.filter { $0.value.count > 1 }.mapValues { Array($0).sorted() }
    }

    static func otherApps(using phrase: String, excluding app: String) -> [String] {
        let wanted = key(phrase)
        guard !wanted.isEmpty else { return [] }
        return Array(Set(entries().filter { $0.app != app && key($0.phrase) == wanted }.map(\.app))).sorted()
    }
}

/// A plain list of every app, its keyboard word and its spoken phrases. A phrase two apps share is red, with a box to change it.
struct VoiceCommandListView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var refresh = 0
    @State private var edits: [UUID: String] = [:]

    var body: some View {
        let clashes = AppStudioVoice.clashes()
        VStack(spacing: 0) {
            HStack {
                Text("Voice commands").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                Text(clashes.isEmpty ? "Every phrase is unique." : "\(clashes.count) phrase\(clashes.count == 1 ? "" : "s") used by more than one app. Change one of each.")
                    .font(ZervaFonts.text(13)).foregroundStyle(clashes.isEmpty ? Butter.inkMuted : Color(red: 0.70, green: 0.15, blue: 0.12))
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.kdProminent).tint(Butter.coral)
            }
            .padding(16)
            Divider()
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(AppStudioVoice.entries()) { entry in row(entry, clashes: clashes) }
                }
                .padding(16)
            }
        }
        .frame(width: 760, height: 560)
        .background(Butter.butter)
        .environment(\.colorScheme, .light)
        .id(refresh)
    }

    private func row(_ entry: AppStudioVoice.Entry, clashes: [String: [String]]) -> some View {
        let clash = clashes[AppStudioVoice.key(entry.phrase)]
        let bad = clash != nil
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.app).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Text("\\\(entry.word)-…").font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted)
            }
            .frame(width: 210, alignment: .leading)
            TextField("", text: Binding(get: { edits[entry.id] ?? entry.phrase }, set: { edits[entry.id] = $0 }))
                .textFieldStyle(.plain).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa)
                .padding(.horizontal, 10).frame(height: 32)
                .background(Butter.cream, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(bad ? Color(red: 0.80, green: 0.20, blue: 0.15) : Butter.honey, lineWidth: bad ? 2 : 1))
                .onSubmit { save(entry) }
            if edits[entry.id] != nil && edits[entry.id] != entry.phrase {
                Button("Save") { save(entry) }.buttonStyle(.kdProminent).tint(Butter.coral)
            } else if let clash {
                Text("Also: " + clash.filter { $0 != entry.app }.joined(separator: ", ")).font(ZervaFonts.text(11.5, .semibold))
                    .foregroundStyle(Color(red: 0.70, green: 0.15, blue: 0.12)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).frame(minHeight: 46)
        .background(bad ? Color(red: 0.99, green: 0.90, blue: 0.88) : Butter.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func save(_ entry: AppStudioVoice.Entry) {
        guard let value = edits[entry.id] else { return }
        var phrases = BuilderPhrases.phrases(for: entry.app)
        if let at = phrases.firstIndex(of: entry.phrase) { phrases[at] = value } else { phrases.append(value) }
        BuilderPhrases.save(phrases, for: entry.app)
        if let card = CardTemplateStore.load().first(where: { CardTemplateStore.appName(for: $0) == entry.app }), card.voice != nil, (card.voice ?? "") == entry.phrase {
            var cards = CardTemplateStore.load()
            if let at = cards.firstIndex(where: { $0.id == card.id }) { cards[at].voice = value; CardTemplateStore.save(cards); CardTemplateStore.shared.templates = cards }
        }
        edits[entry.id] = nil
        refresh += 1
    }
}

/// Fn + Space starts or stops listening, in any app. It only watches the keys (it does not touch the typing hook).
@MainActor enum KeyDoVoiceHotkey {
    static let enabledKey = "keydoFnSpaceVoice"
    private static var installed = false

    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    nonisolated static func matches(_ event: NSEvent) -> Bool {
        guard event.keyCode == 49, !event.isARepeat else { return false }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        return flags.contains(.function) && flags.intersection([.command, .option, .control, .shift]).isEmpty
    }

    static func install() {
        guard !installed else { return }
        installed = true
        ClipboardAge.start()
        NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            guard matches(event) else { return }
            Task { @MainActor in toggle() }
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard matches(event), MainActor.assumeIsolated({ enabled }) else { return event }
            Task { @MainActor in toggle() }
            return nil
        }
    }

    static func toggle() {
        guard enabled else { return }
        let voice = KeyDoVoice.shared
        if KeyDoQuickPanel.shared.isShowing {
            KeyDoQuickPanel.shared.hide()
            voice.stop()
        } else {
            KeyDoQuickPanel.shared.show()
            if voice.phase == .off || voice.wakeOnly { voice.start(.app, yielding: true) }
        }
    }
}
