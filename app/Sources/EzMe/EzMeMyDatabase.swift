import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MyDatabase: a built-in app (like Collection Builder) where people keep their own data in one place:
// contacts, URLs and links, direct links to local files, tables from CSV files, and a view of their shortcuts.
// File Renamer lives here too, so renamed files keep their saved links.

// MARK: - Model

struct DBRecord: Identifiable, Codable, Hashable {
    var id = UUID().uuidString
    /// "contact", "link" or "file"
    var kind: String
    var title: String
    /// Mobile number for a contact, web address for a link, full path for a file.
    var value: String
    var email = ""
    var company = ""
    var address = ""
    var tags = ""
    var collection = "General"
    var notes = ""
    var created = Date()
    /// Path of the contact's picture on this Mac, when there is one.
    var photo: String? = nil
    /// Files and media are both direct links to something on this Mac.
    var isFileLike: Bool { kind == "file" || kind == "media" }
}

struct DBTable: Identifiable, Codable, Hashable {
    var id = UUID().uuidString
    var name: String
    var headers: [String]
    var rows: [[String]]
    var collection = "General"
}

@MainActor final class MyDatabaseStore: ObservableObject {
    static let shared = MyDatabaseStore()
    @Published var records: [DBRecord] = []
    @Published var tables: [DBTable] = []
    @Published var message = ""

    private struct Payload: Codable { var records: [DBRecord]; var tables: [DBTable] }

