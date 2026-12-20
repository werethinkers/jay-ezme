// Daily Brief: reads your mail, phone calls, WhatsApp calls and WhatsApp groups on this Mac, picks what looks important
// today with plain rules (no AI, nothing uploaded) and offers a shortcut, a task or a quick open for each.
import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct BriefItem: Identifiable {
    let id: String
    let source: String
    let icon: String
    let tint: Color
    let title: String
    let detail: String
    let date: Date
    var score: Int
    var reasons: [String]
    let shortcutTitle: String
    let shortcutText: String
    let taskTitle: String
    let group: WAGroupInfo?
    let open: () -> Void
}

@MainActor final class DailyBriefModel: ObservableObject {
    @Published var mail = SourceResult<BriefMail>()
    @Published var phone = SourceResult<BriefCall>()
    @Published var waCalls = SourceResult<BriefCall>()
    @Published var groups = SourceResult<WAGroupInfo>()
    @Published var items = [BriefItem]()
    @Published var loading = false
    @Published var loaded = false

    var needsAccess: Bool { mail.needsAccess || phone.needsAccess || waCalls.needsAccess || groups.needsAccess }

    func refresh() {
        if loading { return }
        loading = true
        Task {
            async let mailResult = Task.detached(priority: .utility) { MacMail.recent() }.value
            async let phoneResult = Task.detached(priority: .utility) { MacCalls.recent() }.value
            async let waResult = Task.detached(priority: .utility) { WhatsAppLocal.calls() }.value
            async let groupResult = Task.detached(priority: .utility) { WhatsAppLocal.groups() }.value
            let (m, p, w, g) = await (mailResult, phoneResult, waResult, groupResult)
            mail = m; phone = p; waCalls = w; groups = g
            items = Self.score(mail: m.items, phone: p.items, waCalls: w.items, groups: g.items)
            loading = false
            loaded = true
        }
    }

    private static let urgent = ["urgent", "asap", "invoice", "payment", "due", "overdue", "deadline", "contract", "agreement", "meeting", "tomorrow", "today", "confirm", "action required", "reminder", "renewal", "approve", "proposal", "quotation", "po ", "order", "receipt", "interview", "follow up", "follow-up"]
    private static let noise = ["noreply", "no-reply", "donotreply", "newsletter", "promo", "offers", "deals", "unsubscribe", "marketing", "notification", "alerts@", "digest", "% off", "sale"]

