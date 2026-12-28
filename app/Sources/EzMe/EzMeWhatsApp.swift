// KeyDo and WhatsApp: saved chats and groups with a short code (wa-Jay), a small box and a voice command in the Prompt
// Builder that copy the message, open WhatsApp on that chat and put the text in the message box, ready to send.
import SwiftUI
import AppKit
import Carbon.HIToolbox
import ApplicationServices

struct WAContact: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    /// The short word after wa-, such as "jay" for wa-Jay.
    var code: String
    var name: String = ""
    /// Phone number with country code, digits only (14155550134).
    var number: String = ""
    /// Invite link of a group (https://chat.whatsapp.com/...). Groups cannot be opened by name, only by their invite link.
    var groupLink: String = ""
    /// The group's name in WhatsApp, found by reading WhatsApp Desktop. Used to open the group by searching for it.
    var groupName: String? = nil
    var memberCount: Int? = nil
    /// When the group last had a message, read from WhatsApp Desktop on the last import.
    var lastActive: Date? = nil
    var isGroup: Bool { number.isEmpty && (!groupLink.isEmpty || !(groupName ?? "").isEmpty) }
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

    /// Adds every group found in WhatsApp Desktop as a saved chat with a short code made from its name. Returns how many were new.
    @discardableResult static func importGroups(_ groups: [WAGroupInfo]) -> Int {
        var list = load()
        var added = 0
        for group in groups {
            if let at = list.firstIndex(where: { $0.groupName == group.name }) { list[at].lastActive = group.lastActive; list[at].memberCount = group.members.count; continue }
            var base = normal(String(group.name.lowercased().filter { $0.isLetter || $0.isNumber }.prefix(14)))
            if base.isEmpty { base = "group" }
            var code = base, serial = 2
            while list.contains(where: { normal($0.code) == code }) { code = base + String(serial); serial += 1 }
            var made = WAContact(code: code, name: group.name, groupName: group.name, memberCount: group.members.count); made.lastActive = group.lastActive; list.append(made)
            added += 1
        }
        save(list)
        return added
    }

    /// Calling codes for the regions people most often set on their Mac. A number typed without its country code gets the
    /// code of the Mac's region, so a US user's 10-digit number goes to +1 and an Indian user's to +91.
    private static let callingCodes: [String: String] = [
        "IN": "91", "US": "1", "CA": "1", "GB": "44", "AU": "61", "NZ": "64", "AE": "971", "SA": "966", "QA": "974", "SG": "65",
        "MY": "60", "DE": "49", "FR": "33", "NL": "31", "ES": "34", "IT": "39", "IE": "353", "ZA": "27", "NG": "234", "KE": "254",
        "BR": "55", "MX": "52", "PK": "92", "BD": "880", "LK": "94", "NP": "977", "PH": "63", "ID": "62", "JP": "81", "KR": "82"
    ]

    static var localCallingCode: String? {
        guard let region = Locale.current.region?.identifier else { return nil }
        return callingCodes[region.uppercased()]
    }

    static func digits(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        var text = raw.filter { $0.isNumber }
        if text.hasPrefix("00") { return String(text.dropFirst(2)) }
        // A number written with + already has its country code.
        if trimmed.hasPrefix("+") { return text }
        // A national number (10 digits, or 11 with a leading 0) gets the Mac's country code. Other lengths are used as typed.
        let code = localCallingCode ?? "91"
        if text.count == 11, text.hasPrefix("0") { text = String(text.dropFirst()) }
        if text.count == 10 { text = code + text }
        return text
    }
}

enum WhatsAppLauncher {
    private static func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? ""
    }

    /// The Mac App Store WhatsApp and the older WhatsApp Desktop from whatsapp.com use different bundle ids.
    static let bundleIDs = ["net.whatsapp.WhatsApp", "desktop.WhatsApp"]

    static var installed: Bool { bundleIDs.contains { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil } }

    static var appURL: URL? { bundleIDs.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first }

    static var running: NSRunningApplication? { bundleIDs.lazy.compactMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first }.first }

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

/// Presses keys in the front app. Only used after checking that WhatsApp is the front app.
@MainActor enum WAKeys {
    static var whatsAppIsFront: Bool { WhatsAppLauncher.bundleIDs.contains(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "") }

