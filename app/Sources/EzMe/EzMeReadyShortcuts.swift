// EzMeReadyShortcuts.swift
// Ready shortcuts, sorted by what they are for. One press adds one, and it can be changed like any other shortcut.
// Words in [square brackets] are the parts to fill in. Written for any country.
import SwiftUI

struct KDReadyShortcut: Identifiable {
    var id: String { key }
    let key: String
    let name: String
    let text: String
}

enum KDReady {
    struct Shelf: Identifiable {
        var id: String { title }
        let title: String
        let symbol: String
        let items: [KDReadyShortcut]
    }

    static let shelves: [Shelf] = [
        Shelf(title: "Replies", symbol: "arrowshape.turn.up.left", items: [
            KDReadyShortcut(key: "gotit", name: "Got it", text: "Got it, thank you. I will look at this and come back to you by [day]."),
            KDReadyShortcut(key: "onit", name: "Working on it", text: "I am on it. You will have it by [time]."),
            KDReadyShortcut(key: "late", name: "Sorry for the late reply", text: "Sorry for the slow reply. I have read everything now, and here is where we are: [answer]."),
            KDReadyShortcut(key: "needmore", name: "I need more detail", text: "Thanks for this. Before I start, could you tell me:\n1. [question]\n2. [question]"),
            KDReadyShortcut(key: "nothanks", name: "A kind no", text: "Thank you for thinking of me. I cannot take this on right now, so I would rather say no than do it badly. [Name] may be able to help."),
            KDReadyShortcut(key: "yesplease", name: "Yes, let us do it", text: "Yes, that works for me. Please go ahead, and send me [document] when it is ready."),
            KDReadyShortcut(key: "holdon", name: "Waiting for someone", text: "I am waiting to hear back from [name]. I will write to you the moment I know, and by [day] at the latest."),
            KDReadyShortcut(key: "wrongone", name: "Wrong person", text: "I am not the right person for this, but [name] is. I have copied them in."),
            KDReadyShortcut(key: "running", name: "Running late", text: "I am running [number] minutes late. Sorry. Please start without me."),
        ]),
        Shelf(title: "Meetings", symbol: "calendar", items: [
            KDReadyShortcut(key: "meet", name: "Ask for a meeting", text: "Do you have 20 minutes this week to talk about [topic]? I am free on [day] at [time] or [day] at [time]."),
            KDReadyShortcut(key: "moveit", name: "Move a meeting", text: "Something has come up and I cannot make [day]. Would [day] at [time] work instead? Sorry for the change."),
            KDReadyShortcut(key: "recap", name: "After a meeting", text: "Thanks for your time today. What we agreed:\n- [decision]\n- [name] will [task] by [day]\n- We speak again on [day]"),
            KDReadyShortcut(key: "noshow", name: "They did not come", text: "I was on the call at [time] and think we missed each other. Shall we try [day] at [time]?"),
            KDReadyShortcut(key: "oneone", name: "One to one", text: "What went well:\nWhat is stuck:\nWhat I need from you:\nOne thing for next week:"),
            KDReadyShortcut(key: "callnotes", name: "Call notes", text: "{=TODAY()} call with [name]\nThey want: \nThey worry about: \nPrice said: \nNext step: "),
        ]),
        Shelf(title: "Selling", symbol: "bag", items: [
            KDReadyShortcut(key: "hello", name: "First message", text: "Hi [name], I saw that you [what you noticed]. We help [who] to [result]. Would it be useful if I sent you two examples?"),
            KDReadyShortcut(key: "nudge", name: "A gentle nudge", text: "Hi [name], just bringing this back to the top of your inbox. Is this still something you want to do this month?"),
            KDReadyShortcut(key: "lastnote", name: "Last message", text: "Hi [name], I have not heard back, so I will stop writing. If the timing gets better, just reply here and we will pick it up."),
            KDReadyShortcut(key: "priceis", name: "Send the price", text: "The price for [work] is [amount]. That covers [what is included]. It takes [number] days from the day you say yes."),
            KDReadyShortcut(key: "toomuch", name: "They say it costs too much", text: "I understand. We can bring it down to [amount] by leaving out [part]. Or we keep everything and split the payment in two. Which suits you better?"),
            KDReadyShortcut(key: "won", name: "They said yes", text: "Great news, thank you. Here is what happens next:\n1. I send the invoice today.\n2. We start on [day].\n3. You see the first version on [day]."),
            KDReadyShortcut(key: "askreview", name: "Ask for a review", text: "I am glad you like it. Would you write two lines about it here? [link] It helps a small business more than you would think."),
        ]),
        Shelf(title: "Money", symbol: "creditcard", items: [
            KDReadyShortcut(key: "duesoon", name: "Payment is due soon", text: "Hi [name], a quick note that invoice [number] for [amount] is due on [date]. Nothing to do if it is already on its way."),
            KDReadyShortcut(key: "overdue", name: "Payment is late", text: "Hi [name], invoice [number] for [amount] was due on [date] and has not reached us yet. Could you tell me when to expect it?"),
            KDReadyShortcut(key: "overduetwo", name: "Payment is very late", text: "Hi [name], invoice [number] is now [number] days late. Please pay it by [date]. If something is wrong with it, tell me today and we will sort it out."),
            KDReadyShortcut(key: "paid", name: "Payment received", text: "Your payment of [amount] arrived today. Thank you. The receipt is attached."),
            KDReadyShortcut(key: "paydetails", name: "How to pay me", text: "Account name: [name]\nBank: [bank]\nAccount number: [number]\nReference: [invoice number]"),
            KDReadyShortcut(key: "splitit", name: "Split a bill", text: "It came to [amount] in all, so [amount] each. You can send it to [how to pay]. No hurry."),
        ]),
        Shelf(title: "Customers", symbol: "person.2", items: [
            KDReadyShortcut(key: "looking", name: "We are looking into it", text: "Thank you for telling us. I am looking into it now and will write again by [time] with an answer."),
            KDReadyShortcut(key: "sentit", name: "Your order is on its way", text: "Good news: your order [number] left today. It should reach you by [date]. You can follow it here: [link]"),
            KDReadyShortcut(key: "delay", name: "Your order is late", text: "Your order [number] is running late and I am sorry. The new date is [date]. If that does not work for you, I can refund it today."),
            KDReadyShortcut(key: "replaceit", name: "Send a new one", text: "That should not have happened. A new one goes out today and you can keep the old one. Sorry for the trouble."),
            KDReadyShortcut(key: "norefund", name: "Refund is not possible", text: "I looked at your order again. It is past the [number] days in our return rules, so I cannot refund it. What I can do is [offer]."),
            KDReadyShortcut(key: "hours", name: "Opening hours", text: "We are open Monday to Friday, [time] to [time]. Messages sent at other times are answered the next working day."),
            KDReadyShortcut(key: "fixedit", name: "It is fixed", text: "This is fixed now. Please try again and tell me if anything still looks wrong."),
        ]),
        Shelf(title: "Everyday", symbol: "house", items: [
            KDReadyShortcut(key: "homeaddr", name: "My address", text: "[Your name]\n[Street and number]\n[City, postcode]\n[Country]\nRing the [bell or floor]."),
            KDReadyShortcut(key: "findme", name: "How to find us", text: "We are at [address]. Come in by [entrance], [floor] floor. Parking is on [street]. Call [number] if you get lost."),
            KDReadyShortcut(key: "wifi", name: "Guest Wi-Fi", text: "Wi-Fi: [network]\nPassword: [password]"),
            KDReadyShortcut(key: "shopping", name: "Shopping list", text: "• Milk\n• Bread\n• Eggs\n• Fruit\n• [something nice]"),
            KDReadyShortcut(key: "packing", name: "Packing list", text: "• Passport and tickets\n• Charger and adapter\n• Medicines\n• One warm layer\n• Copies of the bookings"),
            KDReadyShortcut(key: "rsvpyes", name: "Yes, we are coming", text: "We would love to come. There will be [number] of us. What can we bring?"),
            KDReadyShortcut(key: "rsvpno", name: "Sorry, we cannot come", text: "Thank you for asking us. We cannot make it that day, but we will be thinking of you. Send photos."),
            KDReadyShortcut(key: "landlord", name: "Something needs fixing", text: "Hi [name], the [thing] at [address] stopped working on [date]. Could someone come and look at it this week? I am home on [days]."),
        ]),
        Shelf(title: "Posts", symbol: "megaphone", items: [
            KDReadyShortcut(key: "newpost", name: "Something new is here", text: "It is here: [product].\nWe made it because [reason].\nYou can get it from [day] at [link]."),
            KDReadyShortcut(key: "behind", name: "Behind the scenes", text: "What you see: [the finished thing].\nWhat you do not see: [number] tries, [number] coffees and one very bad idea."),
            KDReadyShortcut(key: "askthem", name: "Ask your followers", text: "Quick question for you: [option A] or [option B]? Tell me why."),
            KDReadyShortcut(key: "jobpost", name: "We are hiring", text: "We are looking for a [role].\nWhere: [place]\nPay: [range]\nYou will: [three things]\nSend a short note to [email]. No cover letter needed."),
            KDReadyShortcut(key: "thankspost", name: "Thank your followers", text: "[Number] of you are here now. Thank you for every message, order and kind word."),
            KDReadyShortcut(key: "soldout", name: "Sold out", text: "All gone. Thank you. The next batch comes on [date]. Write \"me\" below and I will tell you first."),
        ]),
        Shelf(title: "AI prompts", symbol: "sparkle", items: [
            KDReadyShortcut(key: "aishort", name: "Make it shorter", text: "Make this half as long. Keep every fact, name and number. Use plain words.\n\n{{clipboard}}"),
            KDReadyShortcut(key: "aifix", name: "Fix my English", text: "Correct the spelling and grammar. Keep my words and my tone. List what you changed at the end.\n\n{{clipboard}}"),
            KDReadyShortcut(key: "aiplain", name: "Explain it simply", text: "Explain this to someone who has never heard of it. Use one everyday example. No jargon.\n\n{{clipboard}}"),
            KDReadyShortcut(key: "aisum", name: "Main points", text: "Give me the five points that matter in this, then the one thing I should do about it.\n\n{{clipboard}}"),
            KDReadyShortcut(key: "aicheck", name: "Find the holes", text: "Read this as a careful critic. What is unclear, missing or likely to be wrong? Be direct.\n\n{{clipboard}}"),
            KDReadyShortcut(key: "aiplan", name: "Plan my week", text: "Here is what I have to do: [list]. Make a plan for this week with the hard things in the morning. Leave Friday afternoon free."),
            KDReadyShortcut(key: "aiideas", name: "Ten ideas", text: "Give me ten ideas for [topic]. Make the first five safe and the last five strange. One line each."),
            KDReadyShortcut(key: "aitable", name: "Turn it into a table", text: "Turn this into a clean table. Choose the columns yourself. Mark anything you are unsure about.\n\n{{clipboard}}"),
        ]),
        Shelf(title: "Study", symbol: "book", items: [
            KDReadyShortcut(key: "studynote", name: "Lecture notes", text: "{=TODAY()} [subject]\nThe big idea:\nThree things to remember:\n1. \n2. \n3. \nI did not understand:"),
            KDReadyShortcut(key: "askprof", name: "Write to a teacher", text: "Dear [name],\nI am in your [class]. I have a question about [topic]: [question].\nI have already read [what you tried]. Could you point me to the right place?\nThank you,\n[Your name]"),
            KDReadyShortcut(key: "extratime", name: "Ask for more time", text: "Dear [name],\nI am writing about the [work] due on [date]. Because of [reason] I will not finish it well in time. Could I hand it in on [date]?\nThank you,\n[Your name]"),
            KDReadyShortcut(key: "groupwork", name: "Split group work", text: "Who does what:\n- [name]: [part], by [day]\n- [name]: [part], by [day]\nWe put it together on [day]."),
            KDReadyShortcut(key: "cite", name: "Source line", text: "[Author] ([year]). [Title]. [Publisher]. [link]. Read on {=TODAY()}."),
        ]),
    ]
    static let count = shelves.reduce(0) { $0 + $1.items.count }
}

