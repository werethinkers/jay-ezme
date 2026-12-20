// Pieces of Wish Studio step 1 (Choose Background): the short "Words on the card" list and the letter editor.
import SwiftUI

/// The words on the card as one short list. Every line can be changed or cleared with its x, one button clears them all,
/// and "Add line" puts one more line on the card (also on a Blank template, which has no words of its own).
struct WishWordsCard: View {
    let appID: String
    @Binding var heading: String
    /// A Blank template has no heading, name or sign-off lines: only the lines added here.
    var blank = false
    var onChange: () -> Void
    @State private var example = ""
    @State private var sender = ""
    @State private var extras: [WishExtraField] = []
    @State private var loaded = false

    private var style: WishPromptStyle { WishStyleStore.style(appID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(blank ? "Lines on the card" : "Words on the card").font(ZervaFonts.text(13, .semibold))
                if !blank {
                    Menu {
                        ForEach(WishPromptStyle.all) { item in Button(item.name) { choose(item) } }
                    } label: { Label(style.name, systemImage: "square.text.square").font(ZervaFonts.text(12)) }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                }
                Spacer()
                Button { clearAll() } label: { Label("Clear all", systemImage: "trash") }.buttonStyle(SimpleQuietButton())
                Button { addLine() } label: { Label("Add line", systemImage: "plus") }.buttonStyle(SimpleQuietButton())
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], alignment: .leading, spacing: 8) {
                if !blank {
                    field(prompt: "Heading", text: $heading, clear: { heading = "" })
                        .onChange(of: heading) { _, _ in onChange() }
                    field(prompt: WishStyleStore.valueLabel(appID), text: $example, clear: { example = "" })
                        .onChange(of: example) { _, v in UserDefaults.standard.set(v, forKey: "wishExample." + appID); onChange() }
                    if WishStyleStore.showSign(appID) {
                        let prefix = WishStyleStore.signPrefix(appID)
                        field(prompt: "Sign-off", text: Binding(get: { sender.hasPrefix(prefix) ? String(sender.dropFirst(prefix.count)) : sender }, set: { sender = prefix + $0 }),
                              clear: { sender = "" })
                            .onChange(of: sender) { _, v in UserDefaults.standard.set(v, forKey: "wishSender." + appID); onChange() }
                    }
                }
                ForEach($extras) { $extra in
                    HStack(spacing: 6) {
                        field(prompt: extra.fixed ? "Fixed text" : "Example", text: $extra.value, clear: { extra.value = "" })
                        Button { extra.fixed.toggle() } label: { Text(extra.fixed ? "Fixed" : "Typed").font(ZervaFonts.text(11, .semibold)) }
                            .buttonStyle(SimpleQuietButton()).help(extra.fixed ? "The same text every time. Press for: typed each time." : "Typed each time you make a card. Press for: fixed text.")
                        Button { extras.removeAll { $0.id == extra.id }; save() } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Delete this line")
                    }
                    .onChange(of: extra) { _, _ in save() }
                }
            }
            if blank && extras.isEmpty {
                Text("A Blank card has no words. Press Add line to put a line on it.").font(ZervaFonts.text(11.5)).foregroundStyle(WishSimpleTheme.muted)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(WishSimpleTheme.white))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(WishSimpleTheme.line, lineWidth: 1))
        .onAppear { load() }
    }

    private func field(prompt: String, text: Binding<String>, clear: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            TextField(prompt, text: text).textFieldStyle(.plain).font(ZervaFonts.text(13))
            if !text.wrappedValue.isEmpty {
                Button(action: clear) { Image(systemName: "xmark.circle.fill").foregroundStyle(Butter.inkMuted) }.buttonStyle(.kdPress).help("Clear this line")
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(WZ.panel2))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(WishSimpleTheme.line, lineWidth: 0.5))
    }

    private func load() {
        let d = UserDefaults.standard
        example = d.string(forKey: "wishExample." + appID) ?? "Rohit"
        sender = d.string(forKey: "wishSender." + appID) ?? "From Jay Jain & Family"
        extras = WishStyleStore.extras(appID)
    }

    private func save() {
        for index in extras.indices where extras[index].key.isEmpty || extras[index].key.hasPrefix("line") {
            extras[index].key = WishStyleStore.slug(extras[index].label) + String(index + 1)
        }
        WishStyleStore.saveExtras(extras, appID: appID)
        onChange()
    }

    private func addLine() {
        let number = extras.count + 1
        extras.append(WishExtraField(key: "line" + String(number), label: "Line " + String(number), fixed: true, value: "New line"))
        save()
    }

    private func clearAll() {
        heading = ""; example = ""; sender = ""; extras = []
        let d = UserDefaults.standard
        d.set("", forKey: "wishExample." + appID); d.set("", forKey: "wishSender." + appID)
        WishStyleStore.saveExtras([], appID: appID)
        onChange()
    }

    /// Picking a style fills the sample words and labels. Every line can still be edited afterwards.
    private func choose(_ item: WishPromptStyle) {
        let d = UserDefaults.standard
        d.set(item.id, forKey: "wishStyle." + appID)
        d.set(item.valueLabel, forKey: "wishValueLabel." + appID)
        d.set(item.signPrefix, forKey: "wishSignPrefix." + appID)
        d.set(item.showSign, forKey: "wishShowSign." + appID)
        d.set(item.brief, forKey: "wishBrief." + appID)
        d.set(item.sampleValue, forKey: "wishExample." + appID)
        d.set(item.signPrefix + item.sampleSign, forKey: "wishSender." + appID)
        heading = item.sampleHeading
        load()
        onChange()
    }
}

