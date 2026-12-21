// EzMeHomeFlow.swift
// The Home page story in one picture: three ways to feed KeyDo (your data, apps you run, designs you output) become one
// shortcut, and one shortcut can be called by voice, keyboard or (later) gesture. Each part is a button that explains itself,
// shows what you really have, and takes you to the place where you build it.
import SwiftUI

struct KeyDoFlowHero: View {
    var shortcutCount: Int
    var go: (String) -> Void
    var run: (String) -> Void

    @State private var pillar = "connect"
    @State private var showCards = false
    @AppStorage("keydoFlowCollapsed") private var collapsed = false
    @ObservedObject private var voice = KeyDoVoice.shared
    @ObservedObject private var cards = CardTemplateStore.shared

    private struct Pillar: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let symbol: String
        let tiles: [String]
        let tint: Color
    }

    private let pillars: [Pillar] = [
        Pillar(id: "connect", title: "Connect to your data", subtitle: "Mail, calendar, files and more", symbol: "link", tiles: ["envelope.fill", "calendar", "externaldrive.fill", "folder.fill"], tint: Butter.teal),
        Pillar(id: "apps", title: "Create & run apps", subtitle: "Build once, run with a word", symbol: "shippingbox.fill", tiles: ["chevron.left.forwardslash.chevron.right", "bolt.fill", "play.fill", "gearshape.fill"], tint: Butter.coral),
        Pillar(id: "design", title: "Custom design outputs", subtitle: "Cards, PDFs, images, slides", symbol: "display", tiles: ["doc.richtext.fill", "photo.fill", "chart.bar.fill", "rectangle.on.rectangle.angled"], tint: Butter.rose),
    ]

    /// AppBuilder apps the person has, with the word that runs each one.
    private var userApps: [(name: String, word: String)] {
        let defaults = UserDefaults.standard
        let names = (try? JSONDecoder().decode([String].self, from: Data((defaults.string(forKey: "ezmeCustomBuilderAppsJSON") ?? "[]").utf8))) ?? []
        return names.compactMap { name in
            guard !AppDeletion.isDeleted(name), let word = defaults.string(forKey: "ezmeBuilderPrefix." + name), !word.isEmpty else { return nil }
            return (name, word)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if !collapsed {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(pillars) { item in pillarCard(item) }
                }
                flowBar
                detail
                magicBar
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Butter.cream, Butter.butter], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        .sheet(isPresented: $showCards) { CardStudioView() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("One shortcut. Infinite actions.").font(ZervaFonts.display(26)).foregroundStyle(Butter.cocoa)
                Text("Bring in your data, build apps, design outputs. Each one becomes a shortcut you can call by voice or keyboard.")
                    .font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button { withAnimation(.easeInOut(duration: 0.2)) { collapsed.toggle() } } label: {
                Image(systemName: collapsed ? "chevron.down" : "chevron.up").font(.system(size: 12, weight: .bold)).foregroundStyle(Butter.cocoa)
                    .frame(width: 32, height: 32).background(Butter.cream, in: Circle()).overlay(Circle().stroke(Butter.honey, lineWidth: 1))
            }
            .buttonStyle(.plain).help(collapsed ? "Show how KeyDo works" : "Hide this")
        }
    }

    private func pillarCard(_ item: Pillar) -> some View {
        let on = pillar == item.id
        return Button { withAnimation(.easeInOut(duration: 0.18)) { pillar = item.id } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: item.symbol).font(.system(size: 18, weight: .bold)).foregroundStyle(item.tint)
                        .frame(width: 38, height: 38).background(item.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    Text(item.title).font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                Text(item.subtitle).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                HStack(spacing: 8) {
                    ForEach(item.tiles, id: \.self) { tile in
                        Image(systemName: tile).font(.system(size: 13, weight: .semibold)).foregroundStyle(item.tint)
                            .frame(width: 32, height: 32).background(Butter.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(item.tint.opacity(0.25), lineWidth: 1))
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
            .background(item.tint.opacity(on ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(item.tint.opacity(on ? 0.9 : 0.25), lineWidth: on ? 2 : 1))
        }
        .buttonStyle(.plain)
    }

    /// One shortcut, then the three ways to call it.
    private var flowBar: some View {
        VStack(spacing: 10) {
            Image(systemName: "arrow.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Butter.coral)
            Label("One shortcut", systemImage: "bolt.fill").font(ZervaFonts.text(16, .bold)).foregroundStyle(.white)
                .padding(.horizontal, 22).frame(height: 40)
                .background(LinearGradient(colors: [Color(red: 0.98, green: 0.45, blue: 0.35), Color(red: 0.92, green: 0.30, blue: 0.55)], startPoint: .leading, endPoint: .trailing), in: Capsule())
            HStack(spacing: 10) {
                triggerChip("Voice", "mic.fill", on: voice.phase == .listening && !voice.wakeOnly, help: "Click, then say what you want. For example: open my files.") {
                    if voice.phase == .off || voice.wakeOnly { voice.start(.app, yielding: true) } else { voice.stop() }
                }
                triggerChip("Keyboard", "keyboard", on: false, help: "Press the backslash key in any app to open your shortcuts.") { run("open popup") }
                triggerChip("Gesture", "hand.tap.fill", on: false, help: "Gestures are not in KeyDo yet. Voice and keyboard work today.") {}
                    .opacity(0.55)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func triggerChip(_ title: String, _ symbol: String, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(ZervaFonts.text(13, .semibold)).foregroundStyle(on ? Color(white: 0.1) : Butter.cocoa)
                .padding(.horizontal, 16).frame(width: 130, height: 36)
                .background(on ? Butter.coral : Butter.cream, in: Capsule())
                .overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
        }
        .buttonStyle(.plain).help(help)
    }

    private var detail: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text(detailTitle).font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa)
                Text(detailText).font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                Text("Try saying").font(ZervaFonts.text(11, .semibold)).foregroundStyle(Butter.inkMuted).padding(.top, 2)
                HomeFlowPhrases(items: examples) { phrase in run(phrase) }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Text(listTitle).font(ZervaFonts.text(11, .semibold)).foregroundStyle(Butter.inkMuted)
                listContent
                Spacer(minLength: 4)
                HStack(spacing: 8) { actions }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Butter.honey, lineWidth: 1))
    }

    private var detailTitle: String {
        switch pillar {
        case "connect": return "Connect to your data"
        case "apps": return "Create & run apps"
        default: return "Custom design outputs"
        }
    }

    private var detailText: String {
        switch pillar {
        case "connect": return "Link your accounts and files, then let KeyDo suggest shortcuts from what it finds. Shortcut ideas reads your own shortcuts and proposes the ones you are missing."
        case "apps": return "Build an app once. It gets its own word, so typing it, saying it or picking it from the popup runs it every time, with no setup."
        default: return "Design the card, page or document once. Then fill it with a name by shortcut. Every card below can be edited, and you can add your own."
        }
    }

    private var examples: [String] {
        switch pillar {
        case "connect": return ["open connectors", "open my files", "open clipboard"]
        case "apps": return ["open app builder", "open wish studio", "open ezyourlife apps"]
        default: return ["open app designer", "open wish studio", "open collection builder"]
        }
    }

    private var listTitle: String {
        switch pillar {
        case "connect": return "WHERE YOUR DATA LIVES"
        case "apps": return "YOUR APPS AND THEIR WORDS"
        default: return "YOUR CARD DESIGNS"
        }
    }

    @ViewBuilder private var listContent: some View {
        switch pillar {
        case "connect":
            VStack(alignment: .leading, spacing: 6) {
                row("Connectors", "Gmail, Calendar, Drive and more", "puzzlepiece.extension.fill") { go("Connectors") }
                row("My Files", "Find, rename and organise files", "folder.fill") { go("My Files") }
                row("Shortcut ideas", "Suggestions from what you have", "lightbulb.fill") { go("Shortcut ideas") }
            }
        case "apps":
            let apps = Array(userApps.prefix(5))
            if apps.isEmpty {
                Text("No apps yet. Create one and its word appears here.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(apps, id: \.name) { app in
                        row(app.name, "\(app.word)-…", "bolt.fill") {
                            UserDefaults.standard.set(app.name, forKey: "ezmeAIBuilderApp")
                            go("AppBuilder")
                        }
                    }
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(cards.templates.prefix(5))) { card in
                    row(card.name, "\(card.prefix)-Name", "paintpalette.fill") { showCards = true }
                }
                if cards.templates.count > 5 { Text("+ \(cards.templates.count - 5) more").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted) }
            }
        }
    }

    @ViewBuilder private var actions: some View {
        switch pillar {
        case "connect":
            pill("Connect your data", "link", primary: true) { go("Connectors") }
        case "apps":
            pill("Create an app", "wand.and.stars", primary: true) { go("AppBuilder") }
            pill("WishStudio", "party.popper.fill", primary: false) { go("WishStudio") }
        default:
            pill("Edit card designs", "paintpalette", primary: true) { showCards = true }
            pill("AppDesigner", "paintpalette.fill", primary: false) { go("AppDesigner") }
        }
    }

    private func row(_ title: String, _ detail: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.coralInk).frame(width: 26, height: 26)
                    .background(Butter.coral.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer(minLength: 6)
                Text(detail).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Butter.inkMuted)
            }
            .padding(.horizontal, 8).frame(height: 34)
            .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func pill(_ title: String, _ symbol: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(ZervaFonts.text(13, .semibold)).foregroundStyle(primary ? Color.white : Butter.cocoa)
                .padding(.horizontal, 14).frame(height: 34)
                .background(primary ? Butter.coralInk : Butter.cream, in: Capsule())
                .overlay(Capsule().stroke(primary ? Color.clear : Butter.honey, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var magicBar: some View {
        HStack(spacing: 14) {
            Image(systemName: "sparkles").font(.system(size: 20, weight: .bold)).foregroundStyle(Butter.coral)
            VStack(alignment: .leading, spacing: 2) {
                Text("Magic happens").font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa)
                Text("Your output, instantly: a card, a reply, a page, a file.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            }
            Spacer()
            stat("\(shortcutCount)", "shortcuts")
            stat("\(userApps.count)", "apps")
            stat("\(cards.templates.count)", "card designs")
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Butter.coral.opacity(0.10), in: Capsule())
        .overlay(Capsule().stroke(Butter.coral.opacity(0.45), lineWidth: 1))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa)
            Text(label).font(ZervaFonts.text(10.5)).foregroundStyle(Butter.inkMuted)
        }
        .frame(minWidth: 70)
    }
}

/// Phrases laid out left to right, wrapping to the next line. Each one runs when tapped.
struct HomeFlowPhrases: View {
    var items: [String]
    var tap: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
            ForEach(items, id: \.self) { phrase in
                Button { tap(phrase) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "mic").font(.system(size: 10, weight: .bold)).foregroundStyle(Butter.coralInk)
                        Text("\u{201C}\(phrase)\u{201D}").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    }
                    .padding(.horizontal, 10).frame(height: 30)
                    .background(Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
