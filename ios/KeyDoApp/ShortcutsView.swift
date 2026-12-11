import SwiftUI
import UniformTypeIdentifiers

struct ShortcutsView: View {
    @EnvironmentObject var model: AppModel
    @State private var editing: Shortcut?
    @State private var importing = false
    @State private var importMessage: String?

    var body: some View {
        NavigationView {
            List {
                if model.shortcuts.isEmpty {
                    Text("No shortcuts yet. Tap + to add one, or import a JSON file exported from KeyDo on your Mac.")
                }
                ForEach(model.shortcuts) { shortcut in
                    Button {
                        editing = shortcut
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(shortcut.key).bold().foregroundColor(Brand.coralDark)
                                Text(shortcut.name)
                            }
                            Text(shortcut.text).font(.footnote).lineLimit(2)
                        }
                    }
                    .foregroundColor(.primary)
                }
                .onDelete { offsets in model.shortcuts.remove(atOffsets: offsets) }
            }
            .navigationTitle("Shortcuts")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Import") { importing = true }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        editing = Shortcut(key: "", name: "", text: "")
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $editing) { shortcut in
                ShortcutEditor(shortcut: shortcut) { saved in
                    if let index = model.shortcuts.firstIndex(where: { $0.id == saved.id }) {
                        model.shortcuts[index] = saved
                    } else {
                        model.shortcuts.append(saved)
                    }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                importShortcuts(result)
            }
            .alert("Import", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importMessage ?? "")
            }
        }
        .navigationViewStyle(.stack)
    }

    private func importShortcuts(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let incoming = try JSONDecoder().decode([Shortcut].self, from: data)
            let existing = Set(model.shortcuts.map { $0.key.lowercased() })
            let fresh = incoming.filter { !$0.key.isEmpty && !existing.contains($0.key.lowercased()) }
            model.shortcuts.append(contentsOf: fresh)
            importMessage = "Added \(fresh.count) shortcut(s). Skipped \(incoming.count - fresh.count) that were empty or already here."
        } catch {
            importMessage = "That file could not be read as a list of shortcuts."
        }
    }
}

struct ShortcutEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var shortcut: Shortcut
    let onSave: (Shortcut) -> Void

    private var canSave: Bool {
        !shortcut.key.trimmingCharacters(in: .whitespaces).isEmpty && !shortcut.text.isEmpty
    }

    var body: some View {
        NavigationView {
            Form {
                Section("Type these letters") {
                    TextField("hbd", text: $shortcut.key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("Name") {
                    TextField("Happy birthday", text: $shortcut.name)
                }
                Section("Expands to") {
                    TextField("The full text", text: $shortcut.text, axis: .vertical)
                        .lineLimit(3...10)
                }
            }
            .navigationTitle("Shortcut")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var saved = shortcut
                        saved.key = saved.key.trimmingCharacters(in: .whitespaces)
                        if saved.name.isEmpty { saved.name = saved.key }
                        onSave(saved)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}
