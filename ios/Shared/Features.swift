import Foundation

// The features. Each is small and independent. Add new ones here and list them in FeatureRegistry.all.

private extension String {
    /// Safe to put inside a URL query value.
    var urlQueryValue: String {
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=#?/"))
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }
}

/// Speak instead of type. Keyboards cannot use the microphone, so KeyDo opens the app, which
/// listens, and the text is inserted when the person comes back to the keyboard.
struct DictateFeature: KeyDoFeature {
    let id = "voice.dictate"
    let title = "Dictate"
    let symbol = "mic.fill"
    let category = FeatureCategory.voice
    let requirements: Set<Requirement> = [.fullAccess]

    func perform(host: KeyboardHost) {
        guard let url = URL(string: "keydo://dictate") else { return }
        host.open(url) { ok in
            if !ok { host.notify("Open the KeyDo app and tap Dictate") }
        }
    }
}

/// Opens the app on the reply page, where the message is pasted with one tap.
struct ReplyFeature: KeyDoFeature {
    let id = "tools.reply"
    let title = "Reply"
    let symbol = "arrowshape.turn.up.left.fill"
    let category = FeatureCategory.tools
    let requirements: Set<Requirement> = []

    func perform(host: KeyboardHost) {
        guard let url = URL(string: "keydo://reply") else { return }
        host.open(url) { ok in if !ok { host.notify("Open the KeyDo app and tap Reply") } }
    }
}

struct PasteClipboardFeature: KeyDoFeature {
    let id = "type.paste"
    let title = "Paste"
    let symbol = "doc.on.clipboard"
    let category = FeatureCategory.type
    let requirements: Set<Requirement> = [.fullAccess, .clipboardText]

    func perform(host: KeyboardHost) {
        if let text = host.pasteboardText(), !text.isEmpty {
            host.insert(text)
        } else {
            host.notify("Nothing to paste")
        }
    }
}

struct InsertDateFeature: KeyDoFeature {
    let id = "type.date"
    let title = "Today"
    let symbol = "calendar"
    let category = FeatureCategory.type
    let requirements: Set<Requirement> = []

    func perform(host: KeyboardHost) {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        host.insert(formatter.string(from: Date()))
    }
}

struct CopyTextFeature: KeyDoFeature {
    let id = "tools.copy"
    let title = "Copy"
    let symbol = "doc.on.doc"
    let category = FeatureCategory.tools
    let requirements: Set<Requirement> = [.fullAccess, .hasText]

    func perform(host: KeyboardHost) {
        host.copy(host.sourceText)
        host.notify("Copied")
    }
}

struct OpenKeyDoFeature: KeyDoFeature {
    let id = "tools.openKeyDo"
    let title = "KeyDo app"
    let symbol = "app.badge"
    let category = FeatureCategory.tools
    let requirements: Set<Requirement> = []

    func perform(host: KeyboardHost) {
        guard let url = URL(string: "keydo://") else { return }
        host.open(url) { ok in
            if !ok { host.notify("Could not open KeyDo") }
        }
    }
}

/// Send the selected text (or what was typed) to another app. If the app cannot be opened from
/// the keyboard, the text is copied so it can be pasted there.
struct SendToAppFeature: KeyDoFeature {
    let id: String
    let title: String
    let symbol: String
    let requirements: Set<Requirement>
    let makeURL: (String) -> URL?
    var category: FeatureCategory { .send }

    func perform(host: KeyboardHost) {
        let text = host.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            host.notify("Type something first")
            return
        }
        guard let url = makeURL(text) else {
            host.notify("Could not build the link")
            return
        }
        host.open(url) { ok in
            if !ok {
                host.copy(text)
                host.notify("Copied. Paste it in \(title)")
            }
        }
    }

    static let whatsApp = SendToAppFeature(
        id: "send.whatsapp", title: "WhatsApp", symbol: "message.fill",
        requirements: [.fullAccess, .hasText, .appInstalled("whatsapp")],
        makeURL: { URL(string: "whatsapp://send?text=\($0.urlQueryValue)") })

    static let telegram = SendToAppFeature(
        id: "send.telegram", title: "Telegram", symbol: "paperplane.fill",
        requirements: [.fullAccess, .hasText, .appInstalled("tg")],
        makeURL: { URL(string: "tg://msg?text=\($0.urlQueryValue)") })

    static let messages = SendToAppFeature(
        id: "send.messages", title: "Messages", symbol: "bubble.left.fill",
        requirements: [.fullAccess, .hasText, .appInstalled("sms")],
        makeURL: { URL(string: "sms:&body=\($0.urlQueryValue)") })

    static let mail = SendToAppFeature(
        id: "send.mail", title: "Mail", symbol: "envelope.fill",
        requirements: [.fullAccess, .hasText, .appInstalled("mailto")],
        makeURL: { URL(string: "mailto:?body=\($0.urlQueryValue)") })
}
