// EzMeShortcutBuilder.swift
// Shortcut Builder (was Collection Builder). Two ways in, one result: shortcuts in a Shortcut Category.
//   1. Remember people & things: the four-part pattern People, Pic, Past, Present. Type, import notes or use a source.
//   2. Research with AI: the original builder, unchanged (AICollectionBuilderView).
// The app is still stored under the id "Collection Builder" so saved settings, voice commands and updates keep working.

import SwiftUI
import AppKit

/// What the person sees for a built-in app id.
func builderDisplayName(_ id: String) -> String {
    switch id {
    case "Collection Builder": return "Shortcut Builder"
    case "MyDatabase": return "My Files"
    default: return id
    }
}

struct ShortcutBuilderHost: View {
    var attachmentDirectory: URL
    var onSave: ([Clip], String) -> Void
    var onPublish: ([Clip], String, String, Double) -> Void
    @AppStorage("keydoShortcutBuilderMode2") private var mode = "ai"

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "square.stack.3d.up.fill").font(.system(size: 15, weight: .medium)).foregroundStyle(Butter.coral)
                    .frame(width: 32, height: 32).background(Butter.coral.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Shortcut Builder").font(.system(size: 17, weight: .semibold)).foregroundStyle(Butter.cocoa)
                    Text("Research a topic, import what you already have, or remember people and things.").font(.system(size: 11.5)).foregroundStyle(Butter.cocoa.opacity(0.55))
                }
                Spacer()
                Picker("", selection: $mode) {
                    Text("Research with AI").tag("ai")
                    Text("Quick import").tag("simple")
                    Text("People & things").tag("memory")
                }.pickerStyle(.segmented).labelsHidden().frame(width: 400)
            }
            .padding(.horizontal, 18).padding(.vertical, 10)
            Rectangle().fill(Butter.cocoa.opacity(0.1)).frame(height: 0.5)
            if mode == "ai" {
                AICollectionBuilderView(attachmentDirectory: attachmentDirectory, onSave: onSave, onPublish: onPublish)
            } else if mode == "simple" {
                QuickImportView(onSave: onSave, openMemory: { mode = "memory" })
            } else {
                MemoryBuilderView(attachmentDirectory: attachmentDirectory, onSave: onSave)
            }
        }
    }
}

// MARK: - Remember people & things

struct MemoryEntry: Identifiable, Hashable {
    var id = UUID()
    var name = ""
    var shortcut = ""
    var pic = ""
    var past = ""
    var present = ""
    var source = ""
}

enum MemoryPattern {
    static let parts = ["People", "Pic", "Past", "Present"]
    static let blurbs = ["Who you know", "What you recognise", "What came before", "What is true now"]
    /// The first part is called Property when you are remembering things, People when you are remembering people.
    static func parts(for kind: String) -> [String] { [kind == "People" ? "People" : "Property", "Pic", "Past", "Present"] }
    static func blurbs(for kind: String) -> [String] { [kind == "People" ? "Who you know" : "What it is", "What you recognise", "What came before", "What is true now"] }

    static func slug(_ text: String) -> String {
        let letters = text.lowercased().folding(options: .diacriticInsensitive, locale: .current)
        let cleaned = letters.map { $0.isLetter || $0.isNumber ? String($0) : "" }.joined()
        return String(cleaned.prefix(14))
    }