    static func score(mail: [BriefMail], phone: [BriefCall], waCalls: [BriefCall], groups: [WAGroupInfo]) -> [BriefItem] {
        var result = [BriefItem]()
        let linkedIn = LinkedInBook.shared
        var senderCounts = [String: Int]()
        for message in mail { senderCounts[message.address.lowercased(), default: 0] += 1 }

        for message in mail {
            var points = 0
            var reasons = [String]()
            let subject = message.subject.lowercased(), sender = (message.address + " " + message.sender).lowercased()
            if noise.contains(where: { sender.contains($0) || subject.contains($0) }) { continue }
            if message.unread { points += 3; reasons.append("Unread") }
            if message.flagged { points += 2; reasons.append("Flagged") }
            if let word = urgent.first(where: { subject.contains($0) }) { points += 3; reasons.append("Mentions \u{201C}\(word.trimmingCharacters(in: .whitespaces))\u{201D}") }
            if (senderCounts[message.address.lowercased()] ?? 0) >= 3 { points += 2; reasons.append("Writes to you often") }
            if let person = linkedIn.find(name: message.sender) { points += 2; reasons.append("On LinkedIn: " + [person.position, person.company].filter { !$0.isEmpty }.joined(separator: " at ")) }
            if points < 4 { continue }
            let name = message.sender
            result.append(BriefItem(id: "mail" + message.id, source: "Mail", icon: "envelope.fill", tint: Color(wishHex: "#E8832A"), title: message.subject.isEmpty ? "(no subject)" : message.subject,
                                    detail: name, date: message.date, score: points, reasons: reasons, shortcutTitle: "Mail " + name, shortcutText: message.address, taskTitle: "Reply to " + name + ": " + String(message.subject.prefix(40)),
                                    group: nil, open: { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mail.app")) }))
        }

        var missedCount = [String: Int]()
        for call in phone + waCalls where call.missed { missedCount[call.number.isEmpty ? call.name : call.number, default: 0] += 1 }
        for call in phone + waCalls where call.missed && call.date > Date().addingTimeInterval(-3 * 86400) {
            let key = call.number.isEmpty ? call.name : call.number
            var points = 4
            var reasons = ["Missed \(call.source) call"]
            if (missedCount[key] ?? 0) >= 2 { points += 2; reasons.append("Called \(missedCount[key] ?? 0) times") }
            if call.date > Date().addingTimeInterval(-86400) { points += 1; reasons.append("In the last day") }
            let label = call.name.isEmpty ? (call.number.isEmpty ? "Unknown" : "+" + call.number.trimmingCharacters(in: CharacterSet(charactersIn: "+"))) : call.name
            let number = call.number
            result.append(BriefItem(id: "call" + call.id, source: call.source == "Phone" ? "Call" : "WhatsApp call", icon: call.source == "Phone" ? "phone.arrow.down.left" : "phone.bubble.fill", tint: Color(wishHex: "#2FA866"),
                                    title: "Missed call from " + label, detail: call.source, date: call.date, score: points, reasons: reasons, shortcutTitle: "Call " + label, shortcutText: number,
                                    taskTitle: "Call back " + label, group: nil, open: {
                if call.source == "WhatsApp" { WhatsAppLauncher.open(contact: nil, number: number, message: "") }
                else if let url = URL(string: "tel:" + number.filter { $0.isNumber || $0 == "+" }) { NSWorkspace.shared.open(url) }
            }))
        }

        for group in groups where group.unread > 0 || (group.lastActive ?? .distantPast) > Date().addingTimeInterval(-86400) {
            var points = min(group.unread, 5)
            var reasons = [String]()
            if group.unread > 0 { reasons.append("\(group.unread) unread") }
            if (group.lastActive ?? .distantPast) > Date().addingTimeInterval(-86400) { points += 1; reasons.append("Active in the last day") }
            if points < 3 { continue }
            result.append(BriefItem(id: "group" + group.jid, source: "WhatsApp", icon: "person.3.fill", tint: Color(wishHex: "#14B8A6"), title: group.name, detail: "\(group.members.count) members",
                                    date: group.lastActive ?? Date(), score: points, reasons: reasons, shortcutTitle: group.name, shortcutText: "", taskTitle: "Catch up on " + group.name, group: group,
                                    open: { WhatsAppLauncher.open(contact: nil, message: "") }))
        }
        return Array(result.sorted { $0.score != $1.score ? $0.score > $1.score : $0.date > $1.date }.prefix(15))
    }
}

struct DailyBriefView: View {
    @StateObject private var model = DailyBriefModel()
    @ObservedObject private var linkedIn = LinkedInBook.shared
    @State private var message = ""
    @State private var openGroup: String?
    @State private var groupQuery = ""
    @State private var siteField = ""
    @State private var site: WebDetails?
    @State private var reading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                sources
                if !message.isEmpty { Label(message, systemImage: "info.circle").font(KeyDoType.small).foregroundStyle(Butter.coral) }
                ActionWordsCard(items: model.items)
                important
                groupsSection
                knowMore
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(Butter.cream)
        .onAppear { if !model.loaded { model.refresh() } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "sun.max.fill").font(.system(size: 22)).foregroundStyle(Butter.coral)
            VStack(alignment: .leading, spacing: 2) {
                Text("Daily Brief").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                Text(Date().formatted(date: .complete, time: .omitted) + ". Worked out on this Mac. Nothing is uploaded.").font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
            }
            Spacer()
            if model.needsAccess {
                Button { FullDiskAccess.openSettings() } label: { Image(systemName: "lock.open.fill") }.buttonStyle(.kdBordered).help("Allow KeyDo to read Mail, calls and WhatsApp: System Settings, Privacy & Security, Full Disk Access, switch KeyDo on, then press refresh")
            }
            Button { model.refresh() } label: { if model.loading { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") } }
                .buttonStyle(.kdBordered).help("Read again")
        }
    }

    private func chip(_ icon: String, _ tint: Color, _ text: String, _ note: String, _ ok: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
            Text(text).font(KeyDoType.small)
            Image(systemName: ok ? "checkmark.circle.fill" : "lock.fill").font(.system(size: 11)).foregroundStyle(ok ? Color(wishHex: "#2FA866") : Butter.coral)
        }
        .foregroundStyle(Butter.cocoa).padding(.horizontal, 10).padding(.vertical, 6)
        .background(Capsule().fill(tint.opacity(0.25))).overlay(Capsule().strokeBorder(tint.opacity(0.6), lineWidth: 1))
        .help(note.isEmpty ? "Read from this Mac" : note)
    }

    private var sources: some View {
        HStack(spacing: 8) {
            chip("envelope.fill", Color(wishHex: "#E8832A"), "\(model.mail.items.filter { $0.unread }.count) unread", model.mail.note, model.mail.note.isEmpty || !model.mail.items.isEmpty)
            chip("phone.fill", Color(wishHex: "#2FA866"), "\(model.phone.items.filter { $0.missed }.count) missed", model.phone.note, !model.phone.needsAccess)
            chip("phone.bubble.fill", Color(wishHex: "#14B8A6"), "\(model.waCalls.items.filter { $0.missed }.count) WhatsApp missed", model.waCalls.note, !model.waCalls.needsAccess)
            chip("person.3.fill", Color(wishHex: "#3B9BFF"), "\(model.groups.items.count) groups", model.groups.note, !model.groups.needsAccess)
            Spacer()
        }
    }

    private var important: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Important today", systemImage: "star.fill").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            if model.items.isEmpty {
                Text(model.loading ? "Reading\u{2026}" : (model.needsAccess ? "Allow access (the lock button) so KeyDo can read your mail, calls and WhatsApp." : "Nothing urgent found. Good."))
                    .font(KeyDoType.body).foregroundStyle(Butter.inkMuted)
            }
            ForEach(model.items) { item in row(item) }
        }
    }

    private func row(_ item: BriefItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            rowMain(item)
            ActionChips(item: item).padding(.leading, 44)
        }
        .padding(10).background(Butter.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(item.tint.opacity(0.5), lineWidth: 1))
    }

    private func rowMain(_ item: BriefItem) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.cocoa)
                .frame(width: 34, height: 34).background(Circle().fill(item.tint.opacity(0.3))).help(item.source)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa).lineLimit(1)
                Text(item.detail + "  \u{00B7}  " + item.reasons.joined(separator: ", ")).font(KeyDoType.caption).foregroundStyle(Butter.inkMuted).lineLimit(1)
            }
            Spacer(minLength: 8)
            iconButton("bolt.fill", "Make a shortcut for this") { makeShortcut(item) }
            iconButton("checklist", "Add a task") { KeyDoTasks.shared.add(item.taskTitle, kind: .text); message = "Task added: " + item.taskTitle }
            iconButton("arrow.up.right.square", "Open the app") { item.open() }
        }
    }

    private func iconButton(_ symbol: String, _ tip: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 30, height: 28).background(Circle().fill(Butter.honey.opacity(0.7))) }
            .buttonStyle(.kdPress).help(tip)
    }

    private func makeShortcut(_ item: BriefItem) {
        if let group = item.group {
            WhatsAppBook.importGroups([group])
            let code = WhatsAppBook.load().first { $0.groupName == group.name }?.code ?? "group"
            message = "Saved. Type wa-\(code) in the Prompt Builder to send to \(group.name)."
            return
        }
        var entry = ClipboardEntry(text: item.shortcutText)
        entry.title = item.shortcutTitle
        if let key = KeyDoClipboard.shared.addShortcut(entry) { message = "Shortcut \(key) saved." } else { message = "The shortcut could not be saved." }
    }

    private var shownGroups: [WAGroupInfo] {
        let q = groupQuery.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? model.groups.items : model.groups.items.filter { $0.name.lowercased().contains(q) || $0.members.contains { $0.name.lowercased().contains(q) || $0.number.contains(q) } }
    }

    private var groupsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("WhatsApp groups", systemImage: "person.3.fill").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
                Text("\(model.groups.items.count)").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                Spacer()
                Button {
                    let added = WhatsAppBook.importGroups(model.groups.items)
                    message = added == 0 ? "All groups were already saved as wa- chats." : "\(added) groups saved as wa- chats. Use them in the Prompt Builder."
                } label: { Label("Add all as wa- chats", systemImage: "plus.circle.fill") }
                    .buttonStyle(.kdBordered).disabled(model.groups.items.isEmpty).help("Save every group with a short code, so wa-code sends to it")
            }
            if model.groups.items.isEmpty { Text(model.groups.note.isEmpty ? "No groups yet." : model.groups.note).font(KeyDoType.small).foregroundStyle(Butter.inkMuted) }
            else {
                TextField("Search a group or a member", text: $groupQuery).textFieldStyle(.roundedBorder)
                ForEach(shownGroups.prefix(80)) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        Button { openGroup = openGroup == group.id ? nil : group.id } label: {
                            HStack(spacing: 8) {
                                Image(systemName: openGroup == group.id ? "chevron.down" : "chevron.right").font(.system(size: 10)).foregroundStyle(Butter.inkMuted)
                                Text(group.name).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa).lineLimit(1)
                                Spacer()
                                if group.unread > 0 { Text("\(group.unread)").font(KeyDoType.caption).padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Butter.coral.opacity(0.35))).foregroundStyle(Butter.cocoa) }
                                Text("\(group.members.count) members").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                                if let date = group.lastActive { Text(date.formatted(.relative(presentation: .named))).font(KeyDoType.caption).foregroundStyle(Butter.inkMuted) }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.kdPress).help("Show the members")
                        if openGroup == group.id {
                            ForEach(group.members) { member in
                                HStack(spacing: 8) {
                                    Image(systemName: member.isAdmin ? "star.circle.fill" : "person.fill").font(.system(size: 11)).foregroundStyle(member.isAdmin ? Butter.coral : Butter.inkMuted).help(member.isAdmin ? "Admin" : "Member")
                                    Text(member.name.isEmpty ? "(not in your contacts)" : member.name).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                                    Spacer()
                                    Text(member.number.isEmpty ? "" : "+" + member.number).font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
                                }.padding(.leading, 20)
                            }
                        }
                    }
                    .padding(10).background(Butter.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    private var knowMore: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Know more", systemImage: "globe").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            HStack(spacing: 8) {
                TextField("Paste a website link to read it", text: $siteField).textFieldStyle(.roundedBorder).onSubmit { readSite() }
                Button { readSite() } label: { if reading { ProgressView().controlSize(.small) } else { Label("Read", systemImage: "doc.text.magnifyingglass") } }.buttonStyle(.kdBordered).help("Read the page's title, summary and main text")
            }
            if let site {
                VStack(alignment: .leading, spacing: 6) {
                    Text(site.title.isEmpty ? site.url : site.title).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                    if !site.summary.isEmpty { Text(site.summary).font(KeyDoType.small).foregroundStyle(Butter.inkMuted) }
                    if !site.note.isEmpty { Text(site.note).font(KeyDoType.small).foregroundStyle(Butter.coral) }
                    HStack {
                        iconButton("doc.on.doc", "Copy the details") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(site.promptBlock, forType: .string); message = "Details copied." }
                        iconButton("text.bubble", "Send the details to the Prompt Builder") { PromptPrefill.pending = site.promptBlock + "\n\nUsing these details, "; NotificationCenter.default.post(name: .keydoPromptFill, object: nil) }
                    }
                }.padding(10).background(Butter.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            HStack(spacing: 8) {
                Image(systemName: "person.crop.rectangle.fill").foregroundStyle(Color(wishHex: "#3B9BFF"))
                Text(linkedIn.people.isEmpty ? "LinkedIn: not imported" : "LinkedIn: \(linkedIn.people.count) connections" + (linkedIn.mine.headline.isEmpty ? "" : ", you: " + linkedIn.mine.headline))
                    .font(KeyDoType.small).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer()
                Button { importLinkedIn() } label: { Label("Import export file", systemImage: "square.and.arrow.down") }.buttonStyle(.kdBordered)
                    .help("In LinkedIn: Settings, Data privacy, Get a copy of your data. Pick Connections and Profile, then choose Connections.csv or Profile.csv here. KeyDo uses it to recognise people in your mail and links.")
                if !linkedIn.people.isEmpty { iconButton("trash", "Forget the imported LinkedIn data") { linkedIn.forget() } }
            }
            Text("LinkedIn does not allow programs to read its pages, so KeyDo uses your own export. A LinkedIn link in a prompt is matched to your connections.").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
        }
    }

    private func readSite() {
        var link = siteField.trimmingCharacters(in: .whitespacesAndNewlines)
        if link.isEmpty { return }
        if !link.hasPrefix("http") { link = "https://" + link }
        reading = true
        Task { site = await WebContext.fetch(link); reading = false }
    }

    private func importLinkedIn() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = true
        panel.message = "Choose Connections.csv and/or Profile.csv from your LinkedIn export"
        guard panel.runModal() == .OK else { return }
        message = panel.urls.map { linkedIn.importFile($0) }.joined(separator: " ")
    }
}
