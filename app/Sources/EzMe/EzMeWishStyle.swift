// EzMeWishStyle.swift
// Wish Studio step 1 is not only for greeting cards. A "prompt style" sets what the app makes (Greeting card,
// Business card, Quote, Sootra, Morning message, Thought, Book abstract or your own), what the three text lines are
// called, the starting artwork prompt, and lets you add more lines that are typed each time or fixed.

import SwiftUI

struct WishPromptStyle: Identifiable, Hashable {
    let id: String
    let name: String
    let noun: String            // used in the ChatGPT prompt: "for a <noun>"
    let cardTitle: String
    let sampleHeading: String
    let valueLabel: String
    let sampleValue: String
    let signPrefix: String
    let sampleSign: String
    let showSign: Bool
    let brief: String

    static let all: [WishPromptStyle] = [
        WishPromptStyle(id: "greeting", name: "Greeting card", noun: "greeting card", cardTitle: "Your greeting", sampleHeading: "Happy Birthday", valueLabel: "Name", sampleValue: "Rohit", signPrefix: "From ", sampleSign: "Jay Jain & Family", showSign: true,
                        brief: "Elegant artwork with celebratory details around the edges. Leave the centre clear for the recipient's name."),
        WishPromptStyle(id: "business", name: "Business card", noun: "business card", cardTitle: "Your business card", sampleHeading: "Company name", valueLabel: "Name", sampleValue: "Your Name", signPrefix: "", sampleSign: "Title \u{00B7} Phone \u{00B7} Email", showSign: true,
                        brief: "Clean, professional card background with a subtle pattern or a colour band along one side. Leave generous clear space for the name, title, phone and email."),
        WishPromptStyle(id: "quote", name: "Quote", noun: "quote card", cardTitle: "Your quote", sampleHeading: "Quote of the day", valueLabel: "Quote", sampleValue: "Write the quote here", signPrefix: "\u{2014} ", sampleSign: "Author", showSign: true,
                        brief: "Calm, elegant background with a soft texture and gentle colour. Keep the centre wide and clear for the quote and the bottom for the author."),
        WishPromptStyle(id: "sootra", name: "Sootra / Shloka", noun: "devotional verse card", cardTitle: "Your sootra", sampleHeading: "Sootra", valueLabel: "Verse", sampleValue: "Write the verse here", signPrefix: "", sampleSign: "Source or meaning", showSign: true,
                        brief: "Traditional Indian devotional style with fine ornamental borders, lotus or mandala details in the corners, warm saffron and gold tones. Keep the centre clear for the verse."),
        WishPromptStyle(id: "morning", name: "Morning message", noun: "good morning message card", cardTitle: "Your message", sampleHeading: "Good Morning", valueLabel: "Name", sampleValue: "Rohit", signPrefix: "From ", sampleSign: "Jay Jain & Family", showSign: true,
                        brief: "Fresh sunrise-inspired background with soft light, flowers or sky. Leave the centre clear for the message and the bottom for the sender."),
        WishPromptStyle(id: "thought", name: "Thought of the day", noun: "thought card", cardTitle: "Your thought", sampleHeading: "Thought of the day", valueLabel: "Thought", sampleValue: "Write the thought here", signPrefix: "\u{2014} ", sampleSign: "Author", showSign: true,
                        brief: "Minimal, thoughtful background with a soft gradient and a few quiet shapes. Keep the centre clear for the text."),
        WishPromptStyle(id: "book", name: "Book abstract", noun: "book abstract card", cardTitle: "Your book abstract", sampleHeading: "Book title", valueLabel: "Abstract", sampleValue: "Write the short abstract here", signPrefix: "By ", sampleSign: "Author", showSign: true,
                        brief: "Refined editorial background with a paper texture and a slim border. Space at the top for the title and a large clear area for the abstract."),
        WishPromptStyle(id: "custom", name: "My own style", noun: "card", cardTitle: "Your card", sampleHeading: "Heading", valueLabel: "Text", sampleValue: "Your text", signPrefix: "", sampleSign: "Sign-off", showSign: true,
                        brief: "Describe the background you want. Keep the centre clear for text.")
    ]

    static func find(_ id: String) -> WishPromptStyle { all.first { $0.id == id } ?? all[0] }
}

/// One more line on the card. Typed each time you make one, or fixed text that stays the same.
struct WishExtraField: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var key: String
    var label: String
    var fixed: Bool = false
    var value: String = ""
}

enum WishStyleStore {
    static func styleID(_ appID: String) -> String { UserDefaults.standard.string(forKey: "wishStyle." + appID) ?? "greeting" }
    static func style(_ appID: String) -> WishPromptStyle { WishPromptStyle.find(styleID(appID)) }
    static func valueLabel(_ appID: String) -> String { UserDefaults.standard.string(forKey: "wishValueLabel." + appID) ?? style(appID).valueLabel }
    static func signPrefix(_ appID: String) -> String { UserDefaults.standard.string(forKey: "wishSignPrefix." + appID) ?? style(appID).signPrefix }
    static func showSign(_ appID: String) -> Bool { UserDefaults.standard.object(forKey: "wishShowSign." + appID) as? Bool ?? style(appID).showSign }

    static func extras(_ appID: String) -> [WishExtraField] {
        guard let data = UserDefaults.standard.data(forKey: "wishExtras." + appID), let list = try? JSONDecoder().decode([WishExtraField].self, from: data) else { return [] }
        return list
    }
    static func saveExtras(_ list: [WishExtraField], appID: String) {
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: "wishExtras." + appID) }
    }
    static func slug(_ label: String) -> String {
        let base = label.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
        let trimmed = base.split(separator: "-").joined(separator: "-")
        return trimmed.isEmpty ? "line" : trimmed
    }
}