    /// Reads pasted notes. Labels (Name, Pic, Past, Present) may be on separate lines; a blank line or a new "Name:" starts the next person.
    static func parse(_ text: String) -> [MemoryEntry] {
        var result: [MemoryEntry] = []
        var current = MemoryEntry()
        var field = ""
        func flush() { if !current.name.trimmingCharacters(in: .whitespaces).isEmpty { result.append(current) }; current = MemoryEntry(); field = "" }
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { if !current.name.isEmpty { flush() }; continue }
            var matched = false
            for (label, key) in [("name", "name"), ("people", "name"), ("person", "name"), ("pic", "pic"), ("picture", "pic"), ("photo", "pic"), ("past", "past"), ("present", "present"), ("now", "present")] {
                if line.lowercased().hasPrefix(label + ":") || line.lowercased().hasPrefix(label + " -") {
                    let value = String(line.dropFirst(label.count + 1)).trimmingCharacters(in: CharacterSet(charactersIn: " -:"))
                    if key == "name", !current.name.isEmpty { flush() }
                    set(&current, key, value); field = key; matched = true; break
                }
            }
            if !matched {
                if current.name.isEmpty { current.name = line; field = "name" }
                else if !field.isEmpty && field != "name" { set(&current, field, get(current, field) + " " + line) }
            }
        }
        flush()
        return result.map { var e = $0; e.shortcut = slug(e.name); return e }
    }

    private static func set(_ e: inout MemoryEntry, _ key: String, _ value: String) {
        switch key { case "name": e.name = value; case "pic": e.pic = value; case "past": e.past = value; default: e.present = value }
    }
    private static func get(_ e: MemoryEntry, _ key: String) -> String {
        switch key { case "name": return e.name; case "pic": return e.pic; case "past": return e.past; default: return e.present }
    }

    /// One main shortcut with the full picture, plus separate .past and .present so old context never mixes with what is true now.
    static func clips(for entry: MemoryEntry, category: String) -> [Clip] {
        let name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = entry.shortcut.isEmpty ? slug(name) : slug(entry.shortcut)
        guard !name.isEmpty, !base.isEmpty else { return [] }
        let keywords = ([entry.source.isEmpty ? nil : "Source: " + entry.source, "memory"].compactMap { $0 }).joined(separator: ", ")
        var summary = name
        if !entry.past.isEmpty { summary += "\nPast: " + entry.past }
        if !entry.present.isEmpty { summary += "\nPresent: " + entry.present }
        var out = [Clip(key: normalizedTrigger(base), name: name, text: summary, group: category, files: entry.pic.isEmpty ? [] : [entry.pic], keywords: keywords)]
        if !entry.past.isEmpty { out.append(Clip(key: normalizedTrigger(base + ".past"), name: name + " \u{00B7} past", text: entry.past, group: category, keywords: keywords)) }
        if !entry.present.isEmpty { out.append(Clip(key: normalizedTrigger(base + ".present"), name: name + " \u{00B7} present", text: entry.present, group: category, keywords: keywords)) }
        return out
    }
}

struct MemoryBuilderView: View {
    var attachmentDirectory: URL
    var onSave: ([Clip], String) -> Void

    @State private var kind = "People"                 // People or Property & things
    @State private var category = "People"             // the Shortcut Category the shortcuts are saved in
    @State private var part = 0
    @State private var draft = MemoryEntry()
    @State private var entries: [MemoryEntry] = []
    @State private var notes = ""
    @State private var message = ""
    @State private var shortcutEdited = false
    @State private var previewTab = 0
    @State private var tryText = ""
    @State private var showReview = false
    @AppStorage("keydoConnectorsAdded") private var addedJSON = "[]"
    @State private var connecting: ConnectorTool?

