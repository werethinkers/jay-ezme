// KeyDo and WhatsApp: saved chats and groups with a short code (wa-Jay), a small box and a voice command in the Prompt
// Builder that copy the message, open WhatsApp on that chat and put the text in the message box, ready to send.
import SwiftUI
import AppKit

struct WAContact: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    /// The short word after wa-, such as "jay" for wa-Jay.
    var code: String
    var name: String = ""
    /// Phone number with country code, digits only (919993055511).
    var number: String = ""
    /// Invite link of a group (https://chat.whatsapp.com/...). Groups cannot be opened by name, only by their invite link.
    var groupLink: String = ""
    var isGroup: Bool { number.isEmpty && !groupLink.isEmpty }
}

enum WhatsAppBook {
    static let key = "keydoWhatsAppContacts"

    static func load() -> [WAContact] {
        guard let data = UserDefaults.standard.data(forKey: key), let list = try? JSONDecoder().decode([WAContact].self, from: data) else { return [] }
        return list
    }

    static func save(_ list: [WAContact]) {
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }

    /// "wa-Jay", "WA Jay", " jay " all become "jay".
    static func normal(_ raw: String) -> String {
        var text = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["whatsapp", "wa-", "wa "] where text.hasPrefix(prefix) { text = String(text.dropFirst(prefix.count)); break }
        return String(text.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    static func find(_ raw: String) -> WAContact? {
        let wanted = normal(raw)
        if wanted.isEmpty { return nil }
        let list = load()
        return list.first { normal($0.code) == wanted } ?? list.first { normal($0.name) == wanted }
    }

    static func digits(_ raw: String) -> String {
        var text = raw.filter { $0.isNumber }
        if text.hasPrefix("00") { text = String(text.dropFirst(2)) }
        return text
    }
}

enum WhatsAppLauncher {
    private static func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? ""
    }

    static var installed: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "net.whatsapp.WhatsApp") != nil }

    /// Copies the message, opens WhatsApp on the chat and puts the text in its message box. Returns a line for the person to read.
    @discardableResult static func open(contact: WAContact?, number: String = "", message: String) -> String {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            let board = NSPasteboard.general
            board.clearContents()
            board.setString(text, forType: .string)
        }
        let phone = WhatsAppBook.digits(contact?.number ?? number)
        var target: URL?
        var textInLink = true
        if !phone.isEmpty {
            target = URL(string: installed ? "whatsapp://send?phone=\(phone)&text=\(encode(text))" : "https://wa.me/\(phone)?text=\(encode(text))")
        } else if let link = contact?.groupLink, !link.isEmpty {
            textInLink = false
            let code = link.components(separatedBy: "/").last?.components(separatedBy: "?").first ?? ""
            if installed, !code.isEmpty { target = URL(string: "whatsapp://chat?code=\(code)") } else { target = URL(string: link) }
        } else {
            target = URL(string: installed ? "whatsapp://send?text=\(encode(text))" : "https://api.whatsapp.com/send?text=\(encode(text))")
        }
        guard let url = target else { return "That WhatsApp chat could not be opened. Check its number or group link." }
        NSWorkspace.shared.open(url)
        let who = contact.map { $0.name.isEmpty ? "wa-" + $0.code : $0.name } ?? (phone.isEmpty ? "WhatsApp" : "+" + phone)
        if text.isEmpty { return "Opened \(who) in WhatsApp." }
        if !textInLink { return "Message copied. Opened \(who): press \u{2318}V in the chat, then Send." }
        return "Message copied and placed in the \(who) chat. Press Send in WhatsApp."
    }
}

enum WhatsAppCommand {
    /// Finds "send to whatsapp jay", "whatsapp jay", "wa jay", "wa-jay" and "send to jay on whatsapp" in what was said or typed.
    /// Only a saved code counts, so ordinary words are never taken for a command. Returns the saved chat and the rest of the words.
    static func parse(_ raw: String) -> (contact: WAContact, rest: String)? {
        let list = WhatsAppBook.load()
        if list.isEmpty { return nil }
        let patterns = [
            "\\b(?:send (?:this |it )?to |share (?:this )?with |message |text )?(?:whats ?app|what'?s ?app|wa)[ -]+(?:to |chat |group )?([a-z0-9]+)",
            "\\b(?:send (?:this |it )?to |share (?:this )?with )([a-z0-9]+) (?:on|in|via) (?:whats ?app|what'?s ?app)"
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let ns = raw as NSString
            for match in regex.matches(in: raw, options: [], range: NSRange(location: 0, length: ns.length)) where match.numberOfRanges > 1 {
                let word = ns.substring(with: match.range(at: 1))
                if let contact = WhatsAppBook.find(word) {
                    let rest = (ns.replacingCharacters(in: match.range, with: "") as String).trimmingCharacters(in: CharacterSet(charactersIn: " ,.").union(.whitespacesAndNewlines))
                    return (contact, rest)
                }
            }
        }
        return nil
    }
}

// MARK: - Small box in the Prompt Builder

