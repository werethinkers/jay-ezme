// EzMeAppShortcuts.swift
// One full-size page to change the keyboard word and the spoken phrases of every card and poster app.
// The small popups only make the card; choosing and changing commands happens here.
import SwiftUI
import AppKit

enum AppShortcutStore {
    static func apps() -> [String] {
        let all = (try? JSONDecoder().decode([String].self, from: Data((UserDefaults.standard.string(forKey: "ezmeCustomBuilderAppsJSON") ?? "[]").utf8))) ?? []
        return all.filter { !AppDeletion.isDeleted($0) }
    }

    /// Card and poster apps: a name with card, poster, wish or greeting in it, or an app made in App Studio.
    static func isCardOrPoster(_ app: String) -> Bool {
        let lower = app.lowercased()
        if ["card", "poster", "wish", "greeting", "festival", "invite"].contains(where: { lower.contains($0) }) { return true }
        return CardTemplateStore.load().contains { CardTemplateStore.appName(for: $0) == app }
    }

    static func word(of app: String) -> String { AppStudioNames.prefix(ofApp: app) }

    /// Another app that already uses this word, or nil.
    static func owner(of word: String, excluding app: String) -> String? {
        let wanted = word.lowercased()
        guard !wanted.isEmpty else { return nil }
        return apps().first { $0 != app && AppStudioNames.prefix(ofApp: $0).lowercased() == wanted }
    }

    /// Saves the word where the app reads it, and in the card design if the app belongs to one.
    static func setWord(_ raw: String, for app: String) -> String? {
        let word = raw.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !word.isEmpty else { return "Use letters or numbers." }
        if let other = owner(of: word, excluding: app) { return "\\\(word) is already used by \(other)." }
        UserDefaults.standard.set(word, forKey: "ezmeBuilderPrefix." + app)
        var cards = CardTemplateStore.load()
        if let at = cards.firstIndex(where: { CardTemplateStore.appName(for: $0) == app }) {
            cards[at].prefix = word
            CardTemplateStore.save(cards)
            CardTemplateStore.shared.templates = cards
        }
        return nil
    }

    static func setPhrases(_ phrases: [String], for app: String) {
        BuilderPhrases.save(phrases, for: app)
        var cards = CardTemplateStore.load()
        if let at = cards.firstIndex(where: { CardTemplateStore.appName(for: $0) == app }) {
            cards[at].voice = BuilderPhrases.phrases(for: app).first
            CardTemplateStore.save(cards)
            CardTemplateStore.shared.templates = cards
        }
    }
}

struct AppShortcutsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showAll = false
    @State private var search = ""
    @State private var refresh = 0

    private var list: [String] {
        AppShortcutStore.apps().filter { app in
            (showAll || AppShortcutStore.isCardOrPoster(app)) && (search.isEmpty || app.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Shortcuts and voice").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                Text("Change the keyboard word and add the phrases you say for each card and poster app.").font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                Spacer()
                Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { KDOrganizeTray.shared.show() } } label: { Label("Organize pictures and media", systemImage: "tray.full") }.buttonStyle(.kdBordered)
                Button("Done") { dismiss() }.buttonStyle(.kdProminent).tint(Butter.coral)
            }
            .padding(16)
            HStack(spacing: 10) {
                KDField(prompt: "Search apps", text: $search)
                Picker("Show", selection: $showAll) { Text("Cards and posters").tag(false); Text("All apps").tag(true) }.pickerStyle(.segmented).frame(width: 260).labelsHidden()
            }
            .padding(.horizontal, 16).padding(.bottom, 10)
            Divider()
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(list, id: \.self) { app in AppShortcutRow(app: app, refresh: { refresh += 1 }) }
                    if list.isEmpty { Text("No apps match.").font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).padding(30) }
                }
                .padding(16)
            }
        }
        .frame(width: 820, height: 640)
        .background(Butter.butter)
        .id(refresh)
    }
}

private struct AppShortcutRow: View {
    let app: String
    var refresh: () -> Void
    @State private var word = ""
    @State private var phrases: [String] = []
    @State private var fresh = ""
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(app).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer()
                Text("\\").font(ZervaFonts.text(14, .bold)).foregroundStyle(Butter.inkMuted)
                TextField("word", text: $word).textFieldStyle(.plain).font(ZervaFonts.text(14, .medium)).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 10).frame(width: 110, height: 30).background(Butter.cream, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Butter.honey, lineWidth: 1))
                    .onSubmit(saveWord)
                if word.lowercased() != AppShortcutStore.word(of: app).lowercased() { Button("Save") { saveWord() }.buttonStyle(.kdProminent).tint(Butter.coral) }
            }
            KDFlow(spacing: 6) {
                ForEach(Array(phrases.enumerated()), id: \.offset) { item in
                    HStack(spacing: 6) {
                        Image(systemName: "mic.fill").font(.system(size: 10)).foregroundStyle(Butter.inkMuted)
                        Text(item.element).font(ZervaFonts.text(12.5, .medium)).foregroundStyle(Butter.cocoa)
                        Button { remove(item.offset) } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Butter.inkMuted) }.buttonStyle(.kdPress).help("Remove this phrase")
                    }
                    .padding(.horizontal, 10).frame(height: 28).background(Butter.cream, in: Capsule())
                    .overlay(Capsule().stroke(clash(item.element) ? Color(red: 0.80, green: 0.20, blue: 0.15) : Butter.honey, lineWidth: clash(item.element) ? 2 : 1))
                }
                TextField("Add a phrase to say", text: $fresh).textFieldStyle(.plain).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 10).frame(width: 190, height: 28).background(Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
                    .onSubmit(add)
            }
            if !note.isEmpty { Text(note).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Color(red: 0.70, green: 0.15, blue: 0.12)) }
        }
        .padding(12).background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onAppear { word = AppShortcutStore.word(of: app); phrases = BuilderPhrases.phrases(for: app) }
    }

    private func clash(_ phrase: String) -> Bool { !AppStudioVoice.otherApps(using: phrase, excluding: app).isEmpty }

    private func saveWord() {
        if let problem = AppShortcutStore.setWord(word, for: app) { note = problem; return }
        CardTemplateStore.ensureApps()
        note = ""; refresh()
    }

    private func add() {
        let text = BuilderPhrases.normalize(fresh)
        guard !text.isEmpty else { return }
        if phrases.contains(where: { $0.caseInsensitiveCompare(text) == .orderedSame }) { fresh = ""; return }
        let others = AppStudioVoice.otherApps(using: text, excluding: app)
        phrases.append(text); fresh = ""
        AppShortcutStore.setPhrases(phrases, for: app)
        note = others.isEmpty ? "" : "Also said for \(others.joined(separator: ", ")). Change one so the right app runs."
    }

    private func remove(_ index: Int) {
        guard phrases.indices.contains(index) else { return }
        phrases.remove(at: index)
        AppShortcutStore.setPhrases(phrases, for: app)
        note = ""
    }
}
