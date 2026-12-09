// Import links into Apps & Links, one folder per heading. Paste a list such as:
//   **CRM — 7 tabs**
//   - [Google Calendar](https://calendar.google.com/)
// or plain web addresses. The links stay on this Mac, in the person's own KeyDo.
import SwiftUI

enum LinkImporter {
    struct Found { var name: String; var url: String; var folder: String }

    private static let markdownLink = try! NSRegularExpression(pattern: "\\[([^\\]]*)\\]\\((https?://[^)\\s]+)\\)")
    private static let plainLink = try! NSRegularExpression(pattern: "(https?://[^\\s)>\\]]+)")

    static func folderName(from line: String) -> String? {
        var text = line.trimmingCharacters(in: .whitespaces)
        text = text.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespaces)
        if text.isEmpty || text.contains("http") || text.hasPrefix("-") || text.hasPrefix("\u{2022}") { return nil }
        if let dash = text.range(of: " \u{2014} ") ?? text.range(of: " - "), text[dash.upperBound...].lowercased().contains("tab") { text = String(text[..<dash.lowerBound]) }
        let clean = text.trimmingCharacters(in: CharacterSet(charactersIn: ": ").union(.whitespaces))
        // A sentence is not a folder: folders are short headings.
        return clean.isEmpty || clean.count > 40 || clean.hasSuffix(".") ? nil : clean
    }

    static func parse(_ text: String) -> [Found] {
        var folder = "Imported"
        var out: [Found] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw as NSString
            let range = NSRange(location: 0, length: line.length)
            if let match = markdownLink.firstMatch(in: raw, range: range) {
                let title = line.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
                let url = line.substring(with: match.range(at: 2))
                out.append(Found(name: title.isEmpty ? (URL(string: url)?.host ?? url) : title, url: url, folder: folder))
            } else if let match = plainLink.firstMatch(in: raw, range: range) {
                let url = line.substring(with: match.range(at: 1))
                out.append(Found(name: URL(string: url)?.host ?? url, url: url, folder: folder))
            } else if let heading = folderName(from: raw) {
                folder = heading.lowercased() == "ungrouped" ? "Other" : heading
            }
        }
        return out
    }

    /// Adds the new links to the store. A link already saved (same address) is left alone. Returns (added, skipped).
    @MainActor static func add(_ found: [Found], to store: EzMeAppLinks) -> (added: Int, skipped: Int) {
        var known = Set(store.items.map { $0.url.lowercased() })
        var fresh: [EzMeAppLink] = []
        var skipped = 0
        for item in found {
            let key = item.url.lowercased()
            if known.contains(key) { skipped += 1; continue }
            known.insert(key)
            fresh.append(EzMeAppLink(name: item.name, url: item.url, category: item.folder))
        }
        if !fresh.isEmpty { store.items.append(contentsOf: fresh) }
        return (fresh.count, skipped)
    }
}

struct AppLinkImportButton: View {
    @ObservedObject var store: EzMeAppLinks
    @State private var showing = false
    @State private var text = ""
    @State private var result = ""

    private var preview: [LinkImporter.Found] { LinkImporter.parse(text) }

    var body: some View {
        Button { text = ""; result = ""; showing = true } label: { Label("Import links", systemImage: "square.and.arrow.down") }
            .buttonStyle(.bordered)
            .help("Paste a list of links. Each heading becomes a folder.")
            .sheet(isPresented: $showing) { sheet }
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Import links into folders").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
            Text("Paste a list. A heading line such as CRM starts a folder, and each link below it goes in that folder. Links already saved are skipped.")
                .font(KeyDoType.small).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $text).font(KeyDoType.small).foregroundStyle(Butter.cocoa).scrollContentBackground(.hidden)
                .padding(8).frame(height: 260)
                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.2)))
            if !text.isEmpty {
                let folders = Dictionary(grouping: preview, by: { $0.folder })
                Text("\(preview.count) links in \(folders.count) folders: " + folders.keys.sorted().joined(separator: ", "))
                    .font(KeyDoType.small).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            }
            if !result.isEmpty { Text(result).font(KeyDoType.small).foregroundStyle(Butter.coral) }
            HStack {
                Button("Close") { showing = false }
                Spacer()
                Button("Import") {
                    let done = LinkImporter.add(preview, to: store)
                    result = "\(done.added) links added" + (done.skipped > 0 ? ", \(done.skipped) already saved." : ".")
                    text = ""
                }.buttonStyle(.borderedProminent).tint(Butter.coral).disabled(preview.isEmpty)
            }
        }
        .padding(20).frame(width: 560)
        .background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
    }
}