    private var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MiniJDev", isDirectory: true).appendingPathComponent("MyDatabase", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("mydatabase.json")
    }

    init() {
        load()
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.save() }
        }
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL), let payload = try? JSONDecoder().decode(Payload.self, from: data) else { return }
        records = payload.records
        tables = payload.tables
        // Older imports may hold "Name | Company | City". Keep the name and move the rest into notes.
        var changed = false
        for index in records.indices where records[index].kind == "contact" && records[index].title.contains("|") {
            let full = records[index].title
            records[index].title = EzContactImport.leftOfPipe(full)
            if records[index].notes.isEmpty, let bar = full.firstIndex(of: "|") {
                records[index].notes = String(full[full.index(after: bar)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            changed = true
        }
        if changed { save() }
    }

    func save() {
        guard let data = try? JSONEncoder().encode(Payload(records: records, tables: tables)) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    var collections: [String] {
        var names = Set(records.map { $0.collection })
        for table in tables { names.insert(table.collection) }
        names.insert("General")
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func upsert(_ record: DBRecord) {
        if let index = records.firstIndex(where: { $0.id == record.id }) { records[index] = record } else { records.insert(record, at: 0) }
        save()
    }

    func remove(ids: Set<String>) {
        records.removeAll { ids.contains($0.id) }
        save()
    }

    /// Renames a collection everywhere it is used (records and tables). A name that already exists merges into it.
    func renameCollection(from old: String, to new: String) {
        for index in records.indices where records[index].collection == old { records[index].collection = new }
        for index in tables.indices where tables[index].collection == old { tables[index].collection = new }
        save()
    }

    /// Renames a tag on every record, or removes it when `new` is nil.
    func renameTag(_ old: String, to new: String?) {
        for index in records.indices {
            let list = KeyDoTags.parse(records[index].tags)
            guard list.contains(where: { $0.caseInsensitiveCompare(old) == .orderedSame }) else { continue }
            var updated = list.filter { $0.caseInsensitiveCompare(old) != .orderedSame }
            if let new, !updated.contains(where: { $0.caseInsensitiveCompare(new) == .orderedSame }) { updated.append(new) }
            records[index].tags = KeyDoTags.join(updated)
        }
        save()
    }

    func move(ids: Set<String>, to collection: String) {
        for index in records.indices where ids.contains(records[index].id) { records[index].collection = collection }
        save()
    }

    /// Adds contacts, skipping ones already saved (same mobile or email).
    @discardableResult func addContacts(_ contacts: [EzContact], collection: String) -> Int {
        addContactsDetailed(contacts, collection: collection, photoDirectory: nil).count
    }

    /// Adds the contacts that are new and returns them with their saved records. Pictures are written into `photoDirectory`.
    func addContactsDetailed(_ contacts: [EzContact], collection: String, photoDirectory: URL?) -> [(contact: EzContact, record: DBRecord)] {
        var result: [(contact: EzContact, record: DBRecord)] = []
        for raw in contacts {
            let contact = EzContactImport.cleaned(raw)
            let name = contact.displayName
            guard !name.isEmpty else { continue }
            let mobile = contact.mobile.isEmpty ? (contact.phones.first ?? "") : contact.mobile
            let duplicate = records.contains { $0.kind == "contact" && ((!mobile.isEmpty && $0.value == mobile) || (!contact.email.isEmpty && $0.email.caseInsensitiveCompare(contact.email) == .orderedSame) || (!contact.url.isEmpty && $0.notes.contains(contact.url))) }
            if duplicate { continue }
            var record = DBRecord(kind: "contact", title: name, value: mobile, email: contact.email, company: contact.company, address: contact.address, collection: collection)
            record.notes = [contact.title, contact.extra, contact.url].filter { !$0.isEmpty }.joined(separator: " · ")
            record.tags = contact.source.lowercased()
            if let data = raw.photo, let directory = photoDirectory {
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let isPNG = data.prefix(4) == Data([0x89, 0x50, 0x4E, 0x47])
                let file = directory.appendingPathComponent("contact-" + record.id + (isPNG ? ".png" : ".jpg"))
                if (try? data.write(to: file, options: .atomic)) != nil { record.photo = file.path }
            }
            records.insert(record, at: 0)
            var kept = contact
            kept.photo = raw.photo
            result.append((kept, record))
        }
        save()
        return result
    }

    @discardableResult func addLinks(_ items: [(title: String, url: String)], collection: String) -> Int {
        var added = 0
        for item in items {
            var url = item.url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !url.isEmpty else { continue }
            if !url.contains("://") { url = "https://" + url }
            if records.contains(where: { $0.kind == "link" && $0.value.caseInsensitiveCompare(url) == .orderedSame }) { continue }
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            records.insert(DBRecord(kind: "link", title: title.isEmpty ? (URL(string: url)?.host ?? url) : title, value: url, collection: collection), at: 0)
            added += 1
        }
        save()
        return added
    }

    @discardableResult func addFiles(_ urls: [URL], collection: String, kind: String = "file") -> Int {
        var added = 0
        for url in urls {
            let path = url.standardizedFileURL.path
            if records.contains(where: { $0.kind == kind && $0.value == path }) { continue }
            records.insert(DBRecord(kind: kind, title: url.lastPathComponent, value: path, collection: collection), at: 0)
            added += 1
        }
        save()
        return added
    }

    /// File Renamer calls this so saved links follow the new names.
    func filesRenamed(_ pairs: [(from: URL, to: URL)]) {
        var changed = false
        for pair in pairs {
            let old = pair.from.standardizedFileURL.path
            for index in records.indices where records[index].isFileLike && records[index].value == old {
                records[index].value = pair.to.standardizedFileURL.path
                records[index].title = pair.to.lastPathComponent
                changed = true
            }
        }
        if changed { save() }
    }

    func addTable(_ table: DBTable) { tables.insert(table, at: 0); save() }

    func removeTable(_ id: String) { tables.removeAll { $0.id == id }; save() }

    func renameTable(_ id: String, to name: String) {
        if let index = tables.firstIndex(where: { $0.id == id }) { tables[index].name = name; save() }
    }

    func setCell(table id: String, row: Int, column: Int, value: String) {
        guard let t = tables.firstIndex(where: { $0.id == id }), row < tables[t].rows.count else { return }
        while tables[t].rows[row].count <= column { tables[t].rows[row].append("") }
        tables[t].rows[row][column] = value
    }

    func addRow(table id: String) {
        if let t = tables.firstIndex(where: { $0.id == id }) { tables[t].rows.append(Array(repeating: "", count: tables[t].headers.count)); save() }
    }

    func removeRow(table id: String, row: Int) {
        if let t = tables.firstIndex(where: { $0.id == id }), row < tables[t].rows.count { tables[t].rows.remove(at: row); save() }
    }

    func addColumn(table id: String, name: String) {
        guard let t = tables.firstIndex(where: { $0.id == id }) else { return }
        tables[t].headers.append(name)
        for row in tables[t].rows.indices { tables[t].rows[row].append("") }
        save()
    }

    func csv(for table: DBTable) -> String {
        func cell(_ value: String) -> String {
            value.contains(",") || value.contains("\"") || value.contains("\n") ? "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : value
        }
        let lines = [table.headers.map(cell).joined(separator: ",")] + table.rows.map { row in
            (0..<table.headers.count).map { cell($0 < row.count ? row[$0] : "") }.joined(separator: ",")
        }
        return lines.joined(separator: "\n")
    }

    func csv(for kind: String, records list: [DBRecord]) -> String {
        let headers = ["Name", kind == "contact" ? "Mobile" : kind == "link" ? "URL" : "Path", "Email", "Company", "Address", "Tags", "Collection", "Notes"]
        let table = DBTable(name: kind, headers: headers, rows: list.map { [$0.title, $0.value, $0.email, $0.company, $0.address, $0.tags, $0.collection, $0.notes] })
        return csv(for: table)
    }
}

// MARK: - Main view

struct MyDatabaseView: View {
    var clips: [Clip]
    var onOpenShortcuts: (String) -> Void = { _ in }
    var onMakeShortcuts: ([Clip], String) -> Void = { _, _ in }
    var attachmentDirectory: URL? = nil
    @ObservedObject private var store = MyDatabaseStore.shared
    @State private var tab = "Finder"
    @State private var viewerURL: URL?
    @State private var search = ""
    @State private var collectionFilter = "All collections"
    @State private var selection = Set<String>()
    @State private var editing: DBRecord?
    @State private var showPasteLinks = false
    @State private var pasteText = ""
    @State private var openTableID: String?
    @State private var newColumnName = ""
    @State private var page = 0
    @State private var recordPage = 0
    private let recordPageSize = 50
    private var pagedVisible: [DBRecord] { Array(visible.dropFirst(min(recordPage, max(0, (visible.count - 1) / recordPageSize)) * recordPageSize).prefix(recordPageSize)) }
    private var recordPageCount: Int { max(1, (visible.count + recordPageSize - 1) / recordPageSize) }
    private var recordPager: some View {
        HStack(spacing: 10) {
            Spacer()
            Button { recordPage = max(0, recordPage - 1) } label: { Label("Previous", systemImage: "chevron.left") }.disabled(recordPage == 0)
            Text("Page \(min(recordPage, recordPageCount - 1) + 1) of \(recordPageCount) \u{00B7} \(visible.count) items").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            Button { recordPage = min(recordPageCount - 1, recordPage + 1) } label: { Label("Next", systemImage: "chevron.right") }.disabled(recordPage >= recordPageCount - 1)
            Spacer()
        }.controlSize(.small).padding(8)
    }
    @State private var shortcutSearch = ""
    @State private var newCollectionName = ""
    @State private var showNewCollection = false
    @State private var showRenameCollection = false
    @State private var renamedCollection = ""
    @State private var makeSource: DBMakeSource?
    @State private var renameItems: [DBRecord] = []
    @State private var showBulkRename = false
    /// The record tabs show a list or a grid of tiles like Collections.
    @AppStorage("ezmeDatabaseGrid") private var gridView = false

    private let tabs: [(String, String)] = [
        ("Finder", "folder"), ("Organizer", "externaldrive.badge.checkmark"), ("Recent Files", "clock.arrow.circlepath"), ("Contacts", "person.crop.circle"), ("Links", "link"), ("Files", "doc.on.doc"), ("Media", "photo.on.rectangle"),
        ("Tables", "tablecells"), ("Shortcuts", "bolt.fill"), ("File Renamer", "doc.badge.gearshape")
    ]

    private var kind: String { tab == "Contacts" ? "contact" : tab == "Links" ? "link" : tab == "Media" ? "media" : "file" }
    private var isRecordTab: Bool { ["Contacts", "Links", "Files", "Media"].contains(tab) }

    private var visible: [DBRecord] {
        store.records.filter { record in
            record.kind == kind
                && (collectionFilter == "All collections" || record.collection == collectionFilter)
                && (search.trimmingCharacters(in: .whitespaces).isEmpty
                    || [record.title, record.value, record.email, record.company, record.address, record.tags, record.notes, record.collection]
                        .contains { $0.localizedCaseInsensitiveContains(search) })
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if let viewerURL {
                DocumentViewerView(url: viewerURL, onClose: { self.viewerURL = nil }).id(viewerURL)
            } else if tab == "Finder" {
                VStack(alignment: .leading, spacing: 10) {
                    tabBar
                    FinderView().clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.cocoa.opacity(0.12), lineWidth: 0.5))
                }
                .padding(18)
            } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    tabBar
                    if tab == "Organizer" { recentFilesBanner; DatabaseOrganizerView(records: store.records, onOpenViewer: { viewerURL = $0 }, onEdit: { editing = $0 }) }
                    else if isRecordTab { toolbar; recordList }
                    else if tab == "Recent Files" { RecentFilesView() }
                    else if tab == "Tables" { tablesView }
                    else if tab == "Shortcuts" { shortcutsView }
                    else { fileRenamerView }
                    if !store.message.isEmpty {
                        Text(store.message).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
                    }
                }
                .padding(18)
                .frame(maxWidth: 1400, alignment: .leading)
            }
            }
        }
        .background(Butter.butter)
        .environment(\.colorScheme, .light)
        .tint(Butter.coralInk)
        .foregroundStyle(Butter.cocoa)
        .onReceive(NotificationCenter.default.publisher(for: .keydoOpenDocumentViewer)) { note in
            if let path = note.object as? String { viewerURL = URL(fileURLWithPath: path) }
        }
        .sheet(item: $editing) { record in
            DBRecordEditor(record: record, collections: store.collections) { saved in store.upsert(saved); editing = nil } onCancel: { editing = nil }
        }
        .sheet(isPresented: $showPasteLinks) { pasteLinksSheet }
        .sheet(item: $makeSource) { source in
            DBMakeShortcutsSheet(source: source) { clips, collection in
                onMakeShortcuts(clips, collection)
                store.message = "Created \(clips.count) shortcuts in \"\(collection)\"."
                selection = []
            }
        }
        .sheet(isPresented: $showBulkRename) {
            DBBulkRenameSheet(records: renameItems) { names, onDisk in applyRename(names, onDisk: onDisk) }
        }
        .alert("Rename collection", isPresented: $showRenameCollection) {
            TextField("Collection name", text: $renamedCollection)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let name = renamedCollection.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty, name != collectionFilter { store.renameCollection(from: collectionFilter, to: name); collectionFilter = name }
            }
        } message: { Text("Everything inside moves to the new name.") }
        .alert("New collection", isPresented: $showNewCollection) {
            TextField("Collection name", text: $newCollectionName)
            Button("Cancel", role: .cancel) {}
            Button("Create and move") {
                let name = newCollectionName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { store.move(ids: selection, to: name); selection = [] }
            }
        } message: { Text("Selected items move into this collection.") }
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            guard tab == "Files" || tab == "Media" else { return false }
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { _ = store.addFiles([url], collection: currentCollection, kind: kind) } }
                }
            }
            return true
        }
    }

    /// The ticked rows, or every row in the list when none are ticked.
    private var targetRecords: [DBRecord] {
        selection.isEmpty ? visible : store.records.filter { selection.contains($0.id) && $0.kind == kind }
    }

    private func applyRename(_ names: [String: String], onDisk: Bool) {
        var renamedFiles = 0, failed = 0
        for index in store.records.indices {
            guard let newName = names[store.records[index].id], !newName.isEmpty, newName != store.records[index].title else { continue }
            if onDisk && store.records[index].isFileLike {
                let source = URL(fileURLWithPath: store.records[index].value)
                let destination = source.deletingLastPathComponent().appendingPathComponent(newName)
                if FileManager.default.fileExists(atPath: destination.path) || (try? FileManager.default.moveItem(at: source, to: destination)) == nil {
                    failed += 1; continue
                }
                store.records[index].value = destination.standardizedFileURL.path
                renamedFiles += 1
            }
            store.records[index].title = newName
        }
        store.save()
        store.message = "Renamed \(names.count) row(s)" + (onDisk ? ", \(renamedFiles) file(s) on your Mac" : "") + (failed > 0 ? ". \(failed) file(s) were skipped because the new name already exists or the file is missing." : ".")
    }

    private var currentCollection: String { collectionFilter == "All collections" ? "General" : collectionFilter }

    private var header: some View {
        KeyDoSlimHeader(symbol: "folder.fill", title: "My Files",
                        subtitle: "Browse every folder on your Mac like Finder, and organize, search and analyze your files, contacts, links and tables. Open PDF and Word documents with notes and highlights.",
                        eyebrow: "Your personal library") {
            Text("\(store.records.count) saved \u{00B7} \(store.tables.count) tables")
        }
    }

    /// Recent Files used to hide in the tab row, so the Organizer says where it is.
    private var recentFilesBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "clock.arrow.circlepath").font(.title2).foregroundStyle(Butter.coralInk)
            VStack(alignment: .leading, spacing: 2) {
                Text("Files you opened or downloaded lately").font(ZervaFonts.text(14, .semibold))
                Text("See them in one list, add tags and tick them off as a daily task.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            }
            Spacer()
            Button("Open Recent Files") { tab = "Recent Files"; selection = []; search = ""; openTableID = nil; page = 0 }
                .buttonStyle(.kdProminent).tint(Butter.coralInk)
        }
        .padding(12)
        .background(Butter.coralInk.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    @Namespace private var kdTabNS

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(tabs, id: \.0) { item in
                    Button {
                        withAnimation(KDMotion.glide) { tab = item.0 }
                        selection = []; search = ""; openTableID = nil; page = 0
                    } label: {
                        VStack(spacing: 7) {
                            Label(item.0, systemImage: item.1)
                                .font(.system(size: 13, weight: tab == item.0 ? .semibold : .medium))
                                .lineLimit(1).fixedSize()
                                .foregroundStyle(tab == item.0 ? Butter.coralInk : Butter.cocoa.opacity(0.7))
                                .frame(height: 20)
                                .padding(.horizontal, 10).padding(.top, 6)
                            ZStack {
                                Rectangle().fill(Color.clear).frame(height: 2)
                                if tab == item.0 {
                                    Rectangle().fill(Butter.coralInk).frame(height: 2).matchedGeometryEffect(id: "kdTabUnderline", in: kdTabNS)
                                }
                            }
                        }
                    }
                    .buttonStyle(.kdPress)
                }
            }
            .overlay(alignment: .bottom) { Rectangle().fill(Butter.cocoa.opacity(0.1)).frame(height: 0.5) }
        }
        .voiceChoices("Tab", options: tabs.map { $0.0 }, selected: tabs.firstIndex { $0.0 == tab }) { position in
            guard position >= 0, position < tabs.count else { return }
            tab = tabs[position].0; selection = []; search = ""; openTableID = nil; page = 0
        }
    }

    // MARK: Contacts, links, files

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                MerlinBar(text: $search, placeholder: "Search \(tab.lowercased())…", showsBadge: false)
                Picker("", selection: $collectionFilter) {
                    Text("All collections").tag("All collections")
                    ForEach(store.collections, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().frame(width: 190)
                if collectionFilter != "All collections", collectionFilter != "General" {
                    Button { renamedCollection = collectionFilter; showRenameCollection = true } label: { Label("Rename", systemImage: "pencil") }
                        .help("Rename this collection")
                }
                KDSegmentedPicker(selection: $gridView, options: [KDSegmentOption(value: false, title: "", icon: "list.bullet"), KDSegmentOption(value: true, title: "", icon: "square.grid.2x2")]).labelsHidden().frame(minWidth: 84).help("List or grid")
            }
            HStack(spacing: 8) {
                Button { editing = DBRecord(kind: kind, title: "", value: "", collection: currentCollection) } label: { Label("Add", systemImage: "plus") }
                    .buttonStyle(.kdProminent).tint(Butter.coralInk)
                if tab == "Contacts" {
                    Button { importContacts() } label: { Label("Import VCF or CSV", systemImage: "square.and.arrow.down") }.buttonStyle(.kdBordered)
                    Button { importMacContacts() } label: { Label("From Mac Contacts", systemImage: "person.crop.circle.badge.checkmark") }.buttonStyle(.kdBordered)
                        .help("Reads the Contacts app on this Mac. Google contacts are included once your Google account is added in System Settings, Internet Accounts, with Contacts turned on.")
                    Button { importContacts(linkedIn: true) } label: { Label("LinkedIn export", systemImage: "person.2.badge.plus") }.buttonStyle(.kdBordered)
                        .help("Upload the ZIP or Connections.csv you get from LinkedIn (Settings, Data privacy, Get a copy of your data)")
                }
                if tab == "Links" {
                    Button { pasteText = ""; showPasteLinks = true } label: { Label("Paste links", systemImage: "doc.on.clipboard") }.buttonStyle(.kdBordered)
                    Button { importLinksCSV() } label: { Label("Import CSV", systemImage: "square.and.arrow.down") }.buttonStyle(.kdBordered)
                }
                if tab == "Media" {
                    Button { chooseFiles(media: true) } label: { Label("Add photos, videos, audio", systemImage: "photo.badge.plus") }.buttonStyle(.kdBordered)
                    Button { checkFiles() } label: { Label("Check links", systemImage: "checkmark.seal") }.buttonStyle(.kdBordered)
                }
                if tab == "Files" {
                    Button { chooseFiles() } label: { Label("Add files", systemImage: "doc.badge.plus") }.buttonStyle(.kdBordered)
                    Button { checkFiles() } label: { Label("Check links", systemImage: "checkmark.seal") }.buttonStyle(.kdBordered)
                }
                Button { makeSource = DBMakeSource(kind: kind, records: targetRecords) } label: { Label(selection.isEmpty ? "Make shortcuts (all \(visible.count))" : "Make shortcuts (\(targetRecords.count))", systemImage: "bolt.fill") }
                    .buttonStyle(.kdBordered).disabled(targetRecords.isEmpty).help("Turn these rows into shortcuts in one click. Choose the collection name in the next step.")
                Button { renameItems = targetRecords; showBulkRename = true } label: { Label("Bulk rename", systemImage: "textformat.abc") }
                    .buttonStyle(.kdBordered).disabled(targetRecords.isEmpty).help("Add a prefix or suffix, or find and replace, in the names of the selected rows")
                Button { exportCSV() } label: { Label("Export CSV", systemImage: "square.and.arrow.up") }.buttonStyle(.kdBordered).disabled(visible.isEmpty)
                Spacer()
                if !selection.isEmpty {
                    Text("\(selection.count) selected").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
                    Menu {
                        ForEach(store.collections, id: \.self) { name in Button(name) { store.move(ids: selection, to: name); selection = [] } }
                        Divider()
                        Button("New collection…") { newCollectionName = ""; showNewCollection = true }
                    } label: { Label("Move to", systemImage: "folder") }
                    Button(role: .destructive) { store.remove(ids: selection); selection = [] } label: { Label("Delete", systemImage: "trash") }
                }
            }
            if tab == "Files" || tab == "Media" { Text("Drop \(tab == "Media" ? "photos, videos or audio" : "files") here to save a direct link to them. The file stays where it is.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted) }
        }
    }

    private var recordList: some View {
        VStack(spacing: 0) {
            if visible.isEmpty {
                KeyDoEmptyState(emptyTitle, systemImage: tabs.first { $0.0 == tab }?.1 ?? "tray", description: Text(emptyHint))
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else if gridView {
                HStack {
                    Toggle("", isOn: Binding(get: { !visible.isEmpty && visible.allSatisfy { selection.contains($0.id) } },
                                             set: { on in if on { selection.formUnion(visible.map { $0.id }) } else { selection.subtract(visible.map { $0.id }) } }))
                        .toggleStyle(.checkbox).labelsHidden()
                    Text("\(visible.count) \(tab.lowercased())").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.inkMuted)
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                Divider()
                DBGridView(records: pagedVisible, selection: $selection, collections: store.collections,
                           onEdit: { editing = $0 },
                           onRename: { record, name in var changed = record; changed.title = name; store.upsert(changed) },
                           onShortcut: { makeSource = DBMakeSource(kind: $0.kind, records: [$0]) },
                           onMove: { record, name in store.move(ids: [record.id], to: name) },
                           onDelete: { store.remove(ids: [$0.id]); selection.remove($0.id) },
                           onOpenDocument: { viewerURL = $0 },
                           onCopy: { copy($0) })
                    .padding(10)
                if visible.count > recordPageSize { recordPager }
            } else {
                HStack {
                    Toggle("", isOn: Binding(get: { !visible.isEmpty && visible.allSatisfy { selection.contains($0.id) } },
                                             set: { on in if on { selection.formUnion(visible.map { $0.id }) } else { selection.subtract(visible.map { $0.id }) } }))
                        .toggleStyle(.checkbox).labelsHidden()
                    Text("\(visible.count) \(tab.lowercased())").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.inkMuted)
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                Divider()
                LazyVStack(spacing: 0) {
                    ForEach(pagedVisible) { record in
                        recordRow(record)
                        Divider()
                    }
                }
                if visible.count > recordPageSize { recordPager }
            }
        }
        .background(Butter.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Butter.honey, lineWidth: 1))
        .onChange(of: tab) { _ in recordPage = 0 }
        .onChange(of: search) { _ in recordPage = 0 }
    }

    private var emptyTitle: String { "No \(tab.lowercased()) yet" }
    private var emptyHint: String {
        switch tab {
        case "Contacts": return "Add a contact or import a VCF or CSV file from Google Contacts, Zoho or your phone."
        case "Links": return "Add a link, paste a list of links, or import a CSV."
        case "Media": return "Add photos, videos or audio, or drop them here, to keep direct links with a preview."
        default: return "Add files or drop them here to keep direct links to them."
        }
    }

    private func recordRow(_ record: DBRecord) -> some View {
        let missing = record.isFileLike && !FileManager.default.fileExists(atPath: record.value)
        return HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: Binding(get: { selection.contains(record.id) }, set: { on in if on { selection.insert(record.id) } else { selection.remove(record.id) } }))
                .toggleStyle(.checkbox).labelsHidden().padding(.top, 2)
            if record.kind == "media", !missing {
                DBMediaThumb(path: record.value).padding(.top, 1)
            } else {
                if record.kind == "contact", let photo = record.photo, FileManager.default.fileExists(atPath: photo) {
                    KDFileImage(path: photo, maxPixel: 120) { Circle().fill(Butter.butter) }
                        .frame(width: 34, height: 34).clipShape(Circle())
                        .overlay(Circle().stroke(Butter.coralInk.opacity(0.35), lineWidth: 1))
                } else {
                    if record.kind == "link" {
                        WebsiteIcon(url: record.value, title: record.title, size: 24).padding(.top, 1)
                    } else {
                        Image(systemName: record.kind == "contact" ? "person.crop.circle" : (missing ? "exclamationmark.triangle.fill" : "doc"))
                            .foregroundStyle(missing ? Butter.coral : Butter.coralInk).frame(width: 22).padding(.top, 2)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(record.title.isEmpty ? "Untitled" : record.title).font(ZervaFonts.text(14, .semibold)).lineLimit(1)
                Text(record.value).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1).truncationMode(.middle)
                if record.kind == "contact" {
                    let extra = [record.email, record.company, record.address, record.notes].filter { !$0.isEmpty }.joined(separator: "  ·  ")
                    if !extra.isEmpty { Text(extra).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1) }
                }
                if missing { Text("File not found at this path. It may have been moved or renamed.").font(ZervaFonts.text(12)).foregroundStyle(Butter.burnt) }
                HStack(spacing: 6) {
                    Text(record.collection).font(ZervaFonts.text(12, .bold)).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Butter.butter, in: Capsule())
                    if !record.tags.isEmpty { Text(record.tags).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1) }
                }
            }
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                if record.kind == "link", let url = URL(string: record.value) {
                    iconButton("safari", "Open link") { NSWorkspace.shared.open(url) }
                    iconButton("doc.on.doc", "Copy link") { copy(record.value) }
                }
                if record.isFileLike {
                    if DocText.isViewable(record.value) {
                        iconButton("doc.richtext", "Open in the KeyDo Document Viewer") { viewerURL = URL(fileURLWithPath: record.value) }.disabled(missing)
                    }
                    iconButton("arrow.up.forward.app", "Open file") { NSWorkspace.shared.open(URL(fileURLWithPath: record.value)) }.disabled(missing)
                    iconButton("folder", "Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: record.value)]) }.disabled(missing)
                    iconButton("doc.on.doc", "Copy path") { copy(record.value) }
                }
                if record.kind == "contact" {
                    iconButton("doc.on.doc", "Copy mobile number") { copy(record.value) }.disabled(record.value.isEmpty)
                    if !record.email.isEmpty { iconButton("envelope", "Copy email") { copy(record.email) } }
                }
                iconButton("pencil", "Edit") { editing = record }
                iconButton("trash", "Delete") { store.remove(ids: [record.id]); selection.remove(record.id) }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
    }

    private func iconButton(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 24, height: 24) }
            .buttonStyle(.kdBordered).controlSize(.small).help(help)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        store.message = "Copied."
    }

    // MARK: Actions

    private func importMacContacts() {
        store.message = "Reading Mac Contacts…"
        Task { @MainActor in
            do {
                let contacts = try await MacContacts.fetch()
                let folder = attachmentDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("EzMeDev/Attachments", isDirectory: true)
                let added = store.addContactsDetailed(contacts, collection: currentCollection, photoDirectory: folder)
                // A shortcut for each picture: yogesh.pic, then yogeshs.pic if that is taken, then a number.
                var taken = Set(clips.map { $0.key.lowercased() })
                var picClips: [Clip] = []
                for item in added {
                    guard let path = item.record.photo else { continue }
                    let key = ContactPicKeys.key(first: item.contact.first, last: item.contact.last, full: item.contact.displayName, taken: &taken)
                    picClips.append(Clip(key: key, name: item.contact.displayName + " · Picture", text: "", group: "Contacts", files: [path], directMediaPaste: true,
                                         keywords: [item.contact.displayName, item.contact.company, item.contact.email].filter { !$0.isEmpty }.joined(separator: " ")))
                }
                if !picClips.isEmpty { onMakeShortcuts(picClips, "Contacts") }
                store.message = "Read \(contacts.count) contact(s) from Mac Contacts and added \(added.count) (\(picClips.count) with a picture, saved as shortcuts like \(picClips.first?.key ?? "/name.pic")). \(contacts.count - added.count) already saved."
            } catch { store.message = error.localizedDescription }
        }
    }

    private func importContacts(linkedIn: Bool = false) {
        let panel = NSOpenPanel()
        panel.title = linkedIn ? "Choose your LinkedIn export (ZIP or Connections.csv)" : "Choose a VCF or CSV contacts file"
        panel.allowedContentTypes = linkedIn ? [.zip, .commaSeparatedText, .plainText] : [UTType(filenameExtension: "vcf") ?? .data, .commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        var total = 0, found = 0
        for url in panel.urls {
            do {
                let contacts = try EzContactImport.parse(url: url)
                found += contacts.count
                total += store.addContacts(contacts, collection: currentCollection)
            } catch { store.message = "Could not read \(url.lastPathComponent): \(error.localizedDescription)"; return }
        }
        store.message = "Added \(total) contact(s). \(found - total) already saved or without a name."
    }

    private func openImported(_ table: TableImport.Table, name: String, source: String) {
        store.addTable(DBTable(name: name, headers: table.headers, rows: table.rows, collection: currentCollection))
        openTableID = store.tables.first?.id
        page = 0
        store.message = "Built a table with \(table.rows.count) rows and \(table.headers.count) columns from the \(source). Check the headers and fix any misread cells."
    }

    private func importTableFromPicture() {
        let panel = NSOpenPanel()
        panel.title = "Choose a picture of a table, or a saved web page"
        panel.allowedContentTypes = [.image, .html, .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.message = "Reading \(url.lastPathComponent)…"
        Task { @MainActor in
            if let table = await TableImport.fromFile(url) {
                openImported(table, name: (url.lastPathComponent as NSString).deletingPathExtension, source: url.pathExtension.lowercased().hasPrefix("htm") ? "page" : "picture")
            } else {
                store.message = "No table found in that file. Try a sharper picture, crop to just the table, or paste the table instead."
            }
        }
    }

    private func pasteTable() {
        store.message = "Reading the clipboard…"
        Task { @MainActor in
            if let found = await TableImport.fromClipboard() {
                openImported(found.table, name: "Pasted table", source: found.source)
            } else {
                store.message = "The clipboard has no table. Copy a table from a web page or sheet, or take a screenshot of it, then try again."
            }
        }
    }

    private func importLinksCSV() {
        let panel = NSOpenPanel()
        panel.title = "Choose a CSV of links"
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let table = try EzContactImport.readTable(url: url)
            let lower = table.headers.map { $0.lowercased() }
            let urlColumn = lower.firstIndex { $0.contains("url") || $0.contains("link") || $0.contains("website") } ?? 0
            let titleColumn = lower.firstIndex { $0.contains("title") || $0.contains("name") }
            let items = table.rows.map { row -> (title: String, url: String) in
                (title: titleColumn.flatMap { $0 < row.count ? row[$0] : nil } ?? "", url: urlColumn < row.count ? row[urlColumn] : "")
            }
            store.message = "Added \(store.addLinks(items, collection: currentCollection)) link(s)."
        } catch { store.message = "Could not read that file: \(error.localizedDescription)" }
    }

    private func chooseFiles(media: Bool = false) {
        let panel = NSOpenPanel()
        panel.title = media ? "Choose photos, videos or audio to link" : "Choose files or folders to link"
        panel.canChooseFiles = true
        panel.canChooseDirectories = !media
        if media { panel.allowedContentTypes = [.image, .movie, .audio] }
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        store.message = "Added \(store.addFiles(panel.urls, collection: currentCollection, kind: media ? "media" : "file")) \(media ? "media" : "file") link(s)."
    }

    private func checkFiles() {
        let files = store.records.filter { $0.isFileLike }
        let missing = files.filter { !FileManager.default.fileExists(atPath: $0.value) }
        store.message = missing.isEmpty ? "All \(files.count) file links work." : "\(missing.count) of \(files.count) file links point to a missing file (marked with a warning)."
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "MyDatabase-\(tab).csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = store.csv(for: kind, records: visible)
        do { try text.write(to: url, atomically: true, encoding: .utf8); store.message = "Exported \(visible.count) rows." }
        catch { store.message = "Could not save: \(error.localizedDescription)" }
    }

    private var pasteLinksSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Paste links").font(ZervaFonts.text(17, .bold))
            Text("One link per line. To name a link, write the name, then a | sign, then the link. Example: Our site | ezyourlife.com")
                .font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            TextEditor(text: $pasteText).font(ZervaFonts.text(13)).frame(minWidth: 460, minHeight: 220)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            HStack {
                Spacer()
                Button("Cancel") { showPasteLinks = false }
                Button("Add links") {
                    let items = pasteText.split(whereSeparator: \.isNewline).map { line -> (title: String, url: String) in
                        let parts = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                        return parts.count == 2 ? (title: parts[0], url: parts[1]) : (title: "", url: parts.first ?? "")
                    }
                    store.message = "Added \(store.addLinks(items, collection: currentCollection)) link(s)."
                    showPasteLinks = false
                }.buttonStyle(.kdProminent).tint(Butter.coralInk)
            }
        }
        .padding(20)
    }

    // MARK: Tables

    private var tablesView: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let id = openTableID, let table = store.tables.first(where: { $0.id == id }) {
                tableEditor(table)
            } else {
                HStack(spacing: 8) {
                    Button { importTable() } label: { Label("Upload CSV", systemImage: "square.and.arrow.down") }.buttonStyle(.kdProminent).tint(Butter.coralInk)
                    Button { importTableFromPicture() } label: { Label("From picture or HTML", systemImage: "text.viewfinder") }.buttonStyle(.kdBordered)
                        .help("Upload a screenshot or photo of a table, or a saved web page (.html). KeyDo reads the text and builds the rows.")
                    Button { pasteTable() } label: { Label("Paste table", systemImage: "doc.on.clipboard") }.buttonStyle(.kdBordered)
                        .help("Paste a table copied from a web page or sheet, or a screenshot on the clipboard")
                    Button {
                        store.addTable(DBTable(name: "New table", headers: ["Name", "Details"], rows: [["", ""]]))
                        openTableID = store.tables.first?.id
                    } label: { Label("New table", systemImage: "plus") }.buttonStyle(.kdBordered)
                    Spacer()
                }
                if store.tables.isEmpty {
                    KeyDoEmptyState("No tables yet", systemImage: "tablecells", description: Text("Upload a CSV file of your data, products or customers. You can edit it here and export it again."))
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    ForEach(store.tables) { table in
                        HStack(spacing: 12) {
                            Image(systemName: "tablecells").foregroundStyle(Butter.coralInk)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(table.name).font(ZervaFonts.text(14, .semibold))
                                Text("\(table.rows.count) rows · \(table.headers.count) columns · \(table.headers.prefix(4).joined(separator: ", "))")
                                    .font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                            }
                            Spacer()
                            Button { makeSource = DBMakeSource(kind: "table", table: table) } label: { Label("Make shortcuts", systemImage: "bolt.fill") }.buttonStyle(.kdBordered)
                            Button("Open") { openTableID = table.id; page = 0 }.buttonStyle(.kdBordered)
                            Button(role: .destructive) { store.removeTable(table.id) } label: { Image(systemName: "trash") }.buttonStyle(.kdBordered)
                        }
                        .padding(12)
                        .background(Butter.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Butter.honey, lineWidth: 1))
                    }
                }
            }
        }
    }

    private func tableEditor(_ table: DBTable) -> some View {
        let pageSize = 50
        let start = min(page * pageSize, max(0, table.rows.count - 1))
        let end = min(start + pageSize, table.rows.count)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button { store.save(); openTableID = nil } label: { Label("All tables", systemImage: "chevron.left") }.buttonStyle(.kdBordered)
                TextField("Table name", text: Binding(get: { table.name }, set: { store.renameTable(table.id, to: $0) })).textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                Button { store.addRow(table: table.id); page = max(0, (table.rows.count) / pageSize) } label: { Label("Add row", systemImage: "plus") }.buttonStyle(.kdBordered)
                TextField("New column", text: $newColumnName).textFieldStyle(.roundedBorder).frame(width: 130)
                Button {
                    let name = newColumnName.trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { store.addColumn(table: table.id, name: name); newColumnName = "" }
                } label: { Label("Add column", systemImage: "plus.rectangle.on.rectangle") }.buttonStyle(.kdBordered)
                Button { exportTable(table) } label: { Label("Export CSV", systemImage: "square.and.arrow.up") }.buttonStyle(.kdBordered)
                Button { makeSource = DBMakeSource(kind: "table", table: table) } label: { Label("Make shortcuts", systemImage: "bolt.fill") }.buttonStyle(.kdBordered)
                Spacer()
            }
            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text("").frame(width: 30)
                        ForEach(Array(table.headers.enumerated()), id: \.offset) { _, header in
                            Text(header).font(ZervaFonts.text(12, .bold)).lineLimit(1).frame(width: 170, alignment: .leading).padding(.horizontal, 6)
                        }
                    }
                    ForEach(start..<end, id: \.self) { row in
                        HStack(spacing: 4) {
                            Button { store.removeRow(table: table.id, row: row) } label: { Image(systemName: "minus.circle").foregroundStyle(.red.opacity(0.7)) }
                                .buttonStyle(.kdPress).frame(width: 30).help("Delete this row")
                            ForEach(0..<table.headers.count, id: \.self) { column in
                                TextField("", text: Binding(
                                    get: { row < table.rows.count && column < table.rows[row].count ? table.rows[row][column] : "" },
                                    set: { store.setCell(table: table.id, row: row, column: column, value: $0) }))
                                    .textFieldStyle(.roundedBorder).frame(width: 170)
                            }
                        }
                    }
                }
                .padding(4)
            }
            .frame(minHeight: 260, maxHeight: 520)
            HStack {
                Text(table.rows.isEmpty ? "No rows" : "Rows \(start + 1)–\(end) of \(table.rows.count)").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
                Spacer()
                Button { page = max(0, page - 1) } label: { Image(systemName: "chevron.left") }.disabled(page == 0)
                Button { page += 1 } label: { Image(systemName: "chevron.right") }.disabled(end >= table.rows.count)
            }
        }
        .onDisappear { store.save() }
    }

    private func importTable() {
        let panel = NSOpenPanel()
        panel.title = "Choose a CSV file"
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            store.message = "That file could not be read as text."; return
        }
        let rows = EzContactImport.csvRows(text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text)
        guard let header = rows.first, !header.isEmpty else { store.message = "That file is empty."; return }
        let headers = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let body = rows.dropFirst().map { row in (0..<headers.count).map { $0 < row.count ? row[$0] : "" } }
        let table = DBTable(name: url.deletingPathExtension().lastPathComponent, headers: headers, rows: Array(body), collection: currentCollection)
        store.addTable(table)
        store.message = "Uploaded \(body.count) rows into \"\(table.name)\"."
    }

    private func exportTable(_ table: DBTable) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = table.name + ".csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.csv(for: table).write(to: url, atomically: true, encoding: .utf8); store.message = "Exported \(table.rows.count) rows." }
        catch { store.message = "Could not save: \(error.localizedDescription)" }
    }

    // MARK: Shortcuts

    private var shortcutsView: some View {
        let matches = clips.filter { clip in
            shortcutSearch.trimmingCharacters(in: .whitespaces).isEmpty
                || [clip.key, clip.name, clip.group, clip.text, clip.searchWords].contains { $0.localizedCaseInsensitiveContains(shortcutSearch) }
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                MerlinBar(text: $shortcutSearch, placeholder: "Search your shortcuts…", showsBadge: false)
                Button { copyShortcutsToTable(clips) } label: { Label("Copy all to a table", systemImage: "tablecells.badge.ellipsis") }.buttonStyle(.kdBordered)
                    .help("Makes an editable table with code, collection, text and search words")
                Button { onOpenShortcuts("") } label: { Label("Open My shortcuts", systemImage: "arrow.up.forward.app") }.buttonStyle(.kdBordered)
            }
            Text("\(matches.count) of \(clips.count) shortcuts. Edit opens the shortcut where you rename, change text or move it. Nothing is changed from this list.")
                .font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            LazyVStack(spacing: 0) {
                ForEach(matches.prefix(300)) { clip in
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(displayTrigger(clip.key)).font(.system(size: 13, weight: .semibold, design: .monospaced))
                            Text(clip.text.replacingOccurrences(of: "\n", with: " ")).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(2)
                            Text(clip.allGroups.joined(separator: ", ")).font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.coralInk)
                        }
                        Spacer()
                        Button { onOpenShortcuts(clip.key) } label: { Image(systemName: "pencil").frame(width: 24, height: 24) }
                            .buttonStyle(.kdBordered).controlSize(.small).help("Edit this shortcut")
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    Divider()
                }
            }
            .background(Butter.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Butter.honey, lineWidth: 1))
            if matches.count > 300 { Text("Showing the first 300. Use search to narrow the list.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted) }
        }
    }

    private func copyShortcutsToTable(_ list: [Clip]) {
        let rows = list.map { [displayTrigger($0.key), $0.allGroups.joined(separator: "; "), $0.text, $0.keywords ?? ""] }
        store.addTable(DBTable(name: "Shortcuts copy", headers: ["Code", "Collections", "Text", "Search words"], rows: rows))
        tab = "Tables"
        openTableID = store.tables.first?.id
        store.message = "Copied \(rows.count) shortcuts into a table. This is a copy for organizing and export."
    }

    // MARK: File Renamer

    private var fileRenamerView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Files you rename here keep their saved links in the Files tab.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            FileRenamerView(onRenamed: { pairs in store.filesRenamed(pairs) })
        }
    }
}