/// Starting texts for letters. {{name}} style words become things the person fills in each time.
enum WishLetterKinds {
    static let all: [(name: String, text: String)] = [
        ("Offer letter", """
        {{date}}

        Dear {{name}},

        We are pleased to offer you the position of {{position}} at {{company}}. Your joining date will be {{joiningdate}}.

        Your annual compensation will be {{salary}}, paid monthly and subject to the usual deductions.

        This offer is subject to verification of your documents and references. Please sign and return a copy of this letter to confirm your acceptance.

        We look forward to welcoming you to the team.

        Warm regards,
        {{company}}
        """),
        ("Appointment letter", """
        {{date}}

        Dear {{name}},

        With reference to your application and the interview, you are appointed as {{position}} at {{company}} with effect from {{joiningdate}}.

        Your monthly salary will be {{salary}}. You will report to the person named by the management and follow the company's policies.

        Either side may end this appointment by giving thirty days' written notice.

        Please sign the duplicate copy as your acceptance of these terms.

        Yours sincerely,
        {{company}}
        """),
        ("Experience letter", """
        {{date}}

        To whom it may concern,

        This is to certify that {{name}} worked with {{company}} as {{position}} from {{joiningdate}} to {{lastday}}.

        During this period, {{name}} was sincere, hardworking and dependable. We wish them every success in the future.

        Sincerely,
        {{company}}
        """),
        ("Agreement", """
        AGREEMENT

        This agreement is made on {{date}} between {{partyone}} and {{partytwo}}.

        1. Purpose. The parties agree to {{purpose}}.

        2. Term. This agreement starts on {{startdate}} and continues until it is ended in writing by either party.

        3. Payment. The agreed amount is {{amount}}, payable as the parties settle in writing.

        4. Confidentiality. Each party will keep the other's private information confidential.

        5. Law. This agreement is governed by the laws of India.

        Signed by both parties on the date above.
        """),
        ("My own letter", "")
    ]

    /// The {{words}} in a text, once each, in order.
    static func variables(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "\\{\\{\\s*([A-Za-z0-9 _\\-]+?)\\s*\\}\\}") else { return [] }
        var found: [String] = []
        let whole = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: whole) {
            if let range = Range(match.range(at: 1), in: text) {
                let name = String(text[range]).trimmingCharacters(in: .whitespaces)
                if !name.isEmpty && !found.contains(name) { found.append(name) }
            }
        }
        return found
    }

    /// Paragraphs are separated by an empty line.
    static func paragraphs(of text: String) -> [String] {
        text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

/// A Word-style editor for a letter or agreement: paper that scrolls through the pages, with a toolbar of icons.
struct WishLetterEditor: View {
    let appID: String
    var hasDocument: Bool
    var onUse: (String) -> Void
    @State private var kind = 0
    @State private var rtf: Data?
    @StateObject private var controller = WishPaperController()

    init(appID: String, hasDocument: Bool, onUse: @escaping (String) -> Void) {
        self.appID = appID; self.hasDocument = hasDocument; self.onUse = onUse
        _rtf = State(initialValue: UserDefaults.standard.data(forKey: "wishLetterRTF." + appID))
    }

    private var startText: String { UserDefaults.standard.string(forKey: "wishLetterText." + appID) ?? WishLetterKinds.all[0].text }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("WRITE THE TEXT").font(WZ.display(20)).tracking(0.5)
                Menu {
                    ForEach(Array(WishLetterKinds.all.enumerated()), id: \.offset) { index, item in Button(item.name) { kind = index; controller.setPlain(item.text); save() } }
                } label: { Label(WishLetterKinds.all[kind].name, systemImage: "doc.text").font(ZervaFonts.text(12, .semibold)) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                Spacer()
                Button { use() } label: { Label(hasDocument ? "Update the document" : "Use this document", systemImage: "doc.badge.gearshape") }
                    .buttonStyle(SimplePrimaryButton())
            }
            WishRichToolbar(controller: controller).zIndex(5)
            ZStack {
                WZ.stage
                WishPaperEditor(rtf: $rtf, controller: controller, initialText: startText)
                    .frame(width: WishRichText.paperWidth)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                    .padding(.vertical, 14)
            }
            .frame(minHeight: 250, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(WZ.goldLine, lineWidth: 1))
            Text("Scroll the paper for more pages. Leave an empty line between paragraphs. Each paragraph keeps its font, size, bold, italic, colour and alignment. Put a word in double curly brackets, like {{name}}, and you type it each time you make the letter.")
                .font(ZervaFonts.text(11.5)).foregroundStyle(WishSimpleTheme.muted)
        }
        .onAppear {
            kind = min(UserDefaults.standard.integer(forKey: "wishLetterKind." + appID), WishLetterKinds.all.count - 1)
        }
        .onChange(of: rtf) { _, _ in save() }
    }

    private func save() {
        if let rtf { UserDefaults.standard.set(rtf, forKey: "wishLetterRTF." + appID) }
        if let view = controller.textView { UserDefaults.standard.set(view.string, forKey: "wishLetterText." + appID) }
        UserDefaults.standard.set(kind, forKey: "wishLetterKind." + appID)
    }

    private func use() {
        guard let view = controller.textView else { return }
        let found = WishRichText.paragraphs(of: view.attributedString())
        guard !found.isEmpty else { onUse(""); return }
        WishDocStyles.pending[appID] = found.map { $0.1 }
        onUse(found.map { $0.0 }.joined(separator: "\n\n"))
    }
}
