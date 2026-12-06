// EzMeLearn.swift
// Setup > Learn: a short path that shows how everything around you (words you repeat, people, products, verses,
// websites, apps, tools like Google and Zoho) becomes a shortcut or a collection, and how to add connectors.

import SwiftUI

private struct LearnLesson: Identifiable {
    let id: String
    let title: String
    let summary: String
    let symbol: String
    let steps: [String]
    let target: String?
    let targetTitle: String
}

private let learnLessons: [LearnLesson] = [
    LearnLesson(id: "shortcut", title: "Turn words you repeat into a shortcut", summary: "A short word that types a long one, in any app.", symbol: "keyboard",
        steps: ["Think of something you type again and again: an address, a greeting, a reply, a link.",
                "Open Shortcuts and tap New. Give it a short word, like /addr, and paste the full text.",
                "Anywhere on your Mac, press backslash, type the short word and pick it. The full text appears."],
        target: "My shortcuts", targetTitle: "Open Shortcuts"),
    LearnLesson(id: "collection", title: "Turn a list into a collection", summary: "People, products, verses, customers: one place, with fields.", symbol: "square.stack.3d.up",
        steps: ["Pick a list you keep in your head or in scattered notes: clients, gift items, sootras, recipes.",
                "Open Collections and tap +. Name it, then add the fields each item has (name, phone, verse, meaning).",
                "Add items by typing, by voice, or use the Shortcut Builder (People, Pic, Past, Present) to put each person or thing in four parts.",
                "Each item can have its own short word, so a whole list is one backslash away."],
        target: "Collections", targetTitle: "Open Collections"),
    LearnLesson(id: "wish", title: "Turn a collection into designs", summary: "Cards, quotes, sootras, morning messages, business cards.", symbol: "wand.and.stars",
        steps: ["Open WishStudio and pick an app, or make a new one.",
                "In step 1 choose a Prompt style: Greeting card, Business card, Quote, Sootra, Morning message, Thought, Book abstract or your own.",
                "Pick any background. Add any missing lines: fixed text that stays, or lines you type each time.",
                "Finish the steps and the app gets its own short word, so you can make one in seconds."],
        target: "WishStudio", targetTitle: "Open WishStudio"),
    LearnLesson(id: "web", title: "Turn websites and apps into shortcuts", summary: "Open anything by typing its name.", symbol: "link",
        steps: ["Open Apps & links.", "Add a website or an app on this Mac and give it a short word.",
                "Type the word after the backslash and it opens, in a new browser window by default."],
        target: "Apps & links", targetTitle: "Open Apps & links"),
    LearnLesson(id: "connectors", title: "Bring in the tools around you", summary: "Google, Zoho and any web tool you use.", symbol: "puzzlepiece.extension",
        steps: ["Open Setup > Connectors. Google tools and Zoho tools (CRM, Contacts and more) are listed.",
                "Add your own: give it a name and its web address. It shows in your list and opens in the KeyDo browser, where you are already signed in.",
                "Pages you open in the KeyDo browser can be saved as shortcuts.",
                "Two-way sync (reading CRM contacts straight into a collection) needs a sign-in key from each provider. That is a separate step, and KeyDo will say so instead of pretending a link is a sync."],
        target: "Connectors", targetTitle: "Open Connectors"),
    LearnLesson(id: "voice", title: "Say it instead of typing it", summary: "Voice works in the popup, in previews and in Wish Studio.", symbol: "mic",
        steps: ["Tap the mic and say what you want: “rename to sunset beach”, “next”, “make it pink”.",
                "Say “save” to confirm a rename. Say “close” to leave a preview."],
        target: nil, targetTitle: ""),
    LearnLesson(id: "ask", title: "Let KeyDo build the rest", summary: "Describe the app or collection you wish you had.", symbol: "sparkles",
        steps: ["Open Ask KeyDo or AppBuilder and describe it in plain words: “a Sootra of the day app with the verse and meaning”.",
                "Review what it made, change what you like, and save it. It becomes a shortcut."],
        target: "Ask KeyDo", targetTitle: "Open Ask KeyDo"),
]

struct LearnView: View {
    var open: (String) -> Void = { _ in }
    @State private var done: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "keydoLearnDone") ?? [])
    @State private var expanded: String? = "shortcut"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("LEARN").font(.system(size: 10.5, weight: .semibold)).tracking(0.9).foregroundStyle(Butter.coral)
                    Text("Make everything around you a shortcut").font(.system(size: 26, weight: .semibold))
                    Text("Anything you repeat, look up or keep a list of can become a short word or a collection. Follow these seven small lessons, in any order.")
                        .font(.system(size: 13)).foregroundStyle(Butter.cocoa.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        ProgressView(value: Double(done.count), total: Double(learnLessons.count)).frame(width: 160).tint(Butter.coral)
                        Text("\(done.count) of \(learnLessons.count) done").font(.system(size: 11)).foregroundStyle(Butter.cocoa.opacity(0.6))
                    }.padding(.top, 4)
                }
                ForEach(Array(learnLessons.enumerated()), id: \.element.id) { index, lesson in card(index + 1, lesson) }
            }
            .padding(24).frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Butter.cream.opacity(0.4))
    }

    private func card(_ number: Int, _ lesson: LearnLesson) -> some View {
        let isOpen = expanded == lesson.id
        let isDone = done.contains(lesson.id)
        return VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.easeOut(duration: 0.15)) { expanded = isOpen ? nil : lesson.id } } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8).fill(isDone ? Butter.sage.opacity(0.35) : Butter.coral.opacity(0.14))
                        Image(systemName: isDone ? "checkmark" : lesson.symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(isDone ? Butter.cocoa : Butter.coral)
                    }.frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(number). \(lesson.title)").font(.system(size: 14, weight: .semibold)).foregroundStyle(Butter.cocoa)
                        Text(lesson.summary).font(.system(size: 12)).foregroundStyle(Butter.cocoa.opacity(0.6))
                    }
                    Spacer()
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Butter.cocoa.opacity(0.4))
                }
            }.buttonStyle(.plain)
            if isOpen {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(lesson.steps.enumerated()), id: \.offset) { at, step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(at + 1)").font(.system(size: 11, weight: .semibold)).foregroundStyle(Butter.coral).frame(width: 16)
                            Text(step).font(.system(size: 13)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack(spacing: 8) {
                        if let target = lesson.target {
                            Button(lesson.targetTitle) { open(target) }.buttonStyle(.borderedProminent).tint(Butter.coral).controlSize(.small)
                        }
                        Button(isDone ? "Mark as not done" : "Mark as done") { toggle(lesson.id) }.controlSize(.small)
                    }.padding(.top, 4)
                }
                .padding(.leading, 46)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 10).fill(Butter.surface.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
    }

    private func toggle(_ id: String) {
        if done.contains(id) { done.remove(id) } else { done.insert(id) }
        UserDefaults.standard.set(Array(done), forKey: "keydoLearnDone")
    }
}