// MARK: - Edit sheet

struct DBRecordEditor: View {
    @State var record: DBRecord
    var collections: [String]
    var onSave: (DBRecord) -> Void
    var onCancel: () -> Void

    private var valueLabel: String { record.kind == "contact" ? "Mobile number" : record.kind == "link" ? "Web address" : "File path" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(record.title.isEmpty ? "New \(record.kind)" : "Edit \(record.kind)").font(ZervaFonts.text(17, .bold))
            field(record.kind == "contact" ? "Name" : "Title", $record.title)
            field(valueLabel, $record.value)
            if record.kind == "contact" {
                field("Email", $record.email)
                field("Company", $record.company)
                field("Address", $record.address)
            }
            HStack {
                Text("Collection").font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.inkMuted).frame(width: 90, alignment: .leading)
                TextField("General", text: $record.collection).textFieldStyle(.roundedBorder)
                Menu {
                    ForEach(collections, id: \.self) { name in Button(name) { record.collection = name } }
                } label: { Image(systemName: "chevron.down.circle") }.menuStyle(.borderlessButton).frame(width: 30)
            }
            field("Tags", $record.tags)
            VStack(alignment: .leading, spacing: 4) {
                Text("Notes").font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.inkMuted)
                TextEditor(text: $record.notes).font(ZervaFonts.text(13)).frame(height: 70).overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            }
            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                Button("Save") {
                    var saved = record
                    saved.collection = saved.collection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "General" : saved.collection.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSave(saved)
                }
                .buttonStyle(.kdProminent).tint(Butter.coralInk)
                .disabled(record.title.trimmingCharacters(in: .whitespaces).isEmpty && record.value.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20).frame(width: 460)
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(label).font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.inkMuted).frame(width: 90, alignment: .leading)
            TextField(label, text: text).textFieldStyle(.roundedBorder)
        }
    }
}

