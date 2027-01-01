// EzMePages.swift
// Shortcuts, Clipboard and Settings: a list on the left, one thing at a time on the right.
// These pages only show and call what KeyDo already does. Nothing here touches the key tap.
import SwiftUI
import AppKit

// MARK: - Shared parts

/// One line in a list on the left of a page.
@MainActor struct KDListRow: View {
    var title: String
    var line: String
    var symbol: String
    var active: Bool
    var trailing = ""
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(active ? Butter.onCoral : Butter.cocoa)
                    .frame(width: 36, height: 36)
                    .background(active ? Butter.coral : Butter.tile, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(ZervaFonts.text(14.5, .semibold)).foregroundStyle(active ? Butter.chosenInk : Butter.cocoa).lineLimit(1)
                    if !line.isEmpty { Text(line).font(ZervaFonts.text(12.5)).foregroundStyle(active ? Butter.chosenInk.opacity(0.78) : Butter.inkMuted).lineLimit(1) }
                }
                Spacer(minLength: 4)
                if !trailing.isEmpty { Text(trailing).font(ZervaFonts.text(12, .medium)).foregroundStyle(active ? Butter.chosenInk.opacity(0.78) : Butter.inkMuted).lineLimit(1) }
            }
            .padding(.leading, 9).padding(.trailing, 13).frame(minHeight: 54)
            .background(active ? Butter.chosen : (hovering ? Butter.surface : Butter.surface.opacity(0.72)), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

@MainActor struct KDSearchField: View {
    var prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(Butter.inkMuted)
            TextField(prompt, text: $text).textFieldStyle(.plain).font(ZervaFonts.text(15, .medium)).foregroundStyle(Butter.cocoa)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.inkMuted).frame(width: 22, height: 22).contentShape(Rectangle()) }
                    .buttonStyle(.kdPress).accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 13).frame(height: 42)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.cocoa.opacity(0.4), lineWidth: 1))
    }
}

/// The word you type, as a key cap.
@MainActor struct KDWordCap: View {
    var word: String
    var body: some View {
        (Text("\\").foregroundColor(Butter.burnt) + Text(word).foregroundColor(.white))
            .font(ZervaFonts.text(19, .bold)).lineLimit(1).truncationMode(.middle)
            .padding(.horizontal, 16).frame(minWidth: 62, maxWidth: 260).frame(height: 54).fixedSize(horizontal: true, vertical: false)
            .background(Color(red: 0.114, green: 0.125, blue: 0.133), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Butter.honey, lineWidth: 1))
    }
}

