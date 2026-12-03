// EzMeCollectionRecovery.swift
// "Find missing collection": KeyDo keeps each sign-in's data in its own profile folder
// (Application Support/MiniJ/Profiles/<profile>/). A collection saved under another sign-in, or an older copy of the
// data, will not show in the current profile. This scans every profile on this Mac for a collection name,
// shows what it found, and merges it into the profile you are using now. Nothing is deleted from the old copies.

import SwiftUI

struct RecoveredCollection: Identifiable {
    let id = UUID()
    let name: String
    let source: String          // "This profile", "Older data" or the profile folder name
    let clips: [Clip]
    let records: [CollectionRecord]
    let definition: CollectionDefinition?
    let hiddenThere: Bool
    let isCurrent: Bool
}

enum CollectionRecovery {
    private static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MiniJ", isDirectory: true)
    }

    private static func read<T: Decodable>(_ type: T.Type, _ url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        return try? decoder.decode(T.self, from: data)
    }

    /// Words to look for: the typed text, plus common spellings for the two collections the user asked about.
    static func terms(from text: String) -> [String] {
        text.lowercased().split(whereSeparator: { ",;\n".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    @MainActor static func scan(terms: [String], db: DB) -> [RecoveredCollection] {
        guard !terms.isEmpty else { return [] }
        func matches(_ name: String) -> Bool { let l = name.lowercased(); return terms.contains { l.contains($0) } }
        var folders: [(label: String, url: URL, current: Bool)] = []
        let profiles = root.appendingPathComponent("Profiles", isDirectory: true)
        let slugs = (try? FileManager.default.contentsOfDirectory(at: profiles, includingPropertiesForKeys: nil)) ?? []
        for folder in slugs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else { continue }
            folders.append((folder.standardizedFileURL.path == db.dir.standardizedFileURL.path ? "This profile" : "Another sign-in (" + String(folder.lastPathComponent.prefix(6)) + "…)", folder, folder.standardizedFileURL.path == db.dir.standardizedFileURL.path))
        }
        if FileManager.default.fileExists(atPath: root.appendingPathComponent("clips.json").path) { folders.append(("Older data", root, false)) }

        var found: [RecoveredCollection] = []
        for entry in folders {
            let clips = read([Clip].self, entry.url.appendingPathComponent("clips.json")) ?? []
            let records = read([CollectionRecord].self, entry.url.appendingPathComponent("collection-records.json")) ?? []
            let definitions = read([CollectionDefinition].self, entry.url.appendingPathComponent("collection-definitions.json")) ?? []
            let listed = read([String].self, entry.url.appendingPathComponent("collections.json")) ?? []
            let slug = entry.url.lastPathComponent
            let hidden = UserDefaults.standard.stringArray(forKey: "ezmeHiddenCollections." + slug) ?? (entry.current ? db.hiddenCollections : [])
            var names = Set<String>()
            for clip in clips { for group in clip.allGroups where matches(group) { names.insert(group) } }
            for record in records where matches(record.collection) { names.insert(record.collection) }
            for definition in definitions where matches(definition.name) { names.insert(definition.name) }
            for name in listed where matches(name) { names.insert(name) }
            for name in hidden where matches(name) { names.insert(name) }
            for name in names.sorted() {
                let lower = name.lowercased()
                found.append(RecoveredCollection(
                    name: name, source: entry.label,
                    clips: clips.filter { $0.allGroups.contains { $0.lowercased() == lower } },
                    records: records.filter { $0.collection.lowercased() == lower },
                    definition: definitions.first { $0.name.lowercased() == lower },
                    hiddenThere: hidden.contains { $0.lowercased() == lower },
                    isCurrent: entry.current))
            }
        }
        // The profile in use right now, from memory (it may not be saved to disk yet).
        if !found.contains(where: { $0.isCurrent }) {
            for name in db.collections where matches(name) {
                found.append(RecoveredCollection(name: name, source: "This profile",
                    clips: db.clips.filter { $0.allGroups.contains { $0.caseInsensitiveCompare(name) == .orderedSame } },
                    records: db.collectionRecords.filter { $0.collection.caseInsensitiveCompare(name) == .orderedSame },
                    definition: db.collectionDefinitions.first { $0.name.caseInsensitiveCompare(name) == .orderedSame },
                    hiddenThere: db.isCollectionHidden(name), isCurrent: true))
            }
        }
        return found
    }

    /// Merges one found collection into the profile in use. Existing items are never overwritten or deleted.
    @MainActor static func restore(_ item: RecoveredCollection, into db: DB, keepHidden: Bool) -> String {
        var addedClips = 0, addedRecords = 0
        let haveIDs = Set(db.clips.map { $0.id })
        let haveKeys = Set(db.clips.map { $0.key.lowercased() + "\u{1}" + $0.text })
        var newClips: [Clip] = []
        for clip in item.clips where !haveIDs.contains(clip.id) && !haveKeys.contains(clip.key.lowercased() + "\u{1}" + clip.text) { newClips.append(clip); addedClips += 1 }
        if !newClips.isEmpty { db.clips.append(contentsOf: newClips) }
        let haveRecords = Set(db.collectionRecords.map { $0.id })
        let newRecords = item.records.filter { !haveRecords.contains($0.id) }
        addedRecords = newRecords.count
        if !newRecords.isEmpty { db.collectionRecords.append(contentsOf: newRecords) }
        if let definition = item.definition, !db.collectionDefinitions.contains(where: { $0.name.caseInsensitiveCompare(definition.name) == .orderedSame }) { db.collectionDefinitions.append(definition) }
        if !db.collections.contains(where: { $0.caseInsensitiveCompare(item.name) == .orderedSame }) { db.collections.append(item.name) }
        let isHidden = db.hiddenCollections.contains { $0.caseInsensitiveCompare(item.name) == .orderedSame }
        if keepHidden, item.hiddenThere, !isHidden { db.hiddenCollections.append(item.name) }
        if !keepHidden, isHidden { db.hiddenCollections.removeAll { $0.caseInsensitiveCompare(item.name) == .orderedSame } }
        return "Restored \(item.name): \(addedClips) shortcut\(addedClips == 1 ? "" : "s"), \(addedRecords) record\(addedRecords == 1 ? "" : "s")."
    }
}

struct CollectionRecoverySheet: View {
    @ObservedObject var db: DB
    @Environment(\.dismiss) private var dismiss
    @State private var query = "बिच्छू, bichchoo, bichhu, bichu, tease"
    @State private var results: [RecoveredCollection] = []
    @State private var searched = false
    @State private var message = ""
    @State private var showInList = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Find a missing collection").font(.system(size: 17, weight: .semibold))
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("KeyDo keeps each sign-in's data separately. This looks through every copy on this Mac and brings a collection into the account you are using now. Nothing is deleted from the old copies.")
                .font(.system(size: 12)).foregroundStyle(Butter.cocoa.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            HStack {
                TextField("Names to look for, separated by commas", text: $query).textFieldStyle(.roundedBorder).onSubmit { run() }
                Button("Search") { run() }.buttonStyle(.borderedProminent).tint(Butter.coral)
            }
            Toggle("Keep it hidden if it was hidden before", isOn: $showInList).toggleStyle(.checkbox).font(.system(size: 12))
            if !message.isEmpty { Text(message).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa) }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if searched && results.isEmpty {
                        Text("Nothing with those names was found on this Mac. They may have been saved in a different Mac account, or on another computer. Try another spelling, or sign in with the email you used before and search again.")
                            .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(results) { item in row(item) }
                }
            }
        }
        .padding(18).frame(width: 560, height: 480)
        .onAppear { run() }
    }

    private func row(_ item: RecoveredCollection) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.system(size: 13, weight: .semibold))
                Text("\(item.source) · \(item.clips.count) shortcut\(item.clips.count == 1 ? "" : "s") · \(item.records.count) record\(item.records.count == 1 ? "" : "s")" + (item.hiddenThere ? " · hidden" : ""))
                    .font(.system(size: 11)).foregroundStyle(Butter.cocoa.opacity(0.6))
                if item.isCurrent && item.hiddenThere {
                    Text("It is already in this account but hidden. Turn on “Show hidden collections” (passcode) to see it, or tap Unhide.").font(.system(size: 11)).foregroundStyle(Butter.coral)
                }
            }
            Spacer()
            if item.isCurrent {
                if item.hiddenThere { Button("Unhide") { message = CollectionRecovery.restore(item, into: db, keepHidden: false); run(keep: message) }.controlSize(.small) }
            } else {
                Button("Restore here") { message = CollectionRecovery.restore(item, into: db, keepHidden: showInList); run(keep: message) }.buttonStyle(.borderedProminent).tint(Butter.coral).controlSize(.small)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Butter.cocoa.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
    }

    private func run(keep: String? = nil) {
        results = CollectionRecovery.scan(terms: CollectionRecovery.terms(from: query), db: db)
        searched = true
        message = keep ?? ""
    }
}