// MARK: - Make shortcuts from MyDatabase

struct DBMakeSource: Identifiable {
    let id = UUID()
    var kind: String            // "contact", "link", "file" or "table"
    var records: [DBRecord] = []
    var table: DBTable?
}

private func dbSlug(_ value: String, limit: Int = 18) -> String {
    let cleaned = String(String.UnicodeScalarView(value.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }))
    return String(cleaned.prefix(limit))
}

/// One click turns the chosen rows into shortcuts. The collection name is filled in and can be changed for all rows.
struct DBMakeShortcutsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let source: DBMakeSource
    var onCreate: ([Clip], String) -> Void

    @State private var collection: String
    @State private var prefix = ""
    @State private var suffix = ""
    @State private var style: EzContactCodeStyle = .firstOnly
    @State private var fields: Set<EzContactField> = [.mobile, .email, .pic]
    @State private var nameColumn = 0
    @State private var columns = Set<Int>()
    @State private var shortWords = false
    @State private var wordStyle = "name"

    init(source: DBMakeSource, onCreate: @escaping ([Clip], String) -> Void) {
        self.source = source
        self.onCreate = onCreate
        let defaultName: String
        switch source.kind {
        case "contact": defaultName = "Contacts"
        case "link": defaultName = "Links"
        case "file": defaultName = "Files"
        case "media": defaultName = "Media"
        default: defaultName = source.table?.name ?? "Table"
        }
        _collection = State(initialValue: defaultName)
        if let table = source.table { _columns = State(initialValue: Set(0..<table.headers.count)) }
    }

    private var count: Int { source.table?.rows.count ?? source.records.count }

    private func decorate(_ clips: [Clip]) -> [Clip] {
        let pre = dbSlug(prefix, limit: 12), suf = dbSlug(suffix, limit: 12)
        let group = collection.trimmingCharacters(in: .whitespacesAndNewlines)
        return clips.map { clip in
            var copy = clip
            var key = clip.key.hasPrefix("/") ? String(clip.key.dropFirst()) : clip.key
            key = pre + key
            if !suf.isEmpty { key += "." + suf }
            copy.key = "/" + key
            copy.group = group.isEmpty ? clip.group : group
            return copy
        }
    }

    /// The first part of a code for a link or file, built the way the person chose.
    private func wordStem(for record: DBRecord) -> String {
        let title = record.title.isEmpty ? record.value : (record.isFileLike ? (record.title as NSString).deletingPathExtension : record.title)
        let words = title.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { dbSlug(String($0), limit: 30) }.filter { !$0.isEmpty }
        switch wordStyle {
        case "short": return String(words.map { String($0.prefix(3)) }.joined().prefix(18))
        case "initials": return String(words.map { String($0.prefix(1)) }.joined().prefix(10))
        case "firstword": return words.first.map { String($0.prefix(18)) } ?? ""
        case "domain":
            if let host = URL(string: record.value)?.host {
                let parts = host.lowercased().replacingOccurrences(of: "www.", with: "").split(separator: ".").map(String.init)
                return dbSlug(parts.count >= 2 ? parts[parts.count - 2] : (parts.first ?? ""))
            }
            return dbSlug(title)
        default: return dbSlug(title)
        }
    }

    private func build() -> [Clip] {
        let group = collection.trimmingCharacters(in: .whitespacesAndNewlines)
        switch source.kind {
        case "contact":
            let contacts = source.records.map { record -> EzContact in
                let n = ContactNames.normalize(first: "", last: "", full: record.title)
                var contact = EzContact(first: n.first, last: n.last, full: n.full,
                                        mobile: record.value, email: record.email, address: record.address, company: record.company)
                contact.photoPath = record.photo
                return contact
            }
            return decorate(EzContactImport.shortcuts(for: contacts, style: style, fields: fields, group: group))
        case "table":
            guard let table = source.table, !columns.isEmpty else { return [] }
            return decorate(EzContactImport.tableShortcuts(headers: table.headers, rows: table.rows, nameColumn: nameColumn, columns: columns, shortWords: shortWords, group: group, note: ""))
        default:
            var stems = Set<String>()
            var clips: [Clip] = []
            for record in source.records {
                var stem = wordStem(for: record)
                if stem.isEmpty { stem = record.kind }
                let base = stem
                var number = 2
                while stems.contains(stem) { stem = base + String(number); number += 1 }
                stems.insert(stem)
                clips.append(Clip(key: "/" + stem, name: record.title, text: record.value, group: group,
                                  keywords: [record.tags, record.notes, record.title].filter { !$0.isEmpty }.joined(separator: " ")))
            }
            return decorate(clips)
        }
    }

    var body: some View {
        let preview = build()
        return VStack(alignment: .leading, spacing: 12) {
            Text("Make shortcuts").font(KeyDoType.title)
            Text("\(count) row(s) become shortcuts. The collection name below is used for all of them. You can change it.")
                .font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Collection").font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.inkMuted).frame(width: 80, alignment: .leading)
                TextField("Collection name", text: $collection).textFieldStyle(.roundedBorder)
            }
            HStack {
                Text("Prefix").font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.inkMuted).frame(width: 80, alignment: .leading)
                TextField("Before every code, example: acc", text: $prefix).textFieldStyle(.roundedBorder)
                Text("Suffix").font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.inkMuted)
                TextField("After every code, example: pmt", text: $suffix).textFieldStyle(.roundedBorder)
            }
            if source.kind == "contact" {
                Picker("Code from name", selection: $style) { ForEach(EzContactCodeStyle.allCases) { Text($0.title).tag($0) } }
                Text("Shortcuts to make for each person").font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.inkMuted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], alignment: .leading, spacing: 4) {
                    ForEach(EzContactField.allCases) { field in
                        Toggle(field.label, isOn: Binding(get: { fields.contains(field) }, set: { on in if on { fields.insert(field) } else { fields.remove(field) } }))
                            .toggleStyle(.checkbox).font(ZervaFonts.text(12))
                    }
                }
            }
            if let table = source.table {
                Picker("Name column", selection: $nameColumn) { ForEach(Array(table.headers.enumerated()), id: \.offset) { index, header in Text(header).tag(index) } }
                Text("Columns to turn into shortcuts").font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.inkMuted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 6)], alignment: .leading, spacing: 4) {
                    ForEach(Array(table.headers.enumerated()), id: \.offset) { index, header in
                        Toggle(header, isOn: Binding(get: { columns.contains(index) }, set: { on in if on { columns.insert(index) } else { columns.remove(index) } }))
                            .toggleStyle(.checkbox).font(ZervaFonts.text(12))
                    }
                }
                Toggle("Short codes (first 3 letters of each word)", isOn: $shortWords).toggleStyle(.checkbox).font(ZervaFonts.text(12))
            }
            if source.kind == "link" || source.kind == "file" || source.kind == "media" {
                Picker("Code from", selection: $wordStyle) {
                    Text("Full name").tag("name")
                    Text("First 3 letters of each word").tag("short")
                    Text("Initials of the words").tag("initials")
                    Text("First word only").tag("firstword")
                    if source.kind == "link" { Text("Website name (example.com → example)").tag("domain") }
                }
            }
            Divider()
            Text(preview.isEmpty ? "Nothing to create yet. Choose at least one field or column." : "\(preview.count) shortcuts · for example:")
                .font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.inkMuted)
            ForEach(preview.prefix(4)) { clip in
                HStack(spacing: 8) {
                    Text(displayTrigger(clip.key)).font(.system(size: 12, weight: .semibold, design: .monospaced))
                    Text(clip.text.replacingOccurrences(of: "\n", with: " ")).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Create \(preview.count) shortcuts") { onCreate(preview, collection.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() }
                    .buttonStyle(.kdProminent).tint(Butter.coralInk)
                    .disabled(preview.isEmpty || collection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20).frame(width: 560)
    }
}