/// A page with a title, something on its right, and a list beside a detail panel.
@MainActor struct KDTwoSides<Head: View, Side: View, Detail: View>: View {
    var title: String
    var side: CGFloat = 320
    @ViewBuilder var head: Head
    @ViewBuilder var list: Side
    @ViewBuilder var detail: Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 14) {
                if !title.isEmpty {
                    Text(title).font(ZervaFonts.display(38)).tracking(-1.5).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Spacer(minLength: 10)
                }
                head
            }
            HStack(alignment: .top, spacing: 16) {
                list.frame(width: side)
                detail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .padding(.horizontal, 28).padding(.top, 8).padding(.bottom, 22)
        .frame(maxWidth: 1240, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Shortcuts

@MainActor struct KDShortcutsView: View {
    @ObservedObject var db: DB
    /// The menu with import, export, select and the rest.
    var more: AnyView
    var create: () -> Void
    var edit: (Clip) -> Void
    var remove: (Clip) -> Void
    var share: (Clip) -> Void
    var use: (Clip) -> Void
    @State private var chosen: UUID?
    @State private var copied = false
    @AppStorage("keydoShortcutKind") private var kind = "Yours"
    /// "Kind" puts them in the groups below; "Folder" uses the person's own collections.
    @AppStorage("keydoShortcutGroups") private var grouping = "Kind"
    @AppStorage("keydoShortcutClosed") private var closed = ""
    @State private var collection = ""

    private var word: (Clip) -> String { { String($0.key.drop(while: { $0 == "/" || $0 == "\\" })) } }

    private var shown: [Clip] {
        let q = db.search.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " \\/"))
        let list = db.availableClips.filter { clip in
            let own = KDTodayView.isOwn(clip)
            if kind == "Yours", !own { return false }
            if kind == "Apps and sites", own { return false }
            if !collection.isEmpty, !clip.allGroups.contains(where: { $0.caseInsensitiveCompare(collection) == .orderedSame }) { return false }
            return q.isEmpty || clip.key.lowercased().contains(q) || clip.name.lowercased().contains(q) || clip.text.lowercased().contains(q)
        }
        return list.filter { $0.favorite == true } + list.filter { $0.favorite != true }
    }

    private struct Shelf: Identifiable { let id: String; let symbol: String; var clips: [Clip] }

    private static let order: [(String, String)] = [("Favourites", "star"), ("My details", "person.text.rectangle"), ("Messages", "text.bubble"), ("Work", "briefcase"), ("Dates and sums", "calendar"), ("Pictures and files", "photo"), ("Websites", "globe"), ("Apps", "macwindow")]

    /// Which group a shortcut belongs to. Read from what it holds, so nobody has to sort anything.
    private static func place(_ clip: Clip) -> String {
        if clip.favorite == true { return "Favourites" }
        if clip.webURL != nil { return "Websites" }
        if clip.appBundleIdentifier != nil || clip.appPath != nil { return "Apps" }
        if !clip.files.isEmpty { return "Pictures and files" }
        let text = clip.text, name = Set(KDMatch.split(clip.name))
        if text.hasPrefix("//") || text.hasPrefix("#") { return "Work" }
        if text.contains("{{") || text.contains("{=") {
            // A letter with today's date in it is still a letter. A short one is the date itself.
            let plain = text.replacingOccurrences(of: "\\{[^}]*\\}+", with: "", options: .regularExpression).filter { $0.isLetter }
            if plain.count < 28 { return "Dates and sums" }
        }
        if (!name.isDisjoint(with: details) && (text.count <= 110 || name.contains("signature"))) || (text.count <= 60 && text.contains("@") && text.contains(".") && !text.contains(" ")) { return "My details" }
        if text.count <= 24, text.filter({ $0.isNumber }).count >= 6 { return "My details" }
        if !name.isDisjoint(with: work) { return "Work" }
        return "Messages"
    }
    private static let details: Set<String> = ["address", "email", "mail", "phone", "mobile", "number", "signature", "bank", "account", "upi", "iban", "id", "ids", "tax", "gst", "pan", "vat", "website", "linkedin", "instagram", "introduction", "intro", "bio", "company", "business", "name", "birthday", "passport"]
    private static let work: Set<String> = ["todo", "fixme", "standup", "commit", "bug", "issue", "merge", "deploy", "release", "review", "ticket", "meeting", "agenda", "minutes", "report", "update", "status", "code", "comment", "log", "test", "invoice", "quote", "proposal", "quotation", "pr", "project", "deadline", "handover"]

    private func shelves(_ clips: [Clip]) -> [Shelf] {
        if grouping == "Folder" {
            let sorted = Dictionary(grouping: clips) { $0.allGroups.first ?? "Other" }
            return sorted.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.map { Shelf(id: $0, symbol: "folder", clips: sorted[$0] ?? []) }
        }
        let sorted = Dictionary(grouping: clips, by: Self.place)
        return Self.order.compactMap { item in sorted[item.0].map { Shelf(id: item.0, symbol: item.1, clips: $0) } }
    }

    private func isClosed(_ id: String) -> Bool { db.search.isEmpty && closed.components(separatedBy: "|").contains(id) }
    private func toggle(_ id: String) {
        var all = closed.components(separatedBy: "|").filter { !$0.isEmpty }
        if let at = all.firstIndex(of: id) { all.remove(at: at) } else { all.append(id) }
        closed = all.joined(separator: "|")
    }

    private func heading(_ shelf: Shelf) -> some View {
        Button { toggle(shelf.id) } label: {
            HStack(spacing: 8) {
                Image(systemName: shelf.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.burnt).frame(width: 18)
                Text(shelf.id).font(ZervaFonts.text(13.5, .bold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Text("\(shelf.clips.count)").font(ZervaFonts.text(12.5, .medium)).foregroundStyle(Butter.inkMuted)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Butter.inkMuted).rotationEffect(.degrees(isClosed(shelf.id) ? -90 : 0))
            }
            .padding(.horizontal, 8).frame(height: 30).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).accessibilityLabel("\(shelf.id), \(shelf.clips.count) shortcuts").accessibilityHint(isClosed(shelf.id) ? "Opens the group" : "Closes the group")
    }

    var body: some View {
        let clips = shown
        let now = clips.first(where: { $0.id == chosen }) ?? shelves(clips).first?.clips.first
        KDTwoSides(title: "Your shortcuts") {
            more
            Button("New shortcut", action: create).buttonStyle(.kdProminent)
        } list: {
            VStack(spacing: 10) {
                KDSearchField(prompt: "Find a shortcut", text: $db.search)
                HStack(spacing: 6) {
                    ForEach(["Yours", "Apps and sites", "All"], id: \.self) { item in KDChoice(title: item, active: kind == item) { kind = item } }
                    Spacer(minLength: 0)
                    Menu {
                        Picker("Put in groups by", selection: $grouping) { Text("Kind").tag("Kind"); Text("Folder").tag("Folder") }.pickerStyle(.inline)
                        Divider()
                        Button("Every collection") { collection = "" }
                        Divider()
                        ForEach(db.visibleCollections, id: \.self) { name in Button(name) { collection = name; kind = "All" } }
                    } label: { Image(systemName: collection.isEmpty ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill").font(.system(size: 14, weight: .semibold)) }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(collection.isEmpty ? "Groups and folders" : collection)
                }
                if clips.isEmpty {
                    Text(db.search.isEmpty ? "Nothing here yet. Press New shortcut and save something you type often." : "No shortcut matches that.")
                        .font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).padding(.top, 24).multilineTextAlignment(.center)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(shelves(clips)) { shelf in
                                heading(shelf).padding(.top, 6)
                            if !isClosed(shelf.id) { ForEach(shelf.clips) { clip in
                                KDListRow(title: clip.name.isEmpty ? word(clip) : clip.name, line: "\\" + word(clip), symbol: symbol(clip), active: clip.id == now?.id, trailing: clip.favorite == true ? "\u{2605}" : "") { chosen = clip.id; copied = false }
                            } }
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }
            }
        } detail: {
            if let now { detail(now) } else { Color.clear }
        }
    }

    private func symbol(_ clip: Clip) -> String {
        if clip.webURL != nil { return "globe" }
        if clip.appBundleIdentifier != nil || clip.appPath != nil { return "macwindow" }
        return clip.files.isEmpty ? "text.alignleft" : "photo"
    }

    private func detail(_ clip: Clip) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                KDWordCap(word: word(clip))
                VStack(alignment: .leading, spacing: 2) {
                    Text(clip.name.isEmpty ? word(clip) : clip.name).font(ZervaFonts.text(21, .bold)).tracking(-0.5).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(clip.allGroups.joined(separator: ", ")).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                }
                Spacer(minLength: 8)
                Button { star(clip) } label: { Image(systemName: clip.favorite == true ? "star.fill" : "star").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 36, height: 36).background(Butter.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous)) }
                    .buttonStyle(.kdPress).help(clip.favorite == true ? "Remove from favourites" : "Keep at the top").accessibilityLabel("Favourite")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !clip.text.isEmpty {
                        Text(clip.text).font(ZervaFonts.text(16)).lineSpacing(5).foregroundStyle(Butter.cocoa).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                            .background(Butter.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    ForEach(clip.files.prefix(6), id: \.self) { path in file(path) }
                    if let url = clip.webURL { Text(url).font(ZervaFonts.text(15)).foregroundStyle(Butter.cocoa).textSelection(.enabled) }
                    if clip.text.isEmpty && clip.files.isEmpty && clip.webURL == nil { Text("Opens this app on your Mac.").font(ZervaFonts.text(15)).foregroundStyle(Butter.cocoa) }
                }
            }
            HStack(spacing: 8) {
                Button("Edit") { edit(clip) }.buttonStyle(.kdBordered)
                Button("Share") { share(clip) }.buttonStyle(.kdBordered)
                ClaudeSendButton(text: clip.text, filePaths: clip.files, labelled: true)
                Button("Delete") { remove(clip) }.buttonStyle(.kdPress).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.inkMuted).padding(.leading, 6)
                Spacer(minLength: 8)
                let opens = clip.text.isEmpty && clip.files.isEmpty
                Button(copied ? "Copied" : (opens ? "Open" : "Copy")) { use(clip); if !opens { copied = true } }.buttonStyle(.kdProminent)
            }
        }
        .padding(22)
    }

    @ViewBuilder private func file(_ path: String) -> some View {
        let kind = URL(fileURLWithPath: path).pathExtension.lowercased()
        if ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff"].contains(kind), let image = EzMeImageCache.load(contentsOfFile: path) {
            Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 360).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            Label(URL(fileURLWithPath: path).lastPathComponent, systemImage: "doc").font(ZervaFonts.text(14.5, .medium)).foregroundStyle(Butter.cocoa)
                .padding(.horizontal, 14).frame(height: 44).background(Butter.tile, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
    }

    private func star(_ clip: Clip) {
        guard let index = db.clips.firstIndex(where: { $0.id == clip.id }) else { return }
        db.clips[index].favorite = !(db.clips[index].favorite ?? false)
    }
}

