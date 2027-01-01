import Foundation

// MARK: - What a feature needs

/// Something a feature needs before it can work. A feature whose needs are not met is ignored:
/// the keyboard simply does not show it.
enum Requirement: Hashable {
    /// The person turned on "Allow Full Access" for the keyboard.
    case fullAccess
    /// There is text selected, or typed before the cursor.
    case hasText
    /// The clipboard holds text.
    case clipboardText
    /// An app with this URL scheme is installed (for example `whatsapp`).
    case appInstalled(String)

    var explanation: String {
        switch self {
        case .fullAccess: return "Needs Allow Full Access"
        case .hasText: return "Needs some text"
        case .clipboardText: return "Needs text on the clipboard"
        case .appInstalled(let scheme): return "Hidden until the \(scheme) app is installed"
        }
    }
}

/// What is true right now, in the keyboard or in the app.
struct FeatureEnvironment {
    var hasFullAccess: Bool
    var hasText: Bool
    var clipboardHasText: Bool
    var installedSchemes: Set<String>

    func isMet(_ requirement: Requirement) -> Bool {
        switch requirement {
        case .fullAccess: return hasFullAccess
        case .hasText: return hasText
        case .clipboardText: return clipboardHasText
        case .appInstalled(let scheme): return installedSchemes.contains(scheme)
        }
    }

    func missing(for requirements: Set<Requirement>) -> [Requirement] {
        requirements.filter { !isMet($0) }
    }
}

// MARK: - The keyboard, as a feature sees it

/// What a feature can do to the text field the keyboard is typing into.
/// The keyboard view controller implements this.
protocol KeyboardHost: AnyObject {
    var textBefore: String { get }
    var selectedText: String? { get }
    func insert(_ text: String)
    func deleteBackward(count: Int)
    func copy(_ text: String)
    func pasteboardText() -> String?
    /// Best effort. Keyboards are not allowed to open apps directly, so this uses the responder chain.
    func open(_ url: URL, completion: @escaping (Bool) -> Void)
    /// Show a short message above the keys.
    func notify(_ message: String)
}

extension KeyboardHost {
    /// The selected text, or else what was typed before the cursor.
    var sourceText: String {
        let selected = selectedText ?? ""
        return selected.isEmpty ? textBefore : selected
    }
}

// MARK: - Features

enum FeatureCategory: String, CaseIterable {
    case type = "Type"
    case send = "Send"
    case voice = "Voice"
    case tools = "Tools"
}

/// One thing the KeyDo keyboard can do. To add a feature: write a struct that conforms to this,
/// then add it to `FeatureRegistry.all`. Nothing else needs to change.
protocol KeyDoFeature {
    var id: String { get }
    var title: String { get }
    /// SF Symbol name.
    var symbol: String { get }
    var category: FeatureCategory { get }
    var requirements: Set<Requirement> { get }
    func perform(host: KeyboardHost)
}

enum FeatureRegistry {
    /// Every feature KeyDo knows about, in the order they appear.
    static let all: [any KeyDoFeature] = [
        DictateFeature(),
        ReplyFeature(),
        PasteClipboardFeature(),
        InsertDateFeature(),
        CopyTextFeature(),
        SendToAppFeature.whatsApp,
        SendToAppFeature.telegram,
        SendToAppFeature.messages,
        SendToAppFeature.mail,
        OpenKeyDoFeature(),
    ]

    /// Features that are switched on and whose requirements are all met. The rest are ignored.
    static func available(in environment: FeatureEnvironment) -> [any KeyDoFeature] {
        let disabled = SharedStore.disabledFeatureIDs
        return all.filter { feature in
            !disabled.contains(feature.id) && environment.missing(for: feature.requirements).isEmpty
        }
    }
}
