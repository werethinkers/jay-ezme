import AppKit
import SwiftUI

// Three marketplaces in one window: Connectors (buy with credits, shortcuts are made for you),
// Apps (one unique command per app, same word by keyboard and voice) and Templates (the card design library).

struct MarketConnector: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let credits: Int
    let how: String
}

struct MarketBouquet: Codable, Identifiable {
    var id = UUID().uuidString
    var connector: String
    var group: String
    var count: Int
    var date = Date()
}

@MainActor final class MarketStore: ObservableObject {
    static let shared = MarketStore()
    private static let key = "keydoMarketBouquets"

    static let catalogue: [MarketConnector] = [
        MarketConnector(id: "contacts", title: "Contacts", detail: "Name, mobile and email shortcuts for every contact.", symbol: "person.2.fill", credits: 20,
                        how: "Choose a contacts file: .vcf or .csv from Mac Contacts, Google or LinkedIn."),
        MarketConnector(id: "gmail", title: "Gmail contacts", detail: "Your Google Contacts as shortcuts. Type the name, get the email.", symbol: "envelope.fill", credits: 30,
                        how: "In Google Contacts press Export, then choose the .csv file here."),
        MarketConnector(id: "zoho", title: "Zoho CRM", detail: "Leads, contacts or deals from a Zoho export, one shortcut each.", symbol: "chart.bar.doc.horizontal.fill", credits: 50,
                        how: "In Zoho CRM export a module as .csv, then choose it here."),
        MarketConnector(id: "drive", title: "Drive and My Files", detail: "Pick up to 40 files (logos, brochures, photos). Each becomes a shortcut that pastes the file.", symbol: "externaldrive.fill", credits: 100,
                        how: "Choose the files from your Mac or from a synced Google Drive folder.")
    ]

    @Published var bouquets: [MarketBouquet] { didSet { save() } }
    @Published var message = ""

