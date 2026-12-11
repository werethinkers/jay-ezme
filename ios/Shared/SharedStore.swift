import Foundation

/// Data shared between the KeyDo app and the KeyDo keyboard through the App Group.
enum SharedStore {
    static let groupID = "group.com.ezme.keydo"

    private static var defaults: UserDefaults { UserDefaults(suiteName: groupID) ?? .standard }

    private static let shortcutsKey = "shortcuts.v1"
    private static let disabledKey = "features.disabled.v1"
    private static let schemesKey = "schemes.installed.v1"
    private static let dictationKey = "dictation.pending.v1"

    static var shortcuts: [Shortcut] {
        get {
            guard let data = defaults.data(forKey: shortcutsKey),
                  let list = try? JSONDecoder().decode([Shortcut].self, from: data) else { return [] }
            return list
        }
        set {
            defaults.set(try? JSONEncoder().encode(newValue), forKey: shortcutsKey)
        }
    }

    /// Feature ids the person switched off in the app.
    static var disabledFeatureIDs: Set<String> {
        get { Set(defaults.stringArray(forKey: disabledKey) ?? []) }
        set { defaults.set(Array(newValue), forKey: disabledKey) }
    }

    /// URL schemes of apps found on this phone. The keyboard cannot ask iOS itself, so the app
    /// checks (every time it opens) and leaves the answer here.
    static var installedSchemes: Set<String> {
        get { Set(defaults.stringArray(forKey: schemesKey) ?? []) }
        set { defaults.set(Array(newValue), forKey: schemesKey) }
    }

    /// Text dictated in the app, waiting for the keyboard to insert it.
    static func savePendingDictation(_ text: String) {
        defaults.set(["text": text, "at": Date()] as [String: Any], forKey: dictationKey)
    }

    /// Returns the waiting text once (and only if it is less than 15 minutes old).
    static func takePendingDictation() -> String? {
        guard let item = defaults.dictionary(forKey: dictationKey),
              let text = item["text"] as? String,
              let at = item["at"] as? Date else { return nil }
        defaults.removeObject(forKey: dictationKey)
        return Date().timeIntervalSince(at) < 900 ? text : nil
    }
}
