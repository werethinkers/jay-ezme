import SwiftUI

/// Today, like the Mac app: the day, one box for everything, and your shortcuts close at hand.
struct TodayView: View {
    @EnvironmentObject var model: AppModel
    @State private var words = ""
    @StateObject private var people = Birthdays()

    private var query: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Hello"
        }
    }

    private var matches: [Shortcut] {
        let q = query.lowercased()
        return model.shortcuts.filter {
            $0.key.lowercased().contains(q) || $0.name.lowercased().contains(q) || $0.text.lowercased().contains(q)
        }
    }

    var body: some View {
        KDScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 10) {
                        KDMark(size: 34)
                        Text("KeyDo").font(ZervaFonts.text(24, .bold))
                        Spacer()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(greeting).font(ZervaFonts.text(36, .bold)).minimumScaleFactor(0.6).lineLimit(1)
                        Text(Date().formatted(date: .complete, time: .omitted))
                            .font(ZervaFonts.text(16, .semibold)).foregroundColor(Butter.inkMuted)
                    }
                    box
                    if query.isEmpty {
                        plan
                        HStack(spacing: 10) {
                            big("Card", "gift.fill") { model.card = Card() }
                            big("Reply", "arrowshape.turn.up.left.fill") { model.reply = "friendly" }
                            big("Certificate", "rosette") { var card = Card(); card.occasion = "certificate"; model.card = card }
                        }
                        birthdays
                        shortcutsBlock
                        keyboardCard
                    } else {
                        resultsBlock
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
        }
    }

    /// The one thing that matters today.
    private var plan: some View {
        HStack(spacing: 12) {
            Image(systemName: "flag.fill").font(.system(size: 16, weight: .semibold)).foregroundColor(Butter.coral)
            TextField("", text: $model.plan, prompt: Text("What\u{2019}s the main plan today?").foregroundColor(Butter.inkMuted)).font(ZervaFonts.text(17, .semibold)).foregroundColor(Butter.cocoa).submitLabel(.done)
        }
        .kdCard(padding: 15, radius: 18)
    }
    private func big(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundColor(Butter.coral).frame(height: 24, alignment: .leading)
                Text(title).font(ZervaFonts.text(15, .bold)).foregroundColor(Butter.cocoa).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading).kdCard(padding: 14, radius: 18)
        }
        .buttonStyle(KDPressStyle(scale: 0.95))
    }
    private var birthdays: some View {
        VStack(alignment: .leading, spacing: 10) {
            KDHeading(text: "Birthdays")
            if !people.allowed {
                Button { Task { await people.ask(); _ = await Reminders.allowed(); await people.load() } } label: {
                    HStack { Text("Never miss one").font(ZervaFonts.text(16, .semibold)).foregroundColor(Butter.cocoa); Spacer(); Text("Turn on").font(ZervaFonts.text(14, .bold)).foregroundColor(Butter.onCoral).padding(.horizontal, 13).frame(height: 32).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Butter.coral)) }.kdCard(padding: 13, radius: 18)
                }
                .buttonStyle(KDPressStyle(scale: 0.97))
            } else if people.next.isEmpty { Text("No birthdays in your contacts yet.").font(ZervaFonts.text(15)).foregroundColor(Butter.inkMuted) } else {
                ForEach(people.next.prefix(3)) { one in
                    Button { card(for: one) } label: {
                        HStack(spacing: 12) {
                            Group { if let data = one.image, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFill() } else { Text(one.name.prefix(1)).font(ZervaFonts.text(17, .bold)).foregroundColor(Butter.onCoral).frame(maxWidth: .infinity, maxHeight: .infinity).background(Butter.coral) } }
                                .frame(width: 42, height: 42).clipShape(Circle())
                            VStack(alignment: .leading, spacing: 1) { Text(one.name).font(ZervaFonts.text(16, .bold)).foregroundColor(Butter.cocoa); Text(one.when).font(ZervaFonts.text(14)).foregroundColor(Butter.inkMuted) }
                            Spacer()
                            Image(systemName: "gift.fill").foregroundColor(Butter.coral)
                        }
                        .kdCard(padding: 12, radius: 18)
                    }
                    .buttonStyle(KDPressStyle(scale: 0.97)).accessibilityHint("Makes a card")
                }
            }
        }
        .task { await people.load() }
        .onChange(of: people.next, initial: true) { _, list in model.birthdays = list }
    }
    /// The photo from Contacts goes on the card by itself.
    private func card(for one: Birthday) {
        Task { @MainActor in
            var card = Card()
            card.name = one.name
            if let data = await Birthdays.photo(one.id), let made = await CardPhoto.read(data) { card.photo = made.photo; card.face = made.face; card.cut = made.cut }
            model.card = card
        }
    }

    /// One box. Type a name to find a shortcut, or speak.
    private var box: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkle.magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundColor(Butter.coral)
            TextField("", text: $words, prompt: Text("Type or say anything").foregroundColor(Butter.inkMuted))
                .font(ZervaFonts.text(18, .medium)).foregroundColor(Butter.cocoa)
                .submitLabel(.send).onSubmit { let asked = query; guard !asked.isEmpty else { return }; words = ""; model.firstWords = asked; model.showDictation = true }
            if !query.isEmpty {
                Button { words = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundColor(Butter.inkMuted)
                }
                .buttonStyle(KDPressStyle(scale: 0.85))
                .accessibilityLabel("Clear")
            }
            Button { model.showDictation = true } label: {
                Image(systemName: "mic.fill").font(.system(size: 16, weight: .bold)).foregroundColor(Butter.onCoral)
                    .frame(width: 42, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Butter.coral))
            }
            .buttonStyle(KDPressStyle(scale: 0.88))
            .accessibilityLabel("Speak")
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Butter.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Butter.honey, lineWidth: 1))
    }

    private var keyboardCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "keyboard.fill").font(.system(size: 18, weight: .semibold)).foregroundColor(Butter.coral)
                Text("The KeyDo keyboard").font(ZervaFonts.text(18, .bold))
            }
            Text("Type a few letters in any app and your shortcuts appear right there, like the popup on your Mac.")
                .font(ZervaFonts.text(15)).foregroundColor(Butter.inkMuted)
            Button("Turn it on") { withAnimation { model.tab = .settings } }
                .buttonStyle(KDProminentStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kdCard()
    }

    private var shortcutsBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                KDHeading(text: "Your shortcuts")
                Spacer()
                KDChip(title: "See all") { withAnimation { model.tab = .shortcuts } }
            }
            if model.shortcuts.isEmpty {
                Text("No shortcuts yet. Add your first one in Shortcuts.").font(ZervaFonts.text(15)).foregroundColor(Butter.inkMuted)
            } else {
                ForEach(Array(model.shortcuts.prefix(5))) { shortcut in
                    Button { model.copy(shortcut) } label: { ShortcutCard(shortcut: shortcut, trailing: "doc.on.doc") }
                        .buttonStyle(KDPressStyle(scale: 0.97))
                }
                Text("Tap one to copy it.").font(ZervaFonts.text(13, .medium)).foregroundColor(Butter.inkMuted)
            }
        }
    }

    private var resultsBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            if matches.isEmpty {
                Text("Press Send and KeyDo does it").font(ZervaFonts.text(16, .semibold))
                KDChip(title: "Make it a shortcut", symbol: "plus") { withAnimation { model.tab = .shortcuts } }
            } else {
                KDHeading(text: "\(matches.count) found")
                ForEach(matches) { shortcut in
                    Button { model.copy(shortcut) } label: { ShortcutCard(shortcut: shortcut, trailing: "doc.on.doc") }
                        .buttonStyle(KDPressStyle(scale: 0.97))
                }
            }
        }
    }
}