    init() {
        if let text = UserDefaults.standard.string(forKey: Self.key), let list = try? JSONDecoder().decode([MarketBouquet].self, from: Data(text.utf8)) { bouquets = list } else { bouquets = [] }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(bouquets) else { return }
        UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: Self.key)
    }

    private func uniqueKey(_ raw: String, taken: inout Set<String>) -> String {
        let stem = String(raw.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(14))
        let base = stem.isEmpty ? "file" : stem
        var key = "/" + base
        var number = 2
        while taken.contains(key.lowercased()) { key = "/\(base)\(number)"; number += 1 }
        taken.insert(key.lowercased())
        return key
    }

    /// Pick the file first (cancelling costs nothing), then pay, then build the shortcuts. If nothing could be made the credits are returned.
    func buy(_ connector: MarketConnector) {
        guard let db = AppDesignContext.shared.db else { message = "Open KeyDo once, then try again."; return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = connector.id == "drive"
        panel.message = connector.how
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let first = panel.urls.first else { return }
        let credits = CreditsCenter.shared
        guard let charge = credits.charge(.connector, cost: connector.credits, detail: connector.title) else { message = credits.lastMessage; return }
        var clips: [Clip] = []
        do {
            switch connector.id {
            case "contacts", "gmail":
                let contacts = try EzContactImport.parse(url: first)
                clips = EzContactImport.shortcuts(for: contacts, style: .firstOnly, fields: [.name, .mobile, .email], group: connector.title)
            case "zoho":
                let table = try EzContactImport.readTable(url: first)
                if !table.headers.isEmpty {
                    let nameColumn = table.headers.firstIndex { $0.lowercased().contains("name") } ?? 0
                    clips = EzContactImport.tableShortcuts(headers: table.headers, rows: table.rows, nameColumn: nameColumn,
                                                           columns: Set(0..<min(table.headers.count, 8)), shortWords: false, group: connector.title, note: connector.title)
                }
            default:
                let folder = db.dir.appendingPathComponent("Attachments", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                var taken = Set(db.clips.map { $0.key.lowercased() })
                for url in panel.urls.prefix(40) {
                    let target = folder.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
                    guard (try? FileManager.default.copyItem(at: url, to: target)) != nil else { continue }
                    let name = url.deletingPathExtension().lastPathComponent
                    clips.append(Clip(key: uniqueKey(name, taken: &taken), name: name, text: "", group: connector.title, files: [target.path], directMediaPaste: true))
                }
            }
        } catch {
            credits.refund(charge, reason: "Connector failed")
            message = "That file could not be read. Credits returned."
            return
        }
        let existing = Set(db.clips.map { $0.key.lowercased() })
        let fresh = clips.filter { !existing.contains($0.key.lowercased()) }
        guard !fresh.isEmpty else {
            credits.refund(charge, reason: "No shortcuts made")
            message = "Nothing new to add from that file. Credits returned."
            return
        }
        if !db.collections.contains(where: { $0.caseInsensitiveCompare(connector.title) == .orderedSame }) { db.collections.append(connector.title) }
        db.clips.append(contentsOf: fresh)
        if let index = bouquets.firstIndex(where: { $0.group == connector.title }) {
            bouquets[index].count += fresh.count
        } else {
            bouquets.append(MarketBouquet(connector: connector.title, group: connector.title, count: fresh.count))
        }
        message = "Added \(fresh.count) shortcuts to \u{201C}\(connector.title)\u{201D}. Say a name, or type its code. Edit them any time in your shop below."
    }

    func openShop(_ bouquet: MarketBouquet) {
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.post(name: .keydoQuickRun, object: nil, userInfo: ["phrase": "open " + bouquet.group])
    }
}

@MainActor enum MarketTemplates {
    static let instructions = """
    Make me one KeyDo greeting card design as JSON only, with exactly these keys: name, prefix (one short lowercase word), eyebrow (small capital line), line1, line2, message (two sentences), accentHex and paperHex (6 hex digits, no #), art (one of cake, trophy, star, heart, gift, none). Example: {"name":"Diwali","prefix":"diwali","eyebrow":"FESTIVAL OF LIGHTS","line1":"Happy","line2":"Diwali","message":"May your home glow with joy and light.","accentHex":"B5532A","paperHex":"FBE9D9","art":"star"}
    """

    static func copyJSON(_ card: CardTemplate) -> String {
        let object: [String: Any] = ["name": card.name, "prefix": card.prefix, "eyebrow": card.eyebrow, "line1": card.line1, "line2": card.line2,
                                     "message": card.message, "accentHex": card.accentHex, "paperHex": card.paperHex, "art": card.art]
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) else { return "Could not copy." }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(String(decoding: data, as: UTF8.self), forType: .string)
        return "Copied \u{201C}\(card.name)\u{201D}. Paste it in ChatGPT to change it, or share it."
    }

    static func importFromClipboard() -> String {
        guard var text = NSPasteboard.general.string(forType: .string), let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close else {
            return "Copy a template first (the JSON ChatGPT gave you)."
        }
        text = String(text[open...close])
        guard var object = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else { return "That is not a template. Ask ChatGPT again with the instructions." }
        let fill: [String: Any] = ["id": "", "name": "My template", "prefix": "card", "eyebrow": "", "line1": "", "line2": "", "message": "", "accentHex": "703D94", "paperHex": "F0E1F5", "art": "star", "builtIn": false]
        for (key, value) in fill where object[key] == nil { object[key] = value }
        guard let data = try? JSONSerialization.data(withJSONObject: object), var card = try? JSONDecoder().decode(CardTemplate.self, from: data) else {
            return "Some parts of that template are missing. Use the instructions button."
        }
        card.id = "c-" + String(UUID().uuidString.prefix(6)).lowercased()
        card.builtIn = false
        card.name = AppStudioNames.uniqueCardName(card.name)
        card.prefix = AppStudioNames.uniquePrefix(card.prefix, excluding: "")
        card.accentHex = card.accentHex.replacingOccurrences(of: "#", with: "")
        card.paperHex = card.paperHex.replacingOccurrences(of: "#", with: "")
        CardTemplateStore.shared.templates.append(card)
        CardTemplateStore.ensureApps()
        CardTemplateStore.applyVoicePhrases()
        return "Added \u{201C}\(card.name)\u{201D}. Type \\\(card.prefix)-Name to use it."
    }
}