    private var added: Set<String> { Set((try? JSONDecoder().decode([String].self, from: Data(addedJSON.utf8))) ?? []) }
    private var allEntries: [MemoryEntry] { (draft.name.trimmingCharacters(in: .whitespaces).isEmpty ? [] : [draft]) + entries }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                if geo.size.width > 1000 {
                    HStack(alignment: .top, spacing: 18) { main; preview.frame(width: 320) }.padding(24).frame(maxWidth: 1100).frame(maxWidth: .infinity)
                } else {
                    VStack(alignment: .leading, spacing: 18) { main; preview }.padding(24).frame(maxWidth: 760).frame(maxWidth: .infinity)
                }
            }
        }
        .background(Butter.cream.opacity(0.35))
        .sheet(isPresented: $showReview) { reviewSheet }
        .sheet(item: $connecting) { tool in ConnectorConnectSheet(tool: tool, onImport: { clips, name in onSave(clips, name) }) }
    }

    // MARK: Main column

    private var main: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("START WITH WHAT YOU KNOW").font(.system(size: 10.5, weight: .semibold)).tracking(0.9).foregroundStyle(Butter.coral)
                Text("Shortcut Builder").font(.system(size: 28, weight: .semibold)).tracking(-0.5)
                Text("Put a person or a property in four parts: who or what it is, a picture, what came before and what is true now. The name becomes the shortcut.")
                    .font(.system(size: 13)).foregroundStyle(Butter.cocoa.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            }
            card("1", "What are you remembering?") {
                HStack(spacing: 10) {
                    kindCard("People", "person.2.fill", "Friends, family, clients, teachers")
                    kindCard("Property & things", "building.2.fill", "Places, items, documents, assets")
                }
                HStack(spacing: 8) {
                    Text("Shortcut Category").font(.system(size: 12, weight: .semibold))
                    TextField("People", text: $category).textFieldStyle(.roundedBorder).frame(maxWidth: 220)
                    Menu {
                        ForEach(categoryChoices, id: \.self) { name in Button(name) { category = name } }
                    } label: { Text("Existing") }.menuStyle(.borderlessButton).fixedSize()
                    Spacer()
                    Button("Try an example") { fillExample() }.controlSize(.small)
                }
            }
            card("2", "The four-part pattern") {
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { index in
                        Button { part = index } label: {
                            VStack(spacing: 1) {
                                Text(MemoryPattern.parts(for: kind)[index]).font(.system(size: 12.5, weight: .semibold))
                                Text(MemoryPattern.blurbs(for: kind)[index]).font(.system(size: 10)).opacity(0.65)
                            }
                            .foregroundStyle(part == index ? Color.white : Butter.cocoa)
                            .frame(maxWidth: .infinity).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 8).fill(part == index ? Butter.coral : Butter.cocoa.opacity(0.05)))
                        }.buttonStyle(.plain)
                    }
                }
                partEditor
                HStack {
                    Button { if part > 0 { part -= 1 } } label: { Label("Previous part", systemImage: "chevron.left") }.disabled(part == 0).controlSize(.small)
                    Spacer()
                    if part < 3 { Button { part += 1 } label: { Label("Continue to \(MemoryPattern.parts(for: kind)[part + 1])", systemImage: "chevron.right") }.buttonStyle(.borderedProminent).tint(Butter.coral).controlSize(.small).disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty) }
                }
            }
            card("", "Already have the details?") {
                Text("Paste notes with Name, Pic, Past and Present on each line. Leave a blank line between people. Nothing is added until you review it.")
                    .font(.system(size: 12)).foregroundStyle(Butter.cocoa.opacity(0.6))
                TextEditor(text: $notes).font(.system(size: 12.5)).frame(height: 96).padding(6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Butter.cocoa.opacity(0.12), lineWidth: 0.5))
                HStack {
                    Button { organise() } label: { Label("Organise these details", systemImage: "text.badge.checkmark") }.buttonStyle(.borderedProminent).tint(Butter.coral).controlSize(.small).disabled(notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button { importFile() } label: { Label("Import a text or CSV file", systemImage: "square.and.arrow.down") }.controlSize(.small)
                }
            }
            card("", "Start with a familiar source") { sources }
            card("", "Contacts or a file (VCF, CSV)") {
                Text("Create one shortcut per detail from a contacts export. For example rahul.name, rahul.mobile, rahul.email.").font(.system(size: 12)).foregroundStyle(Butter.cocoa.opacity(0.6))
                EzAttachmentImportCard { clips, name in onSave(clips, name) }
            }
            HStack(spacing: 6) {
                Text("\u{2727}").foregroundStyle(Butter.coral)
                Text("A shortcut should feel like a thought: you remember the name, KeyDo supplies the endings (.past, .present) and keeps what came before separate from what is true now.")
                    .font(.system(size: 12)).foregroundStyle(Butter.cocoa.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(12).background(RoundedRectangle(cornerRadius: 10).fill(Butter.coral.opacity(0.07)))
            footer
        }
    }

    private var categoryChoices: [String] {
        let all = AppDesignContext.shared.db?.collections ?? []
        return ["People", "Property & things"] + all.filter { $0 != "People" && $0 != "Property & things" }.prefix(30)
    }

    private func kindCard(_ title: String, _ symbol: String, _ detail: String) -> some View {
        let on = kind == title
        return Button {
            kind = title
            if category == "People" || category == "Property & things" { category = title }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(on ? Color.white : Butter.coral)
                    .frame(width: 36, height: 36).background(RoundedRectangle(cornerRadius: 9).fill(on ? Butter.coral : Butter.coral.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Butter.cocoa)
                    Text(detail).font(.system(size: 11)).foregroundStyle(Butter.cocoa.opacity(0.55))
                }
                Spacer()
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.8)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Butter.coral : Butter.cocoa.opacity(0.12), lineWidth: on ? 1.2 : 0.5))
        }.buttonStyle(.plain)
    }

    @ViewBuilder private var partEditor: some View {
        switch part {
        case 0:
            VStack(alignment: .leading, spacing: 8) {
                labelled(kind == "People" ? "Name" : "Name of the thing") {
                    TextField(kind == "People" ? "e.g. Rahul Mehta" : "e.g. Jaipur shop", text: $draft.name)
                        .onChange(of: draft.name) { _, value in if !shortcutEdited { draft.shortcut = MemoryPattern.slug(value) } }
                }
                labelled("Shortcut") {
                    HStack(spacing: 4) {
                        Text("/").foregroundStyle(Butter.cocoa.opacity(0.5))
                        TextField("rahul", text: $draft.shortcut).onChange(of: draft.shortcut) { _, _ in if draft.shortcut != MemoryPattern.slug(draft.name) { shortcutEdited = true } }
                    }
                }
                Text("A name is enough to begin. The shortcut follows the name, and you can change it.").font(.system(size: 11)).foregroundStyle(Butter.cocoa.opacity(0.55))
            }
        case 1:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Group {
                        if !draft.pic.isEmpty, let image = NSImage(contentsOfFile: draft.pic) {
                            Image(nsImage: image).resizable().scaledToFill()
                        } else {
                            Image(systemName: "person.crop.square").font(.system(size: 26)).foregroundStyle(Butter.cocoa.opacity(0.3))
                        }
                    }
                    .frame(width: 84, height: 84).background(Butter.cocoa.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 6) {
                        Button { choosePic() } label: { Label(draft.pic.isEmpty ? "Choose a picture" : "Change picture", systemImage: "photo") }.controlSize(.small)
                        if !draft.pic.isEmpty { Button("Remove") { draft.pic = "" }.controlSize(.small) }
                    }
                }
                Text("A picture helps you recognise them. It is saved with the shortcut.").font(.system(size: 11)).foregroundStyle(Butter.cocoa.opacity(0.55))
            }
        case 2:
            labelled("Past: what came before") { TextField("e.g. Met in college, helped me start my first shop", text: $draft.past, axis: .vertical).lineLimit(3...6) }
        default:
            labelled("Present: what is true now") { TextField("e.g. Runs a gift store in Jaipur, birthday in March", text: $draft.present, axis: .vertical).lineLimit(3...6) }
        }
    }

    private func labelled<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 12, weight: .semibold))
            content().textFieldStyle(.roundedBorder)
        }
    }

    private func card<C: View>(_ step: String, _ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if !step.isEmpty { Text(step).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white).frame(width: 20, height: 20).background(Circle().fill(Butter.coral)) }
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Butter.cocoa)
            }
            content()
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
    }

    // MARK: Sources

    private var sources: some View {
        VStack(alignment: .leading, spacing: 10) {
            let people = ConnectorCatalogue.tools.filter { ["google-contacts", "zoho-contacts", "zoho-crm"].contains($0.id) }
            let places = ConnectorCatalogue.tools.filter { $0.name.lowercased().contains("map") || $0.id.contains("maps") }
            Text("People book and place book").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Butter.cocoa.opacity(0.6))
            FlowChips(tools: people + places, added: added, onTap: useSource)
            Text("Every connector").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Butter.cocoa.opacity(0.6)).padding(.top, 4)
            FlowChips(tools: ConnectorCatalogue.tools, added: added, onTap: useSource)
            Text("Contact sources (Google Contacts, Zoho Contacts, Zoho CRM) import through your Mac's Contacts or an export file. Other sources open in the KeyDo browser: copy the details into the notes box above and organise them. Signing in to a provider directly needs its developer key, which is not set up yet.")
                .font(.system(size: 11)).foregroundStyle(Butter.cocoa.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func useSource(_ tool: ConnectorTool) {
        draft.source = tool.name
        for index in entries.indices where entries[index].source.isEmpty { entries[index].source = tool.name }
        message = "Source set to \(tool.name). New entries are tagged with it."
        if ConnectorsView.contactTools.contains(tool.id) { connecting = tool; return }
        NotificationCenter.default.post(name: .ezmeOpenSite, object: nil, userInfo: ["url": tool.url])
    }

    // MARK: Preview

    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your world, taking shape").font(.system(size: 14, weight: .semibold))
            Picker("", selection: $previewTab) { Text("Patterns").tag(0); Text("The full picture").tag(1) }.pickerStyle(.segmented).labelsHidden()
            VStack(alignment: .leading, spacing: 8) {
                let shown = allEntries
                if shown.isEmpty {
                    Text("EXAMPLE").font(.system(size: 9.5, weight: .semibold)).tracking(0.8).foregroundStyle(Butter.cocoa.opacity(0.45))
                    row(MemoryEntry(name: "Rahul Mehta", shortcut: "rahul", past: "Met in college, helped me start my first shop", present: "Runs a gift store in Jaipur"))
                    row(MemoryEntry(name: "Meera Shah", shortcut: "meera", past: "Neighbour in Pune", present: "Teaches music; birthday in March"))
                } else {
                    ForEach(shown) { row($0) }
                }
            }
            Divider()
            Text("Try the pattern").font(.system(size: 12, weight: .semibold))
            TextField("Type a pattern to see what it will recall", text: $tryText).textFieldStyle(.roundedBorder)
            let hits = recall(tryText)
            if !tryText.isEmpty {
                if hits.isEmpty { Text("Nothing matches yet.").font(.system(size: 11.5)).foregroundStyle(Butter.cocoa.opacity(0.55)) }
                ForEach(hits) { hit in Text("/" + hit.shortcut + "  \u{2192}  " + hit.name).font(.system(size: 12, design: .monospaced)).foregroundStyle(Butter.cocoa) }
            }
            Text(allEntries.isEmpty ? "A familiar name is the first step." : "KeyDo is connecting the dots: \(allEntries.count) in this draft.")
                .font(.system(size: 11)).foregroundStyle(Butter.cocoa.opacity(0.55))
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
    }

    private func row(_ e: MemoryEntry) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text("/" + (e.shortcut.isEmpty ? MemoryPattern.slug(e.name) : e.shortcut)).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Butter.coral)
                    .padding(.horizontal, 7).padding(.vertical, 3).background(Butter.coral.opacity(0.1), in: Capsule())
                Text(e.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                if !e.source.isEmpty { Text(e.source).font(.system(size: 10)).foregroundStyle(Butter.cocoa.opacity(0.5)) }
            }
            if previewTab == 1 {
                if !e.past.isEmpty { Text("Past: " + e.past).font(.system(size: 11.5)).foregroundStyle(Butter.cocoa.opacity(0.7)) }
                if !e.present.isEmpty { Text("Present: " + e.present).font(.system(size: 11.5)).foregroundStyle(Butter.cocoa.opacity(0.7)) }
            }
        }
    }

    private func recall(_ text: String) -> [MemoryEntry] {
        let q = text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/\\ "))
        guard !q.isEmpty else { return [] }
        return allEntries.filter { ($0.shortcut.isEmpty ? MemoryPattern.slug($0.name) : $0.shortcut).hasPrefix(q) || $0.name.lowercased().contains(q) }
    }

    // MARK: Footer and review

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !message.isEmpty { Text(message).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa) }
            HStack(spacing: 10) {
                Text(entries.isEmpty ? "Draft" : "\(entries.count) added").font(.system(size: 11.5)).foregroundStyle(Butter.cocoa.opacity(0.55))
                Spacer()
                Button { addAnother() } label: { Label("Add another", systemImage: "plus") }.disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                Button { addAnother(); showReview = true } label: { Label("Review shortcuts", systemImage: "checkmark.seal") }
                    .buttonStyle(.borderedProminent).tint(Butter.coral).disabled(allEntries.isEmpty)
            }
        }
    }

    private var reviewSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Review shortcuts").font(.system(size: 17, weight: .semibold))
                Spacer()
                Button("Close") { showReview = false }.keyboardShortcut(.cancelAction)
            }
            Text("Saved in the Shortcut Category \u{201C}\(category.trimmingCharacters(in: .whitespaces))\u{201D}. Each person gets a main shortcut, plus .past and .present when you filled them.")
                .font(.system(size: 12)).foregroundStyle(Butter.cocoa.opacity(0.6))
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach($entries) { $e in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                TextField("Name", text: $e.name).textFieldStyle(.roundedBorder)
                                HStack(spacing: 2) { Text("/"); TextField("short", text: $e.shortcut).textFieldStyle(.roundedBorder) }.frame(width: 140)
                                Button { entries.removeAll { $0.id == e.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain)
                            }
                            TextField("Past", text: $e.past).textFieldStyle(.roundedBorder)
                            TextField("Present", text: $e.present).textFieldStyle(.roundedBorder)
                        }
                        .padding(10).background(RoundedRectangle(cornerRadius: 8).fill(Butter.cocoa.opacity(0.04)))
                    }
                }
            }
            HStack {
                Spacer()
                Button("Create \(entries.count) shortcut\(entries.count == 1 ? "" : "s")") { create() }.buttonStyle(.borderedProminent).tint(Butter.coral).disabled(entries.isEmpty)
            }
        }
        .padding(18).frame(width: 600, height: 480)
    }

    // MARK: Actions

    private func fillExample() {
        draft = MemoryEntry(name: "Rahul Mehta", shortcut: "rahul", pic: "", past: "Met in college, helped me start my first shop", present: "Runs a gift store in Jaipur", source: "")
        shortcutEdited = false; part = 0
    }

    private func addAnother() {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var item = draft; item.name = name
        if item.shortcut.isEmpty { item.shortcut = MemoryPattern.slug(name) }
        entries.append(item)
        draft = MemoryEntry(source: draft.source); shortcutEdited = false; part = 0
        message = "\(name) added."
    }

    private func organise() {
        let found = MemoryPattern.parse(notes)
        guard !found.isEmpty else { message = "I could not find a name. Start each person with Name: …"; return }
        let source = draft.source
        entries.append(contentsOf: found.map { var e = $0; if e.source.isEmpty { e.source = source }; return e })
        notes = ""; message = "Organised \(found.count) \(found.count == 1 ? "entry" : "entries"). Review them before they are added."
        showReview = true
    }

    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, .commaSeparatedText, .text]
        panel.allowsMultipleSelection = false
        panel.title = "Choose a text or CSV file with Name, Pic, Past, Present"
        guard panel.runModal() == .OK, let url = panel.url, let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        if url.pathExtension.lowercased() == "csv" {
            let rows = text.components(separatedBy: .newlines).filter { !$0.isEmpty }
            guard let head = rows.first else { return }
            let titles = head.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            var made: [MemoryEntry] = []
            for line in rows.dropFirst() {
                let cells = line.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\""))) }
                func cell(_ names: [String]) -> String { for n in names { if let at = titles.firstIndex(of: n), at < cells.count { return cells[at] } }; return "" }
                var e = MemoryEntry(name: cell(["name", "people", "person"]), pic: cell(["pic", "picture", "photo"]), past: cell(["past"]), present: cell(["present", "now"]))
                e.shortcut = MemoryPattern.slug(e.name)
                if !e.name.isEmpty { made.append(e) }
            }
            entries.append(contentsOf: made); message = "Read \(made.count) from the file."
            if !made.isEmpty { showReview = true }
        } else {
            notes = text; organise()
        }
    }

    private func choosePic() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]; panel.allowsMultipleSelection = false
        panel.title = "Choose a picture"
        guard panel.runModal() == .OK, let source = panel.url else { return }
        let folder = attachmentDirectory.appendingPathComponent("Memory", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let dest = folder.appendingPathComponent(UUID().uuidString.prefix(8) + "-" + source.lastPathComponent)
        do { try FileManager.default.copyItem(at: source, to: dest); draft.pic = dest.path } catch { message = "Could not use that picture." }
    }

    private func create() {
        let group = category.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !group.isEmpty else { message = "Give the Shortcut Category a name."; return }
        var clips: [Clip] = []
        for entry in entries { clips.append(contentsOf: MemoryPattern.clips(for: entry, category: group)) }
        guard !clips.isEmpty else { message = "Nothing to create yet."; return }
        onSave(clips, group)
        message = "Created \(clips.count) shortcut\(clips.count == 1 ? "" : "s") in \(group)."
        entries = []; showReview = false
    }
}