// MARK: - Clipboard

@MainActor struct KDClipboardView: View {
    var openDetails: () -> Void
    @ObservedObject private var store = KeyDoClipboard.shared
    @State private var words = ""
    @State private var kind = "All"
    @State private var chosen = ""
    @State private var said = ""
    @State private var clearing = false
    @AppStorage(KeyDoClipboardHotKey.key) private var hotKey = true

    private var shown: [ClipboardEntry] {
        let q = words.lowercased().trimmingCharacters(in: .whitespaces)
        let list = store.visibleEntries.filter { entry in
            switch kind {
            case "Text": if entry.isImage || entry.isLink { return false }
            case "Pictures": if !entry.isImage { return false }
            case "Links": if !entry.isLink { return false }
            case "Pinned": if !entry.pinned { return false }
            default: break
            }
            return q.isEmpty || entry.text.lowercased().contains(q) || entry.title.lowercased().contains(q) || entry.app.lowercased().contains(q)
        }
        return list.filter { $0.pinned } + list.filter { !$0.pinned }
    }

    var body: some View {
        let items = shown
        let now = items.first(where: { $0.id == chosen }) ?? items.first
        KDTwoSides(title: "") {
            KDSearchField(prompt: "Find something you copied", text: $words).frame(maxWidth: 420)
            Spacer(minLength: 0)
            Menu {
                Button(store.paused ? "Start keeping copies again" : "Pause") { store.paused.toggle() }
                Toggle("Open anywhere with \u{2303}\u{2318}C", isOn: $hotKey)
                Toggle("Show hidden (\(store.hiddenCount))", isOn: Binding(get: { store.showHidden }, set: { store.setShowHidden($0) }))
                Button("Counts and patterns", action: openDetails)
                Divider()
                Button("Clear everything not pinned", role: .destructive) { clearing = true }
            } label: { Image(systemName: "ellipsis").font(.system(size: 14, weight: .bold)).frame(width: 40, height: 40) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Pause, clear and more")
        } list: {
            VStack(spacing: 10) {
                HStack(spacing: 5) {
                    ForEach(["All", "Text", "Pictures", "Links", "Pinned"], id: \.self) { item in KDChoice(title: item, active: kind == item, wide: true) { kind = item } }
                }
                if items.isEmpty {
                    Text(store.paused ? "Paused. New copies are not being kept." : (words.isEmpty ? "Copy anything in any app and it shows up here." : "Nothing matches that."))
                        .font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).padding(.top, 24).multilineTextAlignment(.center)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(items) { entry in
                                KDListRow(title: title(entry), line: [entry.app, ago(entry.date)].filter { !$0.isEmpty }.joined(separator: ", "), symbol: entry.isImage ? "photo" : (entry.isLink ? "link" : "text.alignleft"), active: entry.id == now?.id, trailing: entry.pinned ? "Pinned" : "") { chosen = entry.id; said = "" }
                                    .modifier(KDHoverPicture(entry: entry))
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }
            }
        } detail: {
            if let now { detail(now) } else {
                VStack(spacing: 12) {
                    KDToolIcon(symbol: "doc.on.clipboard", job: "Find", size: 60)
                    Text("Copy something and it waits for you here").font(ZervaFonts.text(16, .semibold)).foregroundStyle(Butter.cocoa)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: hotKey) { _, _ in KeyDoClipboardHotKey.apply() }
        .onDisappear { store.showHidden = false }
        .alert("Clear the clipboard history?", isPresented: $clearing) {
            Button("Clear", role: .destructive) { store.clearUnpinned() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Pinned items stay. This cannot be undone.") }
    }

    private func title(_ entry: ClipboardEntry) -> String {
        if !entry.title.isEmpty { return entry.title }
        return entry.isImage ? "Picture" : KDSecrets.shown(entry.text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces))
    }

    private func ago(_ date: Date) -> String {
        if Date().timeIntervalSince(date) < 60 { return "just now" }
        let words = RelativeDateTimeFormatter()
        words.unitsStyle = .full
        return words.localizedString(for: date, relativeTo: Date())
    }

    private func detail(_ entry: ClipboardEntry) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ScrollView {
                if entry.isImage, let image = EzMeImageCache.load(contentsOfFile: KeyDoClipboard.imageFolder.appendingPathComponent(entry.imageFile).path) {
                    Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).frame(maxWidth: .infinity)
                } else {
                    Text(KDSecrets.shown(entry.text)).font(ZervaFonts.text(entry.text.count < 140 ? 21 : 15.5, entry.text.count < 140 ? .semibold : .regular)).lineSpacing(5).foregroundStyle(Butter.cocoa).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Butter.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack(spacing: 8) {
                Button("Save as shortcut") { if let key = store.addShortcut(entry) { said = "Saved. Type " + displayTrigger(key) + " in any app." } }.buttonStyle(.kdBordered)
                Button(entry.pinned ? "Unpin" : "Pin") { store.togglePin(entry) }.buttonStyle(.kdBordered)
                ClaudeSendButton(text: entry.isImage ? "" : entry.text, image: entry.isImage ? EzMeImageCache.load(contentsOfFile: KeyDoClipboard.imageFolder.appendingPathComponent(entry.imageFile).path) : nil, labelled: true)
                if entry.isLink, let url = URL(string: entry.text.trimmingCharacters(in: .whitespacesAndNewlines)) { Button("Open") { NSWorkspace.shared.open(url) }.buttonStyle(.kdBordered) }
                Button("Delete") { store.delete(entry); chosen = "" }.buttonStyle(.kdPress).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.inkMuted).padding(.leading, 6)
                Spacer(minLength: 8)
                Button("Copy again") { store.copy(entry); said = "Copied." }.buttonStyle(.kdProminent)
            }
            if !said.isEmpty { Text(said).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.cocoa) }
        }
        .padding(20)
    }
}

// MARK: - Settings

@MainActor struct KDSettingsView: View {
    struct Actions {
        var accessibility: () -> Void
        var inputMonitoring: () -> Void
        var backUp: () -> Void
        var restore: () -> Void
        var welcome: () -> Void
        var tour: () -> Void
        var open: (String) -> Void
    }
    var ready: Bool
    var account: AnyView
    var actions: Actions
    /// Settings opens on the page it was left on.
    @AppStorage("keydoSettingsPage") private var page = "General"
    @AppStorage(Butter.darkKey) private var dark = false
    @AppStorage("keydoClassicHome") private var classicHome = false
    @AppStorage(KeyDoVoiceWindows.key) private var newWindows = true
    @AppStorage(KeyDoCommandK.modeKey) private var openWith = "space"
    @AppStorage(VoiceKeys.doubleBackslash) private var twice = true
    @AppStorage(VoiceKeys.sounds) private var sounds = true
    @AppStorage(VoiceKeys.locale) private var language = ""
    @AppStorage(KeyDoClipboardHotKey.key) private var clipboardKey = true
    @AppStorage(PillLook.key) private var island = true
    @AppStorage(KDQuiet.key) private var quiet = true
    @AppStorage(KDDay.briefKey) private var morning = true
    @AppStorage(KDDay.nudgeKey) private var nudge = true
    @AppStorage(KDVoiceOut.key) private var voiceOut = ""
    @AppStorage(KDVoiceHere.voiceKey) private var voiceWho = 0
    @ObservedObject private var voiceHere = KDVoiceHere.shared
    @ObservedObject private var wake = KDWake.shared
    @AppStorage(KDWake.key) private var heyKeyDo = false
    @AppStorage(KDBubble.key) private var bubble = "always"
    @AppStorage(KDAssistant.paceKey) private var pace = "normal"
    @AppStorage(KDAssistant.welcomeKey) private var welcome = "open"
    @AppStorage("keydoWelcomeAloud") private var welcomeAloud = true
    @AppStorage(KDAssistant.chatsKey) private var watchChats = true
    @AppStorage(KDCircle.key) private var circleKey = true
    @AppStorage(KDPal.key) private var talkStyle = "buddy"
    @AppStorage("keydoRoutineAloud") private var routineAloud = true
    @ObservedObject private var watching = KDWatch.shared
    @ObservedObject private var memory = KDMemory.shared
    @AppStorage(KDGeminiPage.key) private var geminiPage = false
    @State private var teach = false
    @AppStorage(KDAssistant.key) private var offersHelp = true
    @AppStorage(KDMe.key) private var myName = ""
    @AppStorage(KDQuiet.doubleCopyKey) private var doubleCopy = false
    @AppStorage(PillLook.hoverKey) private var islandHover = true
    @AppStorage(PillPlace.key) private var islandPlace = PillPlace.bottom.rawValue
    @AppStorage(KDFnKey.key) private var fnTalk = true
    @AppStorage(KDMenuBar.key) private var menuBar = true
    @State private var atLogin = KDAtLogin.on
    @State private var reserved = false
    @State private var names = false