struct MarketsView: View {
    @State var tab: String
    var onClose: () -> Void
    @ObservedObject private var market = MarketStore.shared
    @ObservedObject private var credits = CreditsCenter.shared
    @ObservedObject private var cards = CardTemplateStore.shared
    @State private var note = ""
    @State private var design = ""
    @State private var newWord = ""

    private static let locked: Set<String> = ["birthday", "anniversary"]

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Text("Marketplace").font(ZervaFonts.text(22, .bold)).foregroundStyle(Butter.cocoa)
                Spacer()
                Label("\(credits.balance) credits", systemImage: "bolt.fill").font(ZervaFonts.text(13, .semibold)).foregroundStyle(Color(white: 0.1))
                    .padding(.horizontal, 12).frame(height: 30).background(Butter.coral, in: Capsule())
                Button("Done", action: onClose).buttonStyle(.kdProminent).tint(Butter.coral)
            }
            HStack(spacing: 4) {
                ForEach(["Connectors", "Apps", "Templates"], id: \.self) { name in
                    Button { tab = name; note = "" } label: {
                        Text(name).font(ZervaFonts.text(14, .semibold)).foregroundStyle(tab == name ? Color(white: 0.1) : Butter.cocoa)
                            .frame(maxWidth: .infinity, minHeight: 34).background(tab == name ? Butter.coral : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3).background(Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
            if !shownNote.isEmpty {
                Text(shownNote).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10).background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            ScrollView {
                VStack(spacing: 10) {
                    switch tab {
                    case "Apps": appsTab
                    case "Templates": templatesTab
                    default: connectorsTab
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .padding(20)
        .frame(minWidth: 620, minHeight: 560)
        .background(Butter.butter)
        .environment(\.colorScheme, .light)
        .onAppear { design = cards.templates.first?.id ?? "" }
    }

    private var shownNote: String { note.isEmpty ? (tab == "Connectors" ? market.message : "") : note }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 12) { content() }
            .padding(12).frame(maxWidth: .infinity)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Butter.honey, lineWidth: 1))
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 16, weight: .bold)).foregroundStyle(Butter.coralInk).frame(width: 38, height: 38)
            .background(Butter.coral.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(ZervaFonts.text(13, .bold)).foregroundStyle(Butter.inkMuted).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
    }

    // MARK: Connectors

    @ViewBuilder private var connectorsTab: some View {
        ForEach(MarketStore.catalogue) { connector in
            card {
                icon(connector.symbol)
                VStack(alignment: .leading, spacing: 3) {
                    Text(connector.title).font(ZervaFonts.text(15, .semibold)).foregroundStyle(Butter.cocoa)
                    Text(connector.detail).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button("Get \u{00B7} \(connector.credits) credits") { market.buy(connector) }.buttonStyle(.kdProminent).tint(Butter.coral)
            }
        }
        card {
            icon("bolt.horizontal.fill")
            VStack(alignment: .leading, spacing: 3) {
                Text("Live sign-in (Zoho, Gmail, Drive)").font(ZervaFonts.text(15, .semibold)).foregroundStyle(Butter.cocoa)
                Text("Coming soon. Until then, export a file and the connector above does the rest.").font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted)
            }
            Spacer(minLength: 8)
        }
        heading("YOUR SHORTCUT SHOPS (free, edit them here)")
        if market.bouquets.isEmpty {
            Text("Nothing yet. Get a connector and its shortcuts appear here.").font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).frame(maxWidth: .infinity, alignment: .leading)
        }
        ForEach(market.bouquets) { bouquet in
            card {
                icon("storefront.fill")
                VStack(alignment: .leading, spacing: 3) {
                    Text(bouquet.group).font(ZervaFonts.text(15, .semibold)).foregroundStyle(Butter.cocoa)
                    Text("\(bouquet.count) shortcuts. Say \u{201C}open \(bouquet.group)\u{201D} or any name in it.").font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted)
                }
                Spacer(minLength: 8)
                Button("Open and edit") { market.openShop(bouquet) }.buttonStyle(.kdBordered)
            }
        }
    }

    // MARK: Apps

    @ViewBuilder private var appsTab: some View {
        Text("Each app has one command word. The same word works by keyboard (\\hbd-Rohit) and by voice. No two apps can share a word.")
            .font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).frame(maxWidth: .infinity, alignment: .leading)
        ForEach(cards.templates) { template in
            MarketAppRow(template: template, locked: Self.locked.contains(template.id)) { note = $0 }
        }
        heading("NEW APP FROM A DESIGN YOU HAVE")
        card {
            Picker("", selection: $design) { ForEach(cards.templates) { Text($0.name).tag($0.id) } }.labelsHidden().frame(width: 190)
            TextField("Command, e.g. vcard", text: $newWord).textFieldStyle(.roundedBorder).frame(maxWidth: .infinity)
            Button("Create") { note = QuickSetup.makeApp(design: design, word: newWord); newWord = "" }.buttonStyle(.kdProminent).tint(Butter.coral)
        }
    }

    // MARK: Templates

    @ViewBuilder private var templatesTab: some View {
        HStack(spacing: 8) {
            Button("New design") { AppStudioWindow.show() }.buttonStyle(.kdProminent).tint(Butter.coral)
            Button("Paste template") { note = MarketTemplates.importFromClipboard() }.buttonStyle(.kdBordered)
            Button("Copy ChatGPT instructions") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(MarketTemplates.instructions, forType: .string)
                note = "Copied. Paste it in ChatGPT, then copy its answer and press Paste template."
            }.buttonStyle(.kdBordered)
            Spacer()
        }
        ForEach(cards.templates) { template in
            card {
                Circle().fill(Color(nsColor: NSColor(cardHex: template.accentHex))).frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(template.name).font(ZervaFonts.text(15, .semibold)).foregroundStyle(Butter.cocoa)
                    Text("Command \\\(template.prefix)-Name").font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted)
                }
                Spacer(minLength: 8)
                Button("Copy") { note = MarketTemplates.copyJSON(template) }.buttonStyle(.kdBordered)
                if !template.builtIn { Button("Remove") { cards.delete(template.id); note = "Removed \(template.name)" }.buttonStyle(.kdBordered) }
            }
        }
    }
}

