// Deleting a WishStudio app removes everything that belongs to it: its command word and popup shortcut, its design and templates,
// its pictures, saved cards, phrases and settings. Apps deleted in earlier versions are cleaned the same way when KeyDo starts.
import Foundation

@MainActor enum WishAppCleanup {
    /// Removes one app completely. Call it after the person confirmed the delete.
    static func purge(_ item: WishApp, store: WishStore) {
        let defaults = UserDefaults.standard
        // The design, its published copy, and the command word with its popup entry.
        var designIDs = Set<String>()
        if let id = TemplateLinks.designID(TemplateStore.wishTemplateID(appID: item.id)) { designIDs.insert(id) }
        if let id = DesignCommands.designID(forApp: item.name) { designIDs.insert(id) }
        for design in AppDesignStore.shared.designs where (design.appTitle ?? design.name).caseInsensitiveCompare(item.name) == .orderedSame { designIDs.insert(design.id) }
        for id in designIDs {
            DesignCommands.unregister(designID: id)
            AppDesignStore.shared.delete(id)
        }
        removeName(item.name)
        // Pictures and every setting saved for this app id.
        for file in WishLookStore.files(item.id) { WishLookStore.remove(file, appID: item.id) }
        TemplateStore.setWishTemplate("", appID: item.id)
        for key in defaults.dictionaryRepresentation().keys where key.hasSuffix("." + item.id) { defaults.removeObject(forKey: key) }
        store.cards[item.id] = nil
    }

    /// Cleans what apps deleted earlier left behind: shortcuts in the popup, designs, phrases and settings of apps that no longer exist.
    static func purgeLeftovers(store: WishStore) {
        let defaults = UserDefaults.standard
        let alive = Set(store.apps.map { $0.name.lowercased() })
        let aliveIDs = Set(store.apps.map { $0.id })
        let gone = (defaults.stringArray(forKey: "ezmeDeletedWishApps") ?? []).filter { !alive.contains($0.lowercased()) }
        for name in gone {
            for design in AppDesignStore.shared.designs where (design.appTitle ?? design.name).caseInsensitiveCompare(name) == .orderedSame {
                DesignCommands.unregister(designID: design.id)
                AppDesignStore.shared.delete(design.id)
            }
            if let id = DesignCommands.designID(forApp: name) { DesignCommands.unregister(designID: id); AppDesignStore.shared.delete(id) }
            removeName(name)
        }
        // Settings kept under an app id that no longer exists (only ids made as UUIDs, so built-in settings are never touched).
        let uuid = try? NSRegularExpression(pattern: "\\.[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$")
        let designIDs = Set(AppDesignStore.shared.designs.map { $0.id })
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("wish") || key.hasPrefix("ezmeTemplateFor.wish.") {
            guard let uuid, let hit = uuid.firstMatch(in: key, range: NSRange(location: 0, length: (key as NSString).length)) else { continue }
            let id = String((key as NSString).substring(with: hit.range).dropFirst())
            if !aliveIDs.contains(id) && !designIDs.contains(id) { defaults.removeObject(forKey: key) }
        }
    }

    /// Settings saved under the app's name: command word, form, format, typed phrases and the popup entry.
    private static func removeName(_ name: String) {
        let defaults = UserDefaults.standard
        for key in ["ezmeBuilderPrefix.", "ezmeBuilderPhotoTemplate.", "ezmeBuilderVariables.", "ezmeBuilderCollections.", "ezmeBuilderFormat.", "ezmeBuilderPhrases.", "ezmeBuilderEngine."] {
            defaults.removeObject(forKey: key + name)
        }
        if let data = defaults.string(forKey: "ezmeCustomBuilderAppsJSON").flatMap({ $0.data(using: .utf8) }),
           var apps = try? JSONDecoder().decode([String].self, from: data), apps.contains(name) {
            apps.removeAll { $0 == name }
            if let out = try? JSONEncoder().encode(apps) { defaults.set(String(decoding: out, as: UTF8.self), forKey: "ezmeCustomBuilderAppsJSON") }
        }
    }
}