@MainActor struct KDReadyView: View {
    @ObservedObject var db: DB
    /// Opens the editor with a shortcut that was just added.
    var edit: (Clip) -> Void
    @State private var chosen = KDReady.shelves[0].title
    @State private var words = ""
    @State private var have = Set<String>()

    private var query: String { words.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private var shown: [(shelf: String, item: KDReadyShortcut)] {
        if query.isEmpty { return (KDReady.shelves.first { $0.title == chosen } ?? KDReady.shelves[0]).items.map { (shelf: chosen, item: $0) } }
        return KDReady.shelves.flatMap { shelf in shelf.items.filter { item in (item.name + " " + item.key + " " + item.text).lowercased().contains(query) }.map { (shelf: shelf.title, item: $0) } }
    }

    var body: some View {
        let items = shown
        let missing = items.filter { !have.contains($0.item.key) }
        KDTwoSides(title: "Ready shortcuts", side: 220) {
            TextField("Find one", text: $words).textFieldStyle(.kdField).frame(width: 240)
        } list: {
            VStack(spacing: 6) {
                ForEach(KDReady.shelves) { shelf in
                    KDListRow(title: shelf.title, line: "", symbol: shelf.symbol, active: query.isEmpty && chosen == shelf.title, trailing: "\(shelf.items.count)") { chosen = shelf.title; words = "" }
                }
                Spacer()
            }
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(query.isEmpty ? chosen : (items.isEmpty ? "Nothing with those words" : "Found")).font(ZervaFonts.text(24, .bold)).tracking(-0.6).foregroundStyle(Butter.cocoa)
                        Spacer()
                        if missing.count > 1 { Button("Add all \(missing.count)") { add(missing) }.buttonStyle(.kdBordered) }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                        ForEach(items, id: \.item.id) { entry in
                            KDReadyTile(item: entry.item, added: have.contains(entry.item.key)) { add([entry]) } change: {
                                if let clip = db.clips.first(where: { $0.key.lowercased() == "/" + entry.item.key }) { edit(clip) }
                            }
                        }
                    }
                }
                .padding(22)
            }
        }
        .onAppear(perform: look)
        .onChange(of: db.clips.count) { _, _ in look() }
    }

    private func look() {
        let keys = Set(db.clips.map { $0.key.lowercased() })
        have = Set(KDReady.shelves.flatMap { $0.items }.map { $0.key }.filter { keys.contains("/" + $0) })
    }

    /// All at once, so a whole group is saved one time.
    private func add(_ list: [(shelf: String, item: KDReadyShortcut)]) {
        let new = list.filter { !have.contains($0.item.key) }
        guard !new.isEmpty else { return }
        for shelf in Set(new.map { $0.shelf }) where !db.collections.contains(where: { $0.caseInsensitiveCompare(shelf) == .orderedSame }) { db.collections.append(shelf) }
        have.formUnion(new.map { $0.item.key })
        db.clips.insert(contentsOf: new.map { Clip(key: "/" + $0.item.key, name: $0.item.name, text: $0.item.text, group: $0.shelf) }, at: 0)
    }
}

private struct KDReadyTile: View {
    var item: KDReadyShortcut
    var added: Bool
    var add: () -> Void
    var change: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(item.name).font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer(minLength: 6)
                Text("\\" + item.key).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(Butter.burnt).lineLimit(1)
            }
            Text(item.text).font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa.opacity(0.82)).lineLimit(5).lineSpacing(2).frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
            HStack {
                Spacer()
                if added { Button("Change it", action: change).buttonStyle(.kdBordered) } else { Button("Add", action: add).buttonStyle(.kdProminent) }
            }
        }
        .padding(16)
        .background(Butter.butter, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(hovering ? Butter.cocoa.opacity(0.45) : Color.clear, lineWidth: 1))
        .onHover { hovering = $0 }
    }
}