/// Connector chips in a wrapping row. A tick means the connector is switched on in Setup > Connectors.
private struct FlowChips: View {
    let tools: [ConnectorTool]
    let added: Set<String>
    let onTap: (ConnectorTool) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
            ForEach(tools) { tool in
                Button { onTap(tool) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tool.symbol).font(.system(size: 11)).foregroundStyle(Butter.coral)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(tool.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                            Text(tool.provider).font(.system(size: 9.5)).foregroundStyle(Butter.cocoa.opacity(0.5))
                        }
                        Spacer(minLength: 2)
                        Image(systemName: added.contains(tool.id) ? "checkmark.circle.fill" : "plus.circle").font(.system(size: 12)).foregroundStyle(added.contains(tool.id) ? Butter.sage : Butter.cocoa.opacity(0.35))
                    }
                    .padding(.horizontal, 9).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Butter.cocoa.opacity(0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
                }.buttonStyle(.plain)
            }
        }
    }
}


// MARK: - Quick import (simple)

/// The easy way in: pick where your data is, KeyDo reads all of it, you review, and every item becomes shortcuts.
struct QuickImportView: View {
    var onSave: ([Clip], String) -> Void
    var openMemory: () -> Void
    @State private var route: String?

    private let tiles: [(id: String, symbol: String, title: String, detail: String)] = [
        ("mac", "person.crop.circle.badge.checkmark", "My Mac Contacts", "Everyone in Contacts, including Google accounts added to this Mac."),
        ("gfile", "g.circle", "Google Contacts file", "Export from Google Contacts as CSV or vCard, then pick the file."),
        ("zfile", "z.circle", "Zoho file", "Export contacts from Zoho CRM or Zoho Contacts, then pick the file."),
        ("list", "list.bullet.rectangle", "Any list (CSV)", "Products, places, prices: any table with a name column.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("QUICK IMPORT").font(.system(size: 10.5, weight: .semibold)).tracking(0.9).foregroundStyle(Butter.coral)
                    Text("Turn what you already have into shortcuts").font(.system(size: 26, weight: .semibold)).tracking(-0.4)
                    Text("Pick where your data is. KeyDo reads all of it and makes shortcuts for every person and detail. You review them before anything is saved.")
                        .font(.system(size: 13)).foregroundStyle(Butter.cocoa.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    ForEach(Array(["Pick a source", "Review", "Create"].enumerated()), id: \.offset) { at, label in
                        HStack(spacing: 5) {
                            Text("\(at + 1)").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white).frame(width: 18, height: 18).background(Circle().fill(at == 0 || route != nil ? Butter.coral : Butter.cocoa.opacity(0.25)))
                            Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa.opacity(0.75))
                        }
                        if at < 2 { Rectangle().fill(Butter.cocoa.opacity(0.15)).frame(width: 24, height: 1) }
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 10)], spacing: 10) {
                    ForEach(tiles, id: \.id) { tile in
                        Button { route = nil; DispatchQueue.main.async { route = tile.id } } label: {
                            HStack(alignment: .top, spacing: 11) {
                                Image(systemName: tile.symbol).font(.system(size: 17)).foregroundStyle(route == tile.id ? Color.white : Butter.coral)
                                    .frame(width: 38, height: 38).background(RoundedRectangle(cornerRadius: 9).fill(route == tile.id ? Butter.coral : Butter.coral.opacity(0.12)))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(tile.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Butter.cocoa)
                                    Text(tile.detail).font(.system(size: 11.5)).foregroundStyle(Butter.cocoa.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(12).frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.8)))
                            .overlay(RoundedRectangle(cornerRadius: 11).stroke(route == tile.id ? Butter.coral : Butter.cocoa.opacity(0.12), lineWidth: route == tile.id ? 1.2 : 0.5))
                        }.buttonStyle(.plain)
                    }
                }
                if let route {
                    EzAttachmentImportCard(onCreate: { clips, name in onSave(clips, name) }, autoStart: route == "mac" ? "mac" : (route == "list" ? nil : "file"), preset: route == "list" ? "other" : "contacts").id(route)
                }
                HStack(spacing: 6) {
                    Image(systemName: "pencil.and.list.clipboard").foregroundStyle(Butter.coral)
                    Text("Nothing to import? Type or paste notes about a person or a property.").font(.system(size: 12)).foregroundStyle(Butter.cocoa.opacity(0.7))
                    Button("Open People & things") { openMemory() }.controlSize(.small)
                }
                .padding(12).background(RoundedRectangle(cornerRadius: 10).fill(Butter.coral.opacity(0.07)))
            }
            .padding(24).frame(maxWidth: 820, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Butter.cream.opacity(0.35))
    }
}