    private let pages: [(String, String)] = [("General", "slider.horizontal.3"), ("Keyboard", "keyboard"), ("Voice", "mic"), ("Island", "capsule.portrait.tophalf.filled"), ("AI", "sparkle"), ("Account", "person"), ("Backup", "externaldrive"), ("Help", "questionmark.circle")]

    var body: some View {
        KDTwoSides(title: "Settings", side: 220) {
            EmptyView()
        } list: {
            VStack(spacing: 6) {
                ForEach(pages, id: \.0) { item in KDListRow(title: item.0, line: "", symbol: item.1, active: page == item.0) { page = item.0 } }
                Spacer()
                KDSyncChip { page = "Account" }
            }
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(page).font(ZervaFonts.text(24, .bold)).tracking(-0.6).foregroundStyle(Butter.cocoa).padding(.bottom, 10)
                    rows
                }
                .padding(24).frame(maxWidth: 760, alignment: .leading)
            }
        }
        .onChange(of: openWith) { _, _ in KeyDoCommandK.apply() }
        .onChange(of: clipboardKey) { _, _ in KeyDoClipboardHotKey.apply() }
        .onChange(of: [island ? "on" : "off", islandHover ? "on" : "off", islandPlace, quiet ? "quiet" : ""]) { _, _ in PillCenter.shared.placeChanged() }
        .onChange(of: language) { _, _ in KeyDoVoice.shared.languageChanged(); KDEars.prepare() }
        .sheet(isPresented: $names) { LifeWordsSheet(first: false, done: { names = false }) }
        .sheet(isPresented: $teach) { KDHearingView(done: { teach = false }) }
        .onChange(of: circleKey) { _, _ in KDCircle.apply() }
        .onChange(of: bubble) { _, _ in KDBubble.shared.apply() }
        .sheet(isPresented: $reserved) {
            VStack(alignment: .trailing, spacing: 12) {
                ReservedWordsSettings()
                Button("Done") { reserved = false }.buttonStyle(.kdProminent)
            }
            .padding(22).frame(width: 560)
        }
    }

    @ViewBuilder private var rows: some View {
        switch page {
        case "Keyboard":
            row("Keyboard access", ready ? "On. KeyDo notices \\ in every app." : "KeyDo needs this to notice \\ in other apps.") {
                HStack(spacing: 8) {
                    Button("Accessibility", action: actions.accessibility).buttonStyle(.kdBordered)
                    Button("Input Monitoring", action: actions.inputMonitoring).buttonStyle(.kdBordered)
                }
            }
            row("Open KeyDo with", "As well as \\, which always works.") { choices([("space", "\u{2318} Space"), ("k", "\u{2318} K"), ("off", "Off")], $openWith) }
            row("Clipboard with \u{2303}\u{2318}C", "Opens what you copied over any app.") { toggle($clipboardKey) }
            row("Circle to search with \u{2303}\u{2318}E", "Draw around anything on the screen: search it, have it explained or translated, or copy its words.") { toggle($circleKey) }
            if clipboardKey { row("Also with \u{2318}C twice", "Off, so copying twice by accident opens nothing.") { toggle($doubleCopy) } }
            row("Words shortcuts cannot be", "Keeps commands and shortcuts from clashing.") { Button("Choose") { reserved = true }.buttonStyle(.kdBordered) }
        case "Voice":
            row("KeyDo\u{2019}s voice", voiceLine) {
                HStack(spacing: 8) {
                    choices([("here", "KeyDo"), ("mac", "This Mac"), ("natural", "Online")], Binding(get: { voiceOut.isEmpty ? "here" : voiceOut }, set: { voiceOut = $0; if $0 == "here" { voiceHere.fetch() } }))
                    Button("Hear it") { Task { await KDVoiceOut.shared.say(KDHello.opening(Date(), name: KDMe.name) + ". " + KDHello.line()) } }.buttonStyle(.kdBordered)
                }
            }
            if voiceOut.isEmpty || voiceOut == "here" {
                if voiceHere.state == .ready {
                    row("Who speaks", "Six voices. They speak 31 languages.") { choices(KDVoiceHere.voices.map { ("\($0.id)", $0.name) }, Binding(get: { "\(voiceWho)" }, set: { voiceWho = Int($0) ?? 0; Task { await KDVoiceOut.shared.say("Hello" + (KDMe.name.isEmpty ? "" : ", " + KDMe.name) + ". This is how I sound.") } })) }
                } else if voiceHere.held || { if case .loading = voiceHere.state { return false }; return true }() {
                    row("Get the voice now", "129 MB, once. Until then the Mac\u{2019}s own voice speaks.") { Button("Download") { voiceHere.fetch() }.buttonStyle(.kdProminent) }
                }
            }
            row("How KeyDo talks", "Like a friend, or calm and plain.") { choices([("buddy", "Buddy"), ("calm", "Calm")], $talkStyle) }
            row("Routines talk", "A reminder is said, not only shown. Never during a meeting.") { toggle($routineAloud) }
            row("Say \u{201C}Hey KeyDo\u{201D}", wakeLine) { Toggle("", isOn: Binding(get: { heyKeyDo }, set: { KDWake.shared.set($0) })).labelsHidden().toggleStyle(.kdSwitch) }
            row("Voice bubble", "Press it and talk, in any app. Drag it where you like.") { choices([("always", "Always"), ("talking", "While talking"), ("off", "Off")], $bubble) }
            row("Language", earLine) { choices([("", "This Mac")] + KDLanguages.all.map { ($0.id, $0.name) }, $language) }
            row("Your name", "Say it three times and KeyDo knows it from then on, however the microphone hears it.") { Button("Teach it") { KDHearing.shared.again(); teach = true }.buttonStyle(.kdBordered) }
            row("Talk to type", "Hold fn and talk, or press it twice. Your words are written where the cursor is.") { toggle($fnTalk) }
            if fnTalk, KDFnKey.isShared {
                row("Free the fn key", "Your Mac also uses fn, for emoji or dictation. Under \u{201C}Press globe key to\u{201D}, choose Do Nothing.") { Button("Keyboard settings") { KDFnKey.openKeyboardSettings() }.buttonStyle(.kdBordered) }
            }
            row("Press \\ twice to talk", "Holding \\ always works. One more press stops.") { toggle($twice) }
            row("Sounds", "A short sound when listening starts and stops.") { toggle($sounds) }
            row("Names it should know", "People, places and words KeyDo should spell right.") { Button("My words") { names = true }.buttonStyle(.kdBordered) }
        case "Island":
            row("Dynamic Island", "Shows matches, your voice and a tick over any app.") { toggle($island) }
            if island {
                row("Where it sits", "The small bar stays in sight, at the bottom or under the notch.") { choices([(PillPlace.bottom.rawValue, "Bottom"), (PillPlace.below.rawValue, "Top"), (PillPlace.notch.rawValue, "On the notch")], $islandPlace) }
                row("Open when I point at it", "Speak, clipboard, cards and tools, one move away.") { toggle($islandHover) }
            }
        case "AI":
            row("AI keys", "ChatGPT, Claude, Gemini and others. Kept in your Mac\u{2019}s Keychain.") { Button("Set up") { actions.open("API configuration") }.buttonStyle(.kdBordered) }
            row("No key? Use my Gemini page", "KeyDo asks gemini.google.com in the background with your own Google sign-in, for answers and pictures. For your own use; Google can limit it.") { toggle($geminiPage) }
            row("Free Google key", "For fast answers. Create it, copy it, and KeyDo picks it up by itself.") { Button("Get one") { KDAideRunner.shared.freeKey() }.buttonStyle(.kdBordered) }
            row("Credits", "What was used, and on what.") { Button("See credits") { actions.open("KeyDo credits") }.buttonStyle(.kdBordered) }
            row("Ezyourlife coins", "For the apps from ezyourlife.com.") { Button("See coins") { actions.open("Ezyourlife credits") }.buttonStyle(.kdBordered) }
        case "Account":
            account
        case "Backup":
            row("Back up", "Shortcuts and their files, in one file on your Mac.") { Button("Back up", action: actions.backUp).buttonStyle(.kdBordered) }
            row("Restore", "Bring a backup into KeyDo.") { Button("Choose a backup", action: actions.restore).buttonStyle(.kdBordered) }
        case "Help":
            row("Guide", "Every tool, step by step.") { Button("Open") { actions.open("User guide") }.buttonStyle(.kdBordered) }
            row("Learn", "Short lessons.") { Button("Open") { actions.open("Learn") }.buttonStyle(.kdBordered) }
            row("Ask KeyDo", "Say what you want to do and it names the tool.") { Button("Ask") { actions.open("Ask KeyDo") }.buttonStyle(.kdBordered) }
            row("Tour", "A walk through the window.") { Button("Start", action: actions.tour).buttonStyle(.kdBordered) }
            row("First steps", "The welcome screens again.") { Button("Show", action: actions.welcome).buttonStyle(.kdBordered) }
        default:
            row("Start with the Mac", "KeyDo is there when you log in, and your routines run with its window closed.") { Toggle("", isOn: Binding(get: { atLogin }, set: { KDAtLogin.set($0); atLogin = KDAtLogin.on })).labelsHidden().toggleStyle(.kdSwitch) }
            row("Icon in the menu bar", "Shows that KeyDo is working, and what it did.") { Toggle("", isOn: Binding(get: { menuBar }, set: { menuBar = $0; KDMenuBar.shared.update() })).labelsHidden().toggleStyle(.kdSwitch) }
            row("Your name", "What KeyDo calls you.") { HStack(spacing: 8) { TextField(CelebrationCard.senderFirstName(), text: $myName).textFieldStyle(.kdField).frame(width: 170); Button("Say it") { KDHearing.shared.again(); teach = true }.buttonStyle(.kdBordered) } }
            row("Accounts", "Gmail, WhatsApp, social, Zerva, and what KeyDo may do on this Mac.") { Button("Open") { actions.open("Accounts") }.buttonStyle(.kdBordered) }
            row("Don\u{2019}t interrupt me", "KeyDo shows up only when you call it, apart from what you leave on below. No repeated notices or bars over full-screen films and games.") { toggle($quiet) }
            row("Offer help", "A mail or a chat to answer, a follow-up, a birthday card, an ad. One line you can ignore.") { HStack(spacing: 10) { if offersHelp { choices([("calm", "Calm"), ("normal", "Normal"), ("often", "Often")], $pace) }; toggle($offersHelp) } }
            row("Help with what is on my screen", "When you pause, KeyDo reads the words of the window in front and may offer one thing: an answer, an error explained, a long page in short. Read on this Mac only, nothing is kept. Never banks, passwords or private windows.") { Toggle("", isOn: Binding(get: { watching.on }, set: { KDWatch.shared.turn($0) })).labelsHidden().toggleStyle(.kdSwitch) }
            row("Memory", memory.facts.isEmpty ? "Say: remember that my sister is called Clara." : "\(memory.facts.count) things, only on this Mac.") { Button("See it") { KDMemory.shared.run(.show) }.buttonStyle(.kdBordered) }
            row("What KeyDo did", "Every routine that ran, and whether it worked.") { Button("See it") { KDDiary.show() }.buttonStyle(.kdBordered) }
            row("Look for new WhatsApp messages", "Only the list of chats, about every half hour. No chat is opened, so nobody sees that you read it.") { toggle($watchChats) }
            row("Good morning", "Greets you and reads your brief when you open KeyDo.") { HStack(spacing: 10) { choices([("open", "Every time"), ("day", "Once a day"), ("off", "Off")], $welcome); if welcome != "off" { Toggle("Aloud", isOn: $welcomeAloud).toggleStyle(.kdSwitch).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.cocoa) } } }
            row("Morning line on the island", "One quiet line the first time you use this Mac in the morning, when KeyDo was already open.") { toggle($morning) }
            row("Before a meeting", "A word ten minutes before, and the link to join at five.") { HStack(spacing: 10) { if nudge { Button("Calendar") { Task { @MainActor in if !(await KDDay.shared.allow()) { KDDay.openSettings() } } }.buttonStyle(.kdBordered) }; toggle($nudge) } }
            row("Look", "") { choices([("light", "Light"), ("dark", "Dark")], Binding(get: { dark ? "dark" : "light" }, set: { dark = $0 == "dark" })) }
            row("Spoken tools open in their own window", "The page you are on stays where it is.") { toggle($newWindows) }
            row("Show the old Home", "The Home page from version 5.20.") { toggle($classicHome) }
        }
    }

    private func row<Control: View>(_ title: String, _ line: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(Butter.honey).frame(height: 1)
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(ZervaFonts.text(15.5, .semibold)).foregroundStyle(Butter.cocoa)
                    if !line.isEmpty { Text(line).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 10)
                control()
            }
            .padding(.vertical, 14)
        }
    }

    private var earLine: String {
        switch KDEars.state {
        case .ready: return "Apple\u{2019}s newest model listens on this Mac. Nothing you say leaves it."
        case .loading, .missing: return "Apple\u{2019}s newest model is still being fetched. Until then the older one listens."
        case .old: return "Read on this Mac when it can, otherwise by Apple."
        }
    }
    private var wakeLine: String {
        if case .blocked(let why) = wake.state { return why }
        if wake.state == .headphones { return "Resting: an open microphone makes music in Bluetooth headphones sound bad. Choose the Mac\u{2019}s own microphone in System Settings, Sound, and it listens again." }
        return heyKeyDo ? "On. The microphone stays open, and this Mac alone listens for the name. Nothing is kept or sent." : "KeyDo answers without a key. The microphone then stays open, and this Mac alone listens for the name."
    }
    private var voiceLine: String {
        switch voiceOut.isEmpty ? "here" : voiceOut {
        case "natural": return "Uses your ElevenLabs, Google or OpenAI key, and the words that are read go to them. ElevenLabs is free for 10,000 characters a month, for your own use."
        case "here":
            switch voiceHere.state {
            case .loading where voiceHere.held: return "Waiting for Wi-Fi. 129 MB, once."
            case .loading(let part): return "Coming, \(part)%. 129 MB, once."
            case .failed(let why): return why
            case .none: return "A natural voice on this Mac, free and private. 129 MB, once."
            case .ready: return "A natural voice that runs on this Mac. Free, private, and it works without internet."
            }
        default: return KDVoiceOut.plain ? "The Mac\u{2019}s small voice. KeyDo\u{2019}s own sounds more natural." : "The Mac\u{2019}s own voice. Free and private."
        }
    }

    private func toggle(_ value: Binding<Bool>) -> some View { Toggle("", isOn: value).labelsHidden().toggleStyle(.kdSwitch) }

    private func choices(_ list: [(String, String)], _ value: Binding<String>) -> some View {
        Group {
            if list.count > 3 {
                Picker("", selection: value) { ForEach(list, id: \.0) { item in Text(item.1).tag(item.0) } }.labelsHidden().frame(width: 180)
            } else {
                HStack(spacing: 5) { ForEach(list, id: \.0) { item in KDChoice(title: item.1, active: value.wrappedValue == item.0) { value.wrappedValue = item.0 } } }
            }
        }
    }
}


