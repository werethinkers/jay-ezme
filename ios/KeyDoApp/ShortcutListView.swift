import SwiftUI

/// Shortcuts: find, add, change, remove, and bring them in from the Mac (JSON export).
struct ShortcutListView: View {
    @EnvironmentObject var model: AppModel
    @State private var search = ""
    @State private var group: String?
    @State private var editing: Shortcut?
    @State private var importing = false
    @State private var importText = ""

    private var groups: [String] { Array(Set(model.shortcuts.map { $0.group })).sorted() }

    private var shown: [Shortcut] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return model.shortcuts.filter { item in
            (group == nil || item.group == group) &&
            (q.isEmpty || item.key.lowercased().contains(q) || item.name.lowercased().contains(q) || item.text.lowercased().contains(q))
        }
    }

    var body: some View {
        KDScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Shortcuts").font(ZervaFonts.text(34, .bold))
                        Spacer()
                        KDChip(title: "New", symbol: "plus", chosen: true) {
                            editing = Shortcut(key: "", name: "", text: "", group: group ?? "Personal")
                        }
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundColor(Butter.coral)
                        TextField("", text: $search, prompt: Text("Search shortcuts").foregroundColor(Butter.inkMuted))
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    .kdField()
                    if groups.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                KDChip(title: "All", chosen: group == nil) { group = nil }
                                ForEach(groups, id: \.self) { name in
                                    KDChip(title: name, chosen: group == name) { group = name }
                                }
                            }
                        }
                    }
                    if shown.isEmpty {
                        Text(model.shortcuts.isEmpty ? "No shortcuts yet. Tap New, or bring them in from your Mac." : "Nothing called \u{201C}\(search)\u{201D}")
                            .font(ZervaFonts.text(15, .medium)).foregroundColor(Butter.inkMuted)
                    }
                    ForEach(shown) { item in
                        Button { editing = item } label: { ShortcutCard(shortcut: item, trailing: "pencil") }
                            .buttonStyle(KDPressStyle(scale: 0.97))
                            .contextMenu {
                                Button("Copy") { model.copy(item) }
                                Button("Delete", role: .destructive) { model.shortcuts.removeAll { $0.id == item.id } }
                            }
                    }
                    KDChip(title: "Bring in from Mac", symbol: "square.and.arrow.down") { importing = true }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
        }
        .sheet(item: $editing) { item in
            EditorView(shortcut: item) { saved in
                if let index = model.shortcuts.firstIndex(where: { $0.id == saved.id }) {
                    model.shortcuts[index] = saved
                } else {
                    model.shortcuts.append(saved)
                }
            } onDelete: { gone in
                model.shortcuts.removeAll { $0.id == gone.id }
            }
        }
        .sheet(isPresented: $importing) {
            KDScreen {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Bring in").font(ZervaFonts.text(28, .bold))
                        Spacer()
                        KDChip(title: "Close") { importing = false }
                    }
                    Text("Paste the JSON exported from KeyDo on your Mac. Shortcuts with the same letters are updated.")
                        .font(ZervaFonts.text(15)).foregroundColor(Butter.inkMuted)
                    KDTextField(placeholder: "Paste here", text: $importText, lines: 6...12)
                    Button("Add them") { runImport() }.buttonStyle(KDProminentStyle()).disabled(importText.isEmpty)
                    Spacer()
                }
                .padding(20)
            }
        }
    }

    private func runImport() {
        guard let data = importText.data(using: .utf8),
              let found = try? JSONDecoder().decode([Shortcut].self, from: data), !found.isEmpty else {
            model.say("That is not a KeyDo export")
            return
        }
        for item in found {
            if let index = model.shortcuts.firstIndex(where: { $0.key.lowercased() == item.key.lowercased() }) {
                var updated = item
                updated.id = model.shortcuts[index].id
                model.shortcuts[index] = updated
            } else {
                model.shortcuts.append(item)
            }
        }
        model.say("Added \(found.count)")
        importText = ""
        importing = false
    }
}

private struct EditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State var shortcut: Shortcut
    let onSave: (Shortcut) -> Void
    let onDelete: (Shortcut) -> Void

    private var isNew: Bool { shortcut.key.isEmpty && shortcut.name.isEmpty && shortcut.text.isEmpty }
    private var ready: Bool {
        !shortcut.key.trimmingCharacters(in: .whitespaces).isEmpty && !shortcut.text.isEmpty
    }

    var body: some View {
        KDScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Shortcut").font(ZervaFonts.text(28, .bold))
                        Spacer()
                        KDChip(title: "Cancel") { dismiss() }
                    }
                    KDHeading(text: "Letters you type")
                    KDTextField(placeholder: "hbd", text: $shortcut.key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    KDHeading(text: "Name")
                    KDTextField(placeholder: "Happy birthday", text: $shortcut.name)
                    KDHeading(text: "Group")
                    KDTextField(placeholder: "Personal", text: $shortcut.group)
                    KDHeading(text: "Text")
                    KDTextField(placeholder: "What it types", text: $shortcut.text, lines: 4...10)
                    Button("Save") {
                        var saved = shortcut
                        saved.key = saved.key.trimmingCharacters(in: .whitespaces)
                        if saved.name.isEmpty { saved.name = saved.key }
                        if saved.group.isEmpty { saved.group = "Personal" }
                        onSave(saved)
                        dismiss()
                    }
                    .buttonStyle(KDProminentStyle()).disabled(!ready)
                    if !isNew {
                        Button("Delete shortcut", role: .destructive) { onDelete(shortcut); dismiss() }
                            .font(ZervaFonts.text(15, .semibold)).foregroundColor(Butter.cocoa)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(20)
            }
        }
    }
}
