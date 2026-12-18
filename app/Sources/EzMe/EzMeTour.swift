// What's new and the guided tour. After an update KeyDo shows what changed once and offers a tour of every page;
// the person can skip it, and can turn Live guidelines on to see a short how-to line on every page.
import SwiftUI
import AppKit

enum KeyDoTour {
    static let seenKey = "keydoWhatsNewSeen"
    static let skipKey = "keydoWhatsNewSkip"
    static let liveKey = "keydoLiveGuidelines"

    static var versionKey: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return (info["CFBundleShortVersionString"] as? String ?? "0") + "." + (info["CFBundleVersion"] as? String ?? "0")
    }
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    /// The notes of this build, copied into the app when it is built.
    static var notes: String {
        guard let url = Bundle.main.url(forResource: "WhatsNew", withExtension: "md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }

    struct Step: Identifiable { let id: String; let title: String; let text: String }

    static var steps: [Step] {
        var seen = Set<String>()
        var out: [Step] = []
        for area in ButterNav.areas {
            for item in area.items where !seen.contains(item.id) {
                seen.insert(item.id)
                out.append(Step(id: item.id, title: item.title, text: item.hint))
            }
        }
        return out
    }

    /// A how-to line for the page the person is on, shown when Live guidelines is on.
    static func guideline(for section: String) -> String {
        switch section {
        case "Dashboard", "Home": return "Start here. Press the backslash key in any app to open your shortcuts, or say \u{201C}open popup\u{201D}."
        case "Prompt Builder": return "Write or paste a prompt, press Smart edit to change parts of it, pick a Tone, then send it to an AI site or WhatsApp with wa-code."
        case "Clipboard": return "Copy anything. Press Next on an item to see what you can do with it. Open Clipboard analytics for where and when you copy."
        case "My Files": return "Browse folders like Finder. Press People to group the pictures in a folder by face."
        case "Daily Brief": return "Read what matters today. Add WhatsApp groups as wa- chats and clear quiet ones."
        case "Collection Builder": return "Describe a set of shortcuts and let AI build it."
        default: return "Say \u{201C}open \(section.lowercased())\u{201D} to come back here by voice."
        }
    }
}

/// The help button in the top bar: what's new, the tour, and the Live guidelines switch.
struct ButterTourButton: View {
    @Binding var section: String
    @AppStorage(KeyDoTour.seenKey) private var seen = ""
    @AppStorage(KeyDoTour.skipKey) private var skipAfterUpdates = false
    @AppStorage(KeyDoTour.liveKey) private var live = false
    @State private var showNew = false
    @State private var touring = false
    @State private var step = 0

    var body: some View {
        Menu {
            Button("What\u{2019}s new in this version") { showNew = true }
            Button("Take the tour") { startTour() }
            Divider()
            Toggle("Live guidelines on every page", isOn: $live)
            Toggle("Don\u{2019}t show What\u{2019}s new after updates", isOn: $skipAfterUpdates)
        } label: {
            Image(systemName: touring ? "questionmark.circle.fill" : "questionmark.circle").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.cocoa).padding(5)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("What\u{2019}s new, the tour and live guidelines")
        .popover(isPresented: $touring, arrowEdge: .bottom) { tourCard }
        .sheet(isPresented: $showNew) { whatsNew }
        .onAppear {
            guard !skipAfterUpdates, seen != KeyDoTour.versionKey, !KeyDoTour.notes.isEmpty else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { showNew = true }
        }
    }

    private func startTour() { step = 0; showNew = false; goTo(0); touring = true }

    private func goTo(_ index: Int) {
        let steps = KeyDoTour.steps
        guard steps.indices.contains(index) else { return }
        step = index
        section = steps[index].id
    }

    private var tourCard: some View {
        let steps = KeyDoTour.steps
        let current = steps.indices.contains(step) ? steps[step] : nil
        let tourScenes: [String: KeyDoArtScene] = ["shortcut": .shortcuts, "collection": .manage, "wish": .create, "web": .browse, "connectors": .setup, "voice": .home, "ask": .create]
        let artScene: KeyDoArtScene = step == 0 ? .welcome : (tourScenes[current?.id ?? ""] ?? KeyDoArtBanner.look(for: current?.id ?? "Home").scene)
        return VStack(alignment: .leading, spacing: 10) {
            KeyDoArt(scene: artScene, height: 96).frame(maxWidth: .infinity)
            Text("Step \(step + 1) of \(steps.count)").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
            Text(current?.title ?? "").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            Text(current?.text ?? "").font(KeyDoType.body).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            if let current { Text(KeyDoTour.guideline(for: current.id)).font(KeyDoType.small).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Button("Skip tour") { touring = false }
                Spacer()
                Button("Back") { goTo(step - 1) }.disabled(step == 0)
                if step + 1 < steps.count {
                    Button("Next") { goTo(step + 1) }.buttonStyle(.borderedProminent).tint(Butter.coral)
                } else {
                    Button("Done") { touring = false }.buttonStyle(.borderedProminent).tint(Butter.coral)
                }
            }
        }
        .padding(16).frame(width: 340)
        .background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
    }

    private var whatsNew: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text("What\u{2019}s new in KeyDo \(KeyDoTour.version)").font(ZervaFonts.display(26)).tracking(-0.6).foregroundStyle(Butter.cocoa)
                Spacer(minLength: 8)
                KeyDoArt(scene: .update, height: 70)
            }
            ScrollView {
                Text(attributed(KeyDoTour.notes.isEmpty ? "These notes are not available in this build." : KeyDoTour.notes))
                    .font(KeyDoType.small).foregroundStyle(Butter.cocoa).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(height: 320)
            Toggle("Don\u{2019}t show this after updates", isOn: $skipAfterUpdates).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
            HStack {
                Button("Skip") { seen = KeyDoTour.versionKey; showNew = false }
                Spacer()
                Button("Take the tour") { seen = KeyDoTour.versionKey; startTour() }.buttonStyle(.borderedProminent).tint(Butter.coral)
            }
        }
        .padding(20).frame(width: 560)
        .background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
        .onDisappear { seen = KeyDoTour.versionKey }
    }

    private func attributed(_ markdown: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
    }
}