struct MarketAppRow: View {
    let template: CardTemplate
    let locked: Bool
    var say: (String) -> Void
    @State private var word = ""
    @ObservedObject private var cards = CardTemplateStore.shared

    private var voice: String { BuilderPhrases.phrases(for: CardTemplateStore.appName(for: template)).first ?? "" }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bolt.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Butter.coralInk).frame(width: 38, height: 38)
                .background(Butter.coral.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(template.name).font(ZervaFonts.text(15, .semibold)).foregroundStyle(Butter.cocoa)
                Text(voice.isEmpty ? "Voice: set in App Studio" : "Voice: \u{201C}\(voice) \u{2026}\u{201D}").font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
            }
            Spacer(minLength: 8)
            if locked {
                Text("\\\(template.prefix)-Name").font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa)
            } else {
                TextField("word", text: $word).textFieldStyle(.roundedBorder).frame(width: 110)
                Button("Save") { save() }.buttonStyle(.kdBordered)
            }
        }
        .padding(12).frame(maxWidth: .infinity)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        .onAppear { word = template.prefix }
    }

    private func save() {
        let clean = word.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !clean.isEmpty else { say("Type a command word first."); return }
        if let owner = AppStudioNames.owner(of: clean, excluding: template.id) { say("\u{201C}\(clean)\u{201D} is already used by \(owner). Pick another word."); return }
        guard let index = cards.templates.firstIndex(where: { $0.id == template.id }) else { return }
        cards.templates[index].prefix = clean
        CardTemplateStore.ensureApps()
        CardTemplateStore.applyVoicePhrases()
        word = clean
        say("Saved. Type \\\(clean)-Name.")
    }
}

@MainActor enum MarketsWindow {
    private static var window: NSWindow?

    static func show(tab: String = "Connectors") {
        window?.close()
        let made = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 640), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        made.title = "KeyDo Marketplace"
        made.isReleasedWhenClosed = false
        made.contentView = NSHostingView(rootView: MarketsView(tab: tab, onClose: { window?.close() }))
        made.center()
        window = made
        NSApp.activate(ignoringOtherApps: true)
        made.makeKeyAndOrderFront(nil)
    }
}
