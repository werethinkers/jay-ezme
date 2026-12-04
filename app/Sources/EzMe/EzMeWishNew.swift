// EzMeWishNew.swift
// One way to make an app: Wish Studio's four steps (Prompt, Design, Activate, Use). Every "New app", "Create app" and
// "New template" button elsewhere in KeyDo now asks for it here instead of opening an older builder.
import SwiftUI

extension Notification.Name {
    static let keydoNewWishApp = Notification.Name("KeyDoNewWishApp")
}

enum WishNewRequest {
    static let pendingKey = "keydoPendingNewWish"

    /// Opens Wish Studio on a brand new app, from anywhere in KeyDo.
    static func ask() {
        UserDefaults.standard.set(true, forKey: pendingKey)
        NotificationCenter.default.post(name: .keydoNewWishApp, object: nil)
    }
}

extension WishStudioModel {
    /// Makes the new blank app that a button elsewhere asked for, and opens it on step 1.
    func startPendingNewWish() {
        guard UserDefaults.standard.bool(forKey: WishNewRequest.pendingKey) else { return }
        UserDefaults.standard.set(false, forKey: WishNewRequest.pendingKey)
        simple = true
        let name = DesignNames.unique("New wish", taken: store.apps.map { $0.name })
        var fresh = WishApp(name: name)
        fresh.kind = .greeting
        store.apps.append(fresh)
        UserDefaults.standard.set(name, forKey: "wishHeading." + fresh.id)
        status = "Made \(name)."
        openApp(fresh.id)
    }
}

extension WishStudioModel {
    /// Removes an app and its cards after the person confirmed. Built-in apps are remembered as deleted so they do not come back.
    func deleteApp(_ item: WishApp) {
        var gone = Set(UserDefaults.standard.stringArray(forKey: "ezmeDeletedWishApps") ?? [])
        gone.insert(item.name)
        UserDefaults.standard.set(Array(gone), forKey: "ezmeDeletedWishApps")
        let wasOpen = (appID == item.id)
        WishAppCleanup.purge(item, store: store)
        store.apps.removeAll { $0.id == item.id }
        deleteCandidate = nil
        if wasOpen { goHome() }
        status = "Deleted \(item.name)."
    }
}

extension WishStudioModel {
    func askRename(_ item: WishApp) { renameDraft = item.name; renameCandidate = item }

    /// Gives an app a new name. The command word it answers to stays the same, so typed commands keep working.
    func renameApp(_ item: WishApp, to typed: String) {
        let clean = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        renameCandidate = nil
        guard !clean.isEmpty, clean != item.name, var target = store.app(id: item.id) else { return }
        let name = DesignNames.unique(clean, taken: store.apps.filter { $0.id != item.id }.map { $0.name })
        let defaults = UserDefaults.standard
        if let word = defaults.string(forKey: "ezmeBuilderPrefix." + item.name), defaults.string(forKey: "ezmeBuilderPrefix." + name) == nil {
            defaults.set(word, forKey: "ezmeBuilderPrefix." + name)
        }
        target.name = name
        store.updateApp(target)
        status = "Renamed to \u{201C}\(name)\u{201D}."
    }
}

@MainActor extension WishAppLink {
    /// The word typed before a dash to run this app (`gatha` in `gatha-ss1`), when the app has one.
    static func commandWord(for item: WishApp) -> String? {
        if let preset = WishOccasions.all.first(where: { $0.appName == item.name || $0.reuses == item.name })?.presetName {
            return currentWord(preset)
        }
        let link = TemplateStore.wishTemplateID(appID: item.id)
        if let id = TemplateLinks.designID(link), let name = DesignCommands.appName(forDesign: id) { return currentWord(name) }
        return nil
    }
}

/// Lets Wish Studio react to a request that arrives while it is already open, or just before it opens.
struct WishNewRequestModifier: ViewModifier {
    @ObservedObject var model: WishStudioModel

    func body(content: Content) -> some View {
        content
            .alert("Delete this app?", isPresented: Binding(get: { model.deleteCandidate != nil }, set: { if !$0 { model.deleteCandidate = nil } }), presenting: model.deleteCandidate) { item in
                Button("Delete \(item.name)", role: .destructive) { model.deleteApp(item) }
                Button("Cancel", role: .cancel) { model.deleteCandidate = nil }
            } message: { item in
                Text("\u{201C}\(item.name)\u{201D} and its saved cards will be removed. This cannot be undone.")
            }
            .alert("Rename app", isPresented: Binding(get: { model.renameCandidate != nil }, set: { if !$0 { model.renameCandidate = nil } }), presenting: model.renameCandidate) { item in
                TextField("Name", text: $model.renameDraft)
                Button("Rename") { model.renameApp(item, to: model.renameDraft) }
                Button("Cancel", role: .cancel) { model.renameCandidate = nil }
            } message: { _ in
                Text("The command word stays the same.")
            }
            .onAppear { DispatchQueue.main.async { model.startPendingNewWish() } }
            .onReceive(NotificationCenter.default.publisher(for: .keydoNewWishApp)) { _ in
                DispatchQueue.main.async { model.startPendingNewWish() }
            }
    }
}