/// The picker and the small settings under it, shown at the top of step 1.
struct WishStyleControls: View {
    let appID: String
    @Binding var heading: String
    var onChange: () -> Void
    var onStyle: (WishPromptStyle) -> Void
    @State private var styleID = "greeting"
    @State private var valueLabel = ""
    @State private var signPrefix = ""
    @State private var showSign = true
    @State private var extras: [WishExtraField] = []
    @State private var open = false

    private var style: WishPromptStyle { WishPromptStyle.find(styleID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("Prompt style").font(.system(size: 12, weight: .semibold))
                Menu {
                    ForEach(WishPromptStyle.all) { item in Button(item.name) { choose(item) } }
                } label: { Label(style.name, systemImage: "square.text.square") }
                    .menuStyle(.borderlessButton).fixedSize()
                Spacer()
                Button { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } } label: {
                    Label(open ? "Hide lines" : "Customize lines", systemImage: open ? "chevron.up" : "slider.horizontal.3")
                }.buttonStyle(SimpleQuietButton())
            }
            if open {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("Middle line is called").font(.system(size: 12)).foregroundStyle(WishSimpleTheme.muted)
                        TextField("Name", text: $valueLabel).textFieldStyle(.roundedBorder).frame(width: 150)
                            .onChange(of: valueLabel) { _, v in UserDefaults.standard.set(v, forKey: "wishValueLabel." + appID); onChange() }
                    }
                    HStack(spacing: 8) {
                        Toggle("Show a sign-off line", isOn: $showSign).toggleStyle(.checkbox).font(.system(size: 12))
                            .onChange(of: showSign) { _, v in UserDefaults.standard.set(v, forKey: "wishShowSign." + appID); onChange() }
                        Text("starts with").font(.system(size: 12)).foregroundStyle(WishSimpleTheme.muted)
                        TextField("From", text: $signPrefix).textFieldStyle(.roundedBorder).frame(width: 90).disabled(!showSign)
                            .onChange(of: signPrefix) { _, v in UserDefaults.standard.set(v, forKey: "wishSignPrefix." + appID); onChange() }
                    }
                    Text("More lines").font(.system(size: 12, weight: .semibold)).padding(.top, 2)
                    ForEach($extras) { $extra in
                        HStack(spacing: 8) {
                            TextField("Line name, e.g. Phone", text: $extra.label).textFieldStyle(.roundedBorder).frame(width: 150)
                            Picker("", selection: $extra.fixed) { Text("Typed each time").tag(false); Text("Fixed text").tag(true) }.labelsHidden().frame(width: 140)
                            TextField(extra.fixed ? "Text that stays the same" : "Example", text: $extra.value).textFieldStyle(.roundedBorder)
                            Button { extras.removeAll { $0.id == extra.id }; saveExtras() } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain).help("Remove this line")
                        }
                        .onChange(of: extra) { _, _ in saveExtras() }
                    }
                    HStack(spacing: 8) {
                        Button { extras.append(WishExtraField(key: "line" + String(extras.count + 1), label: "")); saveExtras() } label: { Label("Add a line", systemImage: "plus") }.buttonStyle(SimpleQuietButton())
                        Menu {
                            Button("Today's date") { addFixed("Date", Self.today("d MMMM yyyy")) }
                            Button("Day of the week") { addFixed("Day", Self.today("EEEE")) }
                        } label: { Label("Add today's…", systemImage: "calendar") }.menuStyle(.borderlessButton).fixedSize()
                    }
                    Text("Typed-each-time lines become fields in the app, so they can also be filled from a shortcut, a function or a collection. Fixed lines are saved on the template.")
                        .font(.system(size: 11)).foregroundStyle(WishSimpleTheme.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 8).fill(WishSimpleTheme.white))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(WishSimpleTheme.line, lineWidth: 0.5))
            }
        }
        .onAppear { load() }
    }

    private static func today(_ format: String) -> String {
        let f = DateFormatter(); f.dateFormat = format; return f.string(from: Date())
    }

    private func addFixed(_ label: String, _ value: String) {
        extras.append(WishExtraField(key: WishStyleStore.slug(label) + String(extras.count + 1), label: label, fixed: true, value: value)); saveExtras()
    }

    private func load() {
        styleID = WishStyleStore.styleID(appID)
        valueLabel = WishStyleStore.valueLabel(appID)
        signPrefix = WishStyleStore.signPrefix(appID)
        showSign = WishStyleStore.showSign(appID)
        extras = WishStyleStore.extras(appID)
    }

    private func saveExtras() {
        for index in extras.indices where extras[index].key.isEmpty || extras[index].key.hasPrefix("line") { extras[index].key = WishStyleStore.slug(extras[index].label) + String(index + 1) }
        WishStyleStore.saveExtras(extras, appID: appID); onChange()
    }

    /// Picking a style fills the sample text, labels and artwork prompt. Everything can still be edited afterwards.
    private func choose(_ item: WishPromptStyle) {
        let d = UserDefaults.standard
        d.set(item.id, forKey: "wishStyle." + appID)
        d.set(item.valueLabel, forKey: "wishValueLabel." + appID)
        d.set(item.signPrefix, forKey: "wishSignPrefix." + appID)
        d.set(item.showSign, forKey: "wishShowSign." + appID)
        d.set(item.brief, forKey: "wishBrief." + appID)
        d.set(item.sampleValue, forKey: "wishExample." + appID)
        d.set(item.signPrefix + item.sampleSign, forKey: "wishSender." + appID)
        load()
        heading = item.sampleHeading
        onStyle(item)
    }
}