// MARK: - Bulk rename

struct DBBulkRenameSheet: View {
    @Environment(\.dismiss) private var dismiss
    let records: [DBRecord]
    var onApply: ([String: String], Bool) -> Void   // new names by id, rename files on disk

    @State private var mode = "Add prefix"
    @State private var find = ""
    @State private var replacement = ""
    @State private var renameOnDisk = false
    private let modes = ["Add prefix", "Add suffix", "Replace prefix", "Replace suffix", "Find & replace", "Lowercase", "UPPERCASE", "Title Case", "Spaces to hyphens"]

    private var hasFiles: Bool { records.contains { $0.isFileLike } }

    private func transform(_ value: String) -> String {
        switch mode {
        case "Add prefix": return find + value
        case "Add suffix": return value + find
        case "Replace prefix": return !find.isEmpty && value.hasPrefix(find) ? replacement + value.dropFirst(find.count) : value
        case "Replace suffix": return !find.isEmpty && value.hasSuffix(find) ? String(value.dropLast(find.count)) + replacement : value
        case "Find & replace": return find.isEmpty ? value : value.replacingOccurrences(of: find, with: replacement, options: .caseInsensitive)
        case "Lowercase": return value.lowercased()
        case "UPPERCASE": return value.uppercased()
        case "Title Case": return value.capitalized
        default: return value.split(separator: " ").joined(separator: "-")
        }
    }