/// The signed-in account and its sync state, always at the bottom of the Settings list. Press it to open Account.
struct KDSyncChip: View {
    @ObservedObject private var cloud = EzMeCloud.shared
    var open: () -> Void

    private var signedIn: Bool { cloud.session != nil }
    private var line: String {
        if !signedIn { return "Not signed in" }
        if cloud.isWorking || (cloud.lastSynced == nil && cloud.lastError == nil) { return "Syncing..." }
        if cloud.lastError != nil { return "Needs attention" }
        if let date = cloud.lastSynced { return "Synced " + date.formatted(date: .omitted, time: .shortened) }
        return "Ready"
    }
    private var colour: Color {
        if !signedIn { return Butter.inkMuted }
        return cloud.lastError != nil ? Butter.burnt : Color(red: 0.16, green: 0.62, blue: 0.36)
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(colour).frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 1) {
                Text(signedIn ? cloud.email : "KeyDo account").font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1).truncationMode(.middle)
                Text(line).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
            }
            Spacer(minLength: 0)
            if signedIn {
                Button { cloud.syncNow() } label: { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa) }
                    .buttonStyle(.kdPress).disabled(cloud.isWorking).help("Sync now")
            }
        }
        .padding(.horizontal, 12).frame(height: 52).frame(maxWidth: .infinity)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle()).onTapGesture(perform: open)
        .accessibilityLabel("Account: " + (signedIn ? cloud.email : "not signed in") + ", " + line)
    }
}


/// Rest the pointer on a picture in the clipboard list and a larger preview opens beside it.
struct KDHoverPicture: ViewModifier {
    let entry: ClipboardEntry
    @State private var showing = false
    @State private var waiting: DispatchWorkItem?

    func body(content: Content) -> some View {
        if !entry.isImage { content } else {
            content
                .onHover { inside in
                    waiting?.cancel()
                    if inside {
                        let work = DispatchWorkItem { showing = true }
                        waiting = work
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
                    } else { showing = false }
                }
                .popover(isPresented: $showing, arrowEdge: .trailing) {
                    Group {
                        if let image = EzMeImageCache.load(contentsOfFile: KeyDoClipboard.imageFolder.appendingPathComponent(entry.imageFile).path) {
                            Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 420, maxHeight: 420)
                        } else { Text("No preview").foregroundStyle(Butter.inkMuted).padding(30) }
                    }
                    .padding(10).background(Butter.cream)
                }
        }
    }
}
