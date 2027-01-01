import SwiftUI

/// Today, like the Mac app: the day, one box for everything, and your shortcuts close at hand.
struct TodayView: View {
    @EnvironmentObject var model: AppModel
    @State private var words = ""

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
                        keyboardCard
                        shortcutsBlock
                    } else {
                        resultsBlock
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
        }
    }

    /// One box. Type a name to find a shortcut, or speak.
    private var box: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkle.magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundColor(Butter.coral)
            TextField("", text: $words, prompt: Text("Type a name").foregroundColor(Butter.inkMuted))
                .font(ZervaFonts.text(18, .medium)).foregroundColor(Butter.cocoa)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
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
                Text("Nothing called \u{201C}\(query)\u{201D}").font(ZervaFonts.text(16, .semibold))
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