    /// Files keep their extension; the rule applies to the name only.
    private func newTitle(_ record: DBRecord) -> String {
        guard record.isFileLike else { return transform(record.title) }
        let ext = (record.title as NSString).pathExtension
        let base = (record.title as NSString).deletingPathExtension
        return transform(base) + (ext.isEmpty ? "" : "." + ext)
    }

    private var needsFind: Bool { ["Add prefix", "Add suffix", "Replace prefix", "Replace suffix", "Find & replace"].contains(mode) }
    private var needsReplacement: Bool { ["Replace prefix", "Replace suffix", "Find & replace"].contains(mode) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Bulk rename").font(KeyDoType.title)
            Text("One rule is applied to the names of all \(records.count) chosen rows.").font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted)
            Picker("Rule", selection: $mode) { ForEach(modes, id: \.self) { Text($0).tag($0) } }
            if needsFind { TextField(mode.hasPrefix("Add") ? "Text to add" : "Find", text: $find).textFieldStyle(.roundedBorder) }
            if needsReplacement { TextField("Replace with", text: $replacement).textFieldStyle(.roundedBorder) }
            if hasFiles {
                Toggle("Also rename the real files on this Mac", isOn: $renameOnDisk).toggleStyle(.checkbox)
                Text(renameOnDisk ? "The files themselves are renamed in their folders. Their extensions stay the same." : "Only the names shown in MyDatabase change. The files on your Mac are not touched.")
                    .font(ZervaFonts.text(12)).foregroundStyle(renameOnDisk ? .orange : .secondary)
            }
            Divider()
            ForEach(records.prefix(5)) { record in
                HStack(spacing: 8) {
                    Text(record.title).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                    Image(systemName: "arrow.right").font(.system(size: 12)).foregroundStyle(Butter.inkMuted)
                    Text(newTitle(record)).font(ZervaFonts.text(12, .semibold)).lineLimit(1)
                }
            }
            if records.count > 5 { Text("and \(records.count - 5) more").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Rename \(records.count)") {
                    var names = [String: String]()
                    for record in records { names[record.id] = newTitle(record) }
                    onApply(names, renameOnDisk && hasFiles)
                    dismiss()
                }
                .buttonStyle(.kdProminent).tint(Butter.coralInk)
                .disabled(needsFind && find.isEmpty)
            }
        }
        .padding(20).frame(width: 500)
    }
}


