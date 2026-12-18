// Which spoken "open …" commands open in their own window. The Create apps do by default, so what you are doing stays put.
import Foundation

enum KeyDoVoiceWindows {
    static let key = "keydoVoiceOpensWindows"
    /// The Create apps. Anything else (Home, Settings, Browser …) opens in the main window as before.
    static let create: Set<String> = ["AppBuilder", "WishStudio", "AppDesigner", "Clipboard", "Ezyourlife apps", "Collection Builder", "Ez Studio", "My Files"]

    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func opensInWindow(_ name: String) -> Bool {
        enabled && create.contains(name) && AppWindowView.supported.contains(name)
    }

    static func title(_ name: String) -> String {
        switch name {
        case "AppBuilder": return "AppBuilder"
        case "WishStudio": return "WishStudio"
        case "AppDesigner": return "App Design"
        case "Collection Builder": return "Shortcut Builder"
        case "Ez Studio": return "Ez Tools"
        case "Ezyourlife apps": return "Ezyourlife apps"
        default: return name
        }
    }
}