struct WhatsAppSendBox: View {
    /// The message to send: the prompt as it stands.
    var message: () -> String
    var onNotice: (String) -> Void
    @State private var command = ""
    @State private var contacts = WhatsAppBook.load()
    @State private var managing = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "message.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(red: 0.14, green: 0.7, blue: 0.4)).help("WhatsApp")
            TextField("wa-Jay", text: $command).textFieldStyle(.plain).font(.system(size: 14)).foregroundStyle(Butter.cocoa)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.2), lineWidth: 1))
                .frame(maxWidth: 180)
                .onSubmit { send() }
                .help("Type wa- and a saved code, for example wa-Jay, and press Return. The message is copied and WhatsApp opens on that chat.")
            Menu {
                if contacts.isEmpty { Text("No saved chats yet") }
                ForEach(contacts) { contact in
                    Button { command = "wa-" + contact.code; send() } label: { Label((contact.name.isEmpty ? contact.code : contact.name) + "  (wa-\(contact.code))", systemImage: contact.isGroup ? "person.3.fill" : "person.fill") }
                }
            } label: { Image(systemName: "chevron.down.circle").font(.system(size: 15)).foregroundStyle(Butter.coral) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Saved WhatsApp chats and groups")
            Button { send() } label: {
                Image(systemName: "paperplane.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 0.1, green: 0.08, blue: 0.07))
                    .frame(width: 30, height: 28).background(Circle().fill(Color(red: 0.14, green: 0.7, blue: 0.4)))
            }.buttonStyle(.plain).help("Copy the message and open WhatsApp on this chat. With no code, WhatsApp opens and you choose the chat.")
            Button { managing = true } label: { Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 15)).foregroundStyle(Butter.coral) }
                .buttonStyle(.plain).help("Save a person or a group with a short code")
            Spacer(minLength: 0)
        }
        .sheet(isPresented: $managing, onDismiss: { contacts = WhatsAppBook.load() }) { WhatsAppManagerSheet(done: { managing = false }) }
        .onAppear { contacts = WhatsAppBook.load() }
    }

    private func send() {
        let typed = command.trimmingCharacters(in: .whitespaces)
        let text = message()
        if typed.isEmpty { onNotice(WhatsAppLauncher.open(contact: nil, message: text)); return }
        if let contact = WhatsAppBook.find(typed) { onNotice(WhatsAppLauncher.open(contact: contact, message: text)); return }
        let number = WhatsAppBook.digits(typed)
        if number.count >= 8 { onNotice(WhatsAppLauncher.open(contact: nil, number: number, message: text)); return }
        onNotice("No saved WhatsApp chat called \u{201C}\(typed)\u{201D}. Press the person-plus icon to save it with a code.")
    }
}

struct WhatsAppManagerSheet: View {
    var done: () -> Void
    @State private var list = WhatsAppBook.load()
    @State private var code = ""
    @State private var name = ""
    @State private var number = ""
    @State private var link = ""
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("WhatsApp chats and groups", systemImage: "message.fill").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                Spacer()
                Button("Done") { done() }.buttonStyle(.borderedProminent).tint(Butter.coral)
            }
            Text("Give each person or group a short code. Then type wa-code in the Prompt Builder, or say \u{201C}send to WhatsApp\u{201D} and the code.")
                .font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
            ScrollView {
                VStack(spacing: 6) {
                    if list.isEmpty { Text("Nothing saved yet.").font(KeyDoType.body).foregroundStyle(Butter.inkMuted).padding(.vertical, 12) }
                    ForEach(list) { contact in
                        HStack(spacing: 10) {
                            Image(systemName: contact.isGroup ? "person.3.fill" : "person.fill").foregroundStyle(Color(red: 0.14, green: 0.7, blue: 0.4)).frame(width: 22)
                            Text("wa-" + contact.code).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                            Text(contact.name).font(KeyDoType.body).foregroundStyle(Butter.inkMuted)
                            Spacer()
                            Text(contact.isGroup ? "Group link" : "+" + contact.number).font(KeyDoType.small).foregroundStyle(Butter.inkMuted).lineLimit(1)
                            Button { list.removeAll { $0.id == contact.id }; WhatsAppBook.save(list) } label: { Image(systemName: "trash") }
                                .buttonStyle(.plain).foregroundStyle(Butter.inkMuted).help("Remove")
                        }
                        .padding(10).background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .frame(minHeight: 120, maxHeight: 260)
            Divider()
            Text("Add a person or a group").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            HStack(spacing: 8) {
                field("Code, e.g. Jay", $code, 120)
                field("Name (optional)", $name, 160)
                field("Number with country code, +919993055511", $number, 260)
            }
            HStack(spacing: 8) {
                field("Or a group invite link, https://chat.whatsapp.com/\u{2026}", $link, 420)
                Button { add() } label: { Label("Save", systemImage: "plus") }.buttonStyle(.borderedProminent).tint(Butter.coral)
                    .disabled(WhatsAppBook.normal(code).isEmpty || (WhatsAppBook.digits(number).count < 8 && link.trimmingCharacters(in: .whitespaces).isEmpty))
            }
            if !message.isEmpty { Text(message).font(KeyDoType.small).foregroundStyle(Butter.coral) }
            Text("A person opens their own chat with the message already written. A group can only be opened from its invite link (in WhatsApp: group info, Invite via link), and its message is copied for you to paste.")
                .font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
        }
        .padding(20).frame(width: 720).background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
    }

    private func field(_ placeholder: String, _ value: Binding<String>, _ width: CGFloat) -> some View {
        TextField(placeholder, text: value).textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.2), lineWidth: 1))
            .frame(width: width)
    }

    private func add() {
        let shortCode = WhatsAppBook.normal(code)
        if shortCode.isEmpty { return }
        if list.contains(where: { WhatsAppBook.normal($0.code) == shortCode }) { message = "A chat with the code \(shortCode) is already saved."; return }
        let contact = WAContact(code: shortCode, name: name.trimmingCharacters(in: .whitespaces), number: WhatsAppBook.digits(number), groupLink: link.trimmingCharacters(in: .whitespaces))
        list.append(contact)
        WhatsAppBook.save(list)
        code = ""; name = ""; number = ""; link = ""; message = "Saved. Type wa-\(shortCode) to use it."
    }
}