/// A small preview for a media row: the picture itself, or an icon for video and audio.
struct DBMediaThumb: View {
    var path: String
    @State private var image: NSImage?

    private var ext: String { (path as NSString).pathExtension.lowercased() }
    private var isPicture: Bool { ["jpg", "jpeg", "png", "gif", "heic", "webp", "tiff", "bmp"].contains(ext) }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: isPicture ? "photo" : ["mp3", "m4a", "wav", "aac", "flac"].contains(ext) ? "waveform" : "film")
                    .foregroundStyle(Butter.coralInk)
            }
        }
        .frame(width: 44, height: 44)
        .background(Butter.butter.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: path) {
            guard isPicture else { return }
            let loaded = await Task.detached(priority: .utility) { () -> NSImage? in
                guard let source = NSImage(contentsOfFile: path) ?? KeyDoImageFallback.thumbnail(URL(fileURLWithPath: path), maxPixel: 600) else { return nil }
                let target = NSSize(width: 88, height: 88)
                let thumb = NSImage(size: target)
                thumb.lockFocus()
                source.draw(in: NSRect(origin: .zero, size: target), from: .zero, operation: .copy, fraction: 1)
                thumb.unlockFocus()
                return thumb
            }.value
            image = loaded
        }
    }
}

extension Notification.Name {
    /// Object: the full path of a PDF or Word file to open in the KeyDo Document Viewer.
    static let keydoOpenDocumentViewer = Notification.Name("KeyDoOpenDocumentViewer")
}