    static func press(_ key: Int, command: Bool = false) {
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: UInt16(key), keyDown: down)
            if command { event?.flags = .maskCommand }
            event?.setIntegerValueField(.eventSourceUserData, value: KeyDoCompanion.marker)
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Command-V with a real Command key press around it: WhatsApp Desktop sometimes ignores a V that only carries the flag.
    static func paste() {
        let source = CGEventSource(stateID: .hidSystemState)
        let steps: [(Int, Bool, CGEventFlags)] = [(kVK_Command, true, .maskCommand), (kVK_ANSI_V, true, .maskCommand), (kVK_ANSI_V, false, .maskCommand), (kVK_Command, false, [])]
        for step in steps {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(step.0), keyDown: step.1)
            event?.flags = step.2
            event?.setIntegerValueField(.eventSourceUserData, value: KeyDoCompanion.marker)
            event?.post(tap: .cghidEventTap)
        }
    }

    static func type(_ text: String) {
        let source = CGEventSource(stateID: .hidSystemState)
        for character in text {
            let units = Array(String(character).utf16)
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
                event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                event?.setIntegerValueField(.eventSourceUserData, value: KeyDoCompanion.marker)
                event?.post(tap: .cghidEventTap)
            }
        }
    }
}

extension WhatsAppLauncher {
    /// Opens the chat or group, then pastes the files and the text into it. KeyDo never presses Send: you read it first.
    /// Pasting needs the Accessibility permission KeyDo already uses for shortcuts. If WhatsApp is not in front when a paste is due, nothing is pasted.
    @MainActor static func send(contact: WAContact?, number: String = "", message: String, files: [URL], progress: @escaping (String) -> Void) async {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let phone = WhatsAppBook.digits(contact?.number ?? number)
        let link = contact?.groupLink ?? ""
        let byName = phone.isEmpty && link.isEmpty && !(contact?.groupName ?? "").isEmpty
        // Without the Accessibility permission, or without WhatsApp Desktop, the message goes in the link as before.
        // With both, the chat is opened empty and the text is pasted into its message box, never into the search box.
        let canPaste = installed && AXIsProcessTrusted()
        if files.isEmpty && !byName && !canPaste { progress(open(contact: contact, number: number, message: message)); return }
        let board = NSPasteboard.general
        guard AXIsProcessTrusted() else {
            if !text.isEmpty { board.clearContents(); board.setString(text, forType: .string) }
            progress("KeyDo needs the Accessibility permission to paste into WhatsApp. The text is copied: open the chat and press \u{2318}V. Allow KeyDo in System Settings, Privacy & Security, Accessibility.")
            return
        }
        // 1. Open the chat. With files, the text goes in later as the caption, so it is not put in the link.
        if !phone.isEmpty { _ = open(contact: contact, number: number, message: "") }
        else if !link.isEmpty { _ = open(contact: contact, number: number, message: "") }
        else if let app = running { app.activate(options: []) }
        else if let url = appURL { NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil) }
        else { progress("WhatsApp Desktop was not found on this Mac."); return }
        // Wait until WhatsApp is really in front (it can take a few seconds to open), then a moment for the chat to load.
        for _ in 0..<40 where !WAKeys.whatsAppIsFront { try? await Task.sleep(nanoseconds: 150_000_000) }
        try? await Task.sleep(nanoseconds: 900_000_000)
        guard WAKeys.whatsAppIsFront else { progress("WhatsApp did not come to the front, so nothing was pasted. The message is copied."); if !text.isEmpty { board.clearContents(); board.setString(text, forType: .string) }; return }
        // 2. A group with no invite link: find it by searching for its name.
        if byName, let name = contact?.groupName {
            WAKeys.press(kVK_ANSI_F, command: true)
            try? await Task.sleep(nanoseconds: 600_000_000)
            WAKeys.type(name)
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            WAKeys.press(kVK_DownArrow)
            try? await Task.sleep(nanoseconds: 250_000_000)
            WAKeys.press(kVK_Return)
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard WAKeys.whatsAppIsFront else { progress("WhatsApp lost focus, so nothing was pasted."); return }
        }
        // 3. Put the cursor in the message box (never the search box), then files, then the text.
        let focused = await Task.detached(priority: .userInitiated) { WAAX.focusCompose() }.value
        guard focused, WAKeys.whatsAppIsFront else {
            if !text.isEmpty { board.clearContents(); board.setString(text, forType: .string) }
            progress("KeyDo could not find WhatsApp's message box, so nothing was pasted. The message is copied: click the message box and press \u{2318}V.")
            return
        }
        try? await Task.sleep(nanoseconds: 200_000_000)
        if !files.isEmpty {
            board.clearContents()
            board.writeObjects(files.map { $0 as NSURL })
            WAKeys.paste()
            try? await Task.sleep(nanoseconds: 1_800_000_000)
        }
        if !text.isEmpty {
            guard WAKeys.whatsAppIsFront else { progress("WhatsApp lost focus before the text was pasted. The text is copied."); board.clearContents(); board.setString(text, forType: .string); return }
            board.clearContents()
            board.setString(text, forType: .string)
            try? await Task.sleep(nanoseconds: 120_000_000)
            WAKeys.paste()
        }
        let who = contact.map { $0.name.isEmpty ? "wa-" + $0.code : $0.name } ?? "WhatsApp"
        let what = files.isEmpty ? "the message" : (files.count == 1 ? "1 file" : "\(files.count) files") + (text.isEmpty ? "" : " and the message")
        progress("Pasted \(what) into \(who). Check it is the right chat, then press Send.")
    }
}

