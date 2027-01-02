import SwiftUI

/// Talk or type. KeyDo does it here, or answers, and says it out loud.
struct VoiceView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var model: AppModel
    @StateObject private var dictator = Dictator()
    @State private var typed = ""
    @State private var said: [Line] = []
    @State private var thinking = false
    /// From the keyboard's Dictate: the words are kept for it instead of being answered.
    var forKeyboard = false

    struct Line: Identifiable, Equatable { let id = UUID(); let mine: Bool; let words: String }
    private let ideas = ["Birthday card for Mia", "Friendly reply", "Poster for a summer sale", "Remind me to call Leo in 20 minutes", "Certificate for Olivia for finishing the course", "18% of 2400"]

    var body: some View {
        KDScreen {
            VStack(spacing: 16) {
                HStack {
                    KDMark(size: 30)
                    Spacer()
                    KDChip(title: "Done") { dictator.cancel(); dismiss() }
                }
                ScrollViewReader { list in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if said.isEmpty {
                                Text(forKeyboard ? "Talk. I\u{2019}ll keep the words for the keyboard." : "Hey. What do you need?").font(ZervaFonts.text(28, .bold)).padding(.bottom, 4)
                                if !forKeyboard { ForEach(ideas, id: \.self) { idea in KDChip(title: idea) { hear(idea) } } }
                            }
                            ForEach(said) { line in bubble(line).id(line.id) }
                            if dictator.isRecording, !dictator.transcript.isEmpty { bubble(Line(mine: true, words: dictator.transcript)).opacity(0.7) }
                            if thinking { ProgressView().padding(.leading, 6) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: said) { _, lines in if let last = lines.last { withAnimation { list.scrollTo(last.id, anchor: .bottom) } } }
                }
                if let message = dictator.message { Text(message).font(ZervaFonts.text(15, .semibold)).foregroundColor(Butter.cocoa) }
                HStack(spacing: 10) {
                    TextField("", text: $typed, prompt: Text("Or type it").foregroundColor(Butter.inkMuted)).kdField().submitLabel(.send).onSubmit { let words = typed; typed = ""; hear(words) }
                    Button { if dictator.isRecording { dictator.stop() } else { listen() } } label: {
                        Image(systemName: dictator.isRecording ? "stop.fill" : "mic.fill").font(.system(size: 22, weight: .bold)).foregroundColor(Butter.onCoral).frame(width: 60, height: 60)
                            .background(Circle().fill(Butter.coral)).background(Circle().fill(Butter.coral.opacity(0.3)).scaleEffect(1 + dictator.level * 0.5)).animation(.easeOut(duration: 0.12), value: dictator.level)
                    }
                    .buttonStyle(KDPressStyle(scale: 0.9)).accessibilityLabel(dictator.isRecording ? "Stop" : "Start speaking")
                }
            }
            .padding(20)
        }
        .onAppear { if model.firstWords.isEmpty { listen() } else { let asked = model.firstWords; model.firstWords = ""; hear(asked) } }
        .onDisappear { dictator.cancel(); Speaker.shared.stop() }
    }

    private func bubble(_ line: Line) -> some View {
        Text(line.words).font(ZervaFonts.text(17, .medium)).foregroundColor(line.mine ? Butter.chosenInk : Butter.cocoa).textSelection(.enabled)
            .padding(.horizontal, 15).padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(line.mine ? Butter.chosen : Butter.surface))
            .frame(maxWidth: .infinity, alignment: line.mine ? .trailing : .leading)
    }
    private func listen() { dictator.finished = { words in hear(words) }; dictator.start() }
    private func answer(_ words: String) { said.append(Line(mine: false, words: words)); Speaker.shared.say(words) }

    private func hear(_ words: String) {
        let clean = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if forKeyboard { SharedStore.savePendingDictation(clean); model.say("Go back, the keyboard types it"); dismiss(); return }
        said.append(Line(mine: true, words: clean))
        switch Heard.read(clean, shortcuts: model.shortcuts) {
        case .card(let occasion, let name, let message, let from):
            var card = Card()
            card.occasion = occasion; card.name = name; card.message = message
            if !from.isEmpty { card.from = from }
            dismiss(); model.openCard(card)
        case .poster(let wish): dismiss(); model.openPoster(wish)
        case .reply(let tone): dismiss(); model.openReply(tone.isEmpty ? "friendly" : tone)
        case .remind(let what, let date):
            Task { @MainActor in
                let fine = await Reminders.add(what, at: date)
                answer(fine ? "Okay, \(date.formatted(.relative(presentation: .named))): \(what)." : "I can\u{2019}t remind you yet. Allow notifications for KeyDo in Settings.")
            }
        case .sum(let value): answer("That\u{2019}s \(value).")
        case .keep(let fact): model.remember(fact); answer("Got it. I\u{2019}ll remember that.")
        case .day: answer(model.day())
        case .shortcut(let one): UIPasteboard.general.string = one.text; answer("Copied \(one.name).")
        case .ask(let question):
            thinking = true
            let talk = said.suffix(6).map { ($0.mine ? "Me: " : "You: ") + $0.words }.joined(separator: "\n"), facts = model.facts.suffix(30).joined(separator: "\n- ")
            Task { @MainActor in
                let made = await Writer.write((facts.isEmpty ? "" : "What you know about me:\n- " + facts + "\n\n") + talk, role: Writer.friend, most: 200)
                thinking = false
                if let made, !made.isEmpty { answer(made) } else {
                    answer("That one needs Apple Intelligence, which is off or not on this iPhone. Cards, replies, reminders, sums and your shortcuts all work.")
                    _ = question
                }
            }
        }
    }
}