/// Finds WhatsApp's message box through the Accessibility tree and puts the cursor in it. The search box is never chosen:
/// a text field called Search is skipped, and of the rest the one lowest on the screen wins (the message box is at the bottom).
enum WAAX {
    nonisolated static func focusCompose() -> Bool {
        guard let app = WhatsAppLauncher.running else { return false }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.4)
        var best: AXUIElement?
        var bestY: CGFloat = -1
        var visited = 0

        func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var out: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &out) == .success ? out : nil
        }
        func text(_ element: AXUIElement, _ name: String) -> String { (value(element, name) as? String) ?? "" }

        func walk(_ element: AXUIElement, _ depth: Int) {
            visited += 1
            if depth > 16 || visited > 4000 { return }
            let role = text(element, kAXRoleAttribute)
            if role == kAXTextAreaRole || role == kAXTextFieldRole {
                let label = (text(element, kAXDescriptionAttribute) + " " + text(element, kAXPlaceholderValueAttribute) + " " + text(element, kAXTitleAttribute)).lowercased()
                if !label.contains("search") {
                    var y: CGFloat = 0
                    if let position = value(element, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID() {
                        var point = CGPoint.zero
                        AXValueGetValue(position as! AXValue, .cgPoint, &point)
                        y = point.y
                    }
                    if y > bestY { bestY = y; best = element }
                }
            }
            if let children = value(element, kAXChildrenAttribute) as? [AXUIElement] { for child in children { walk(child, depth + 1) } }
        }
        walk(root, 0)
        guard let field = best else { return false }
        return AXUIElementSetAttributeValue(field, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success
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
    var files: () -> [URL] = { [] }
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
            } label: { Image(systemName: "chevron.down.circle").font(.system(size: 15)).foregroundStyle(Butter.burnt) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Saved WhatsApp chats and groups")
            Button { send() } label: {
                Image(systemName: "paperplane.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 0.1, green: 0.08, blue: 0.07))
                    .frame(width: 30, height: 28).background(Circle().fill(Color(red: 0.14, green: 0.7, blue: 0.4)))
            }.buttonStyle(.kdPress).help("Copy the message and open WhatsApp on this chat. With no code, WhatsApp opens and you choose the chat.")
            Button { managing = true } label: { Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 15)).foregroundStyle(Butter.burnt) }
                .buttonStyle(.kdPress).help("Save a person or a group with a short code")
            Spacer(minLength: 0)
        }
        .sheet(isPresented: $managing, onDismiss: { contacts = WhatsAppBook.load() }) { WhatsAppManagerSheet(done: { managing = false }) }
        .onAppear { contacts = WhatsAppBook.load() }
    }

    private func send() {
        let typed = command.trimmingCharacters(in: .whitespaces)
        let text = message()
        let attached = files()
        let notice = onNotice
        if typed.isEmpty { Task { await WhatsAppLauncher.send(contact: nil, message: text, files: attached, progress: notice) }; return }
        if let contact = WhatsAppBook.find(typed) { Task { await WhatsAppLauncher.send(contact: contact, message: text, files: attached, progress: notice) }; return }
        let number = WhatsAppBook.digits(typed)
        if number.count >= 5 { Task { await WhatsAppLauncher.send(contact: nil, number: number, message: text, files: attached, progress: notice) }; return }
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
    @State private var needsAccess = false
    @State private var search = ""
    @State private var quiet = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("WhatsApp chats and groups", systemImage: "message.fill").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                Spacer()
                Button("Done") { done() }.buttonStyle(.kdProminent).tint(Butter.coral)
            }
            Text("Give each person or group a short code. Then type wa-code in the Prompt Builder, or say \u{201C}send to WhatsApp\u{201D} and the code.")
                .font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
            cleanupBar
            ScrollView {
                VStack(spacing: 6) {
                    if list.isEmpty { Text("Nothing saved yet.").font(KeyDoType.body).foregroundStyle(Butter.inkMuted).padding(.vertical, 12) }
                    ForEach(shown) { contact in
                        HStack(spacing: 10) {
                            Image(systemName: contact.isGroup ? "person.3.fill" : "person.fill").foregroundStyle(Color(red: 0.14, green: 0.7, blue: 0.4)).frame(width: 22)
                            Text("wa-" + contact.code).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                            Text(contact.name).font(KeyDoType.body).foregroundStyle(Butter.inkMuted)
                            Spacer()
                            Text(contact.isGroup ? (contact.groupLink.isEmpty ? "Group" + (contact.memberCount.map { ", \($0) members" } ?? "") : "Group link") : "+" + contact.number).font(KeyDoType.small).foregroundStyle(Butter.inkMuted).lineLimit(1)
                            Button { list.removeAll { $0.id == contact.id }; WhatsAppBook.save(list) } label: { Image(systemName: "trash") }
                                .buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Remove")
                        }
                        .padding(10).background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .frame(minHeight: 120, maxHeight: 260)
            HStack(spacing: 8) {
                Button { importGroups() } label: { Label("Import all my WhatsApp groups", systemImage: "person.3.sequence.fill") }.buttonStyle(.kdBordered)
                    .help("Reads the group names and members from WhatsApp Desktop on this Mac (needs Full Disk Access) and saves each group with a short code")
                if needsAccess { Button { FullDiskAccess.openSettings() } label: { Label("Allow access", systemImage: "lock.open") }.buttonStyle(.kdBordered) }
            }
            Divider()
            Text("Add a person or a group").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            HStack(spacing: 8) {
                field("Code, e.g. Jay", $code, 120)
                field("Name (optional)", $name, 160)
                field("Number with country code, +14155550134", $number, 260)
            }
            HStack(spacing: 8) {
                field("Or a group invite link, https://chat.whatsapp.com/\u{2026}", $link, 420)
                Button { add() } label: { Label("Save", systemImage: "plus") }.buttonStyle(.kdProminent).tint(Butter.coral)
                    .disabled(WhatsAppBook.normal(code).isEmpty || (WhatsAppBook.digits(number).count < 8 && link.trimmingCharacters(in: .whitespaces).isEmpty))
            }
            if !message.isEmpty { Text(message).font(KeyDoType.small).foregroundStyle(Butter.burnt) }
            Text("A person opens their own chat with the message already written. A group can only be opened from its invite link (in WhatsApp: group info, Invite via link), and its message is copied for you to paste.")
                .font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
        }
        .padding(20).frame(width: 720).background(Butter.cream)
        
    }

    private func field(_ placeholder: String, _ value: Binding<String>, _ width: CGFloat) -> some View {
        TextField(placeholder, text: value).textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.2), lineWidth: 1))
            .frame(width: width)
    }

    private var shown: [WAContact] {
        let words = search.lowercased().split(separator: " ").map(String.init)
        let cutoff = quiet == 0 ? nil : Calendar.current.date(byAdding: .month, value: -quiet, to: Date())
        return list.filter { contact in
            let haystack = (contact.code + " " + contact.name + " " + contact.number).lowercased()
            if !words.allSatisfy({ haystack.contains($0) }) { return false }
            if let cutoff { return contact.isGroup && (contact.lastActive.map { $0 < cutoff } ?? false) }
            return true
        }
    }

    private var cleanupBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Butter.inkMuted)
                TextField("Search chats and groups", text: $search).textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.2), lineWidth: 1))
            Picker("", selection: $quiet) {
                Text("All").tag(0)
                Text("No message in 1 month").tag(1)
                Text("No message in 3 months").tag(3)
            }.labelsHidden().pickerStyle(.menu).frame(width: 190)
            if quiet > 0 {
                Button(role: .destructive) { removeShown() } label: { Label("Remove \(shown.count) from KeyDo", systemImage: "trash") }
                    .buttonStyle(.kdBordered).disabled(shown.isEmpty)
            }
        }
    }

    private func removeShown() {
        let ids = Set(shown.map { $0.id })
        list.removeAll { ids.contains($0.id) }
        WhatsAppBook.save(list)
        message = "\(ids.count) quiet groups removed from KeyDo. They are still in WhatsApp: leave them there yourself."
    }

    private func importGroups() {
        let found = WhatsAppLocal.groups()
        needsAccess = found.needsAccess
        if found.items.isEmpty { message = found.note; return }
        let added = WhatsAppBook.importGroups(found.items)
        list = WhatsAppBook.load()
        message = added == 0 ? "All \(found.items.count) groups were already saved." : "\(added) groups saved. Use them as wa-code, for example wa-" + (list.last?.code ?? "group") + "."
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
