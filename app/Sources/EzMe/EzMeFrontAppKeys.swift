// Removing a typed command (such as \hbd-Rahul) and pasting the result into the app you are typing in.
//
// Chat apps such as WhatsApp Desktop, Telegram, Slack and Discord drop key presses that arrive all at once, and some of
// them read Command-V only when a real Command key press comes with it. The old code sent every Delete in one burst and
// pasted 20 ms later, so in WhatsApp the command often stayed in the message box, or the card was never pasted.
// For those apps KeyDo now waits until the app is really in front, deletes one character at a time, lets the box settle,
// and presses Command-V with the Command key down. Other apps keep the old quick timing.
//
// Keyboard safety: nothing here runs inside the key tap. Every key KeyDo posts carries KeyDoCompanion.marker, so the tap
// lets it straight through, and no mode that swallows keys is switched on.
import AppKit
import Carbon.HIToolbox

@MainActor enum FrontAppKeys {
    /// Apps that need slow, separate key presses. Matched by bundle id (or the start of one).
    private static let slowBundles: [String] = [
        "net.whatsapp.WhatsApp", "desktop.WhatsApp", "WhatsApp",
        "ru.keepcoder.Telegram", "com.tdesktop.Telegram",
        "com.tinyspeck.slackmacgap", "com.hnc.Discord", "com.facebook.archon", "com.facebook.Messenger",
        "org.whispersystems.signal-desktop", "com.microsoft.teams", "com.microsoft.teams2", "com.apple.MobileSMS"
    ]

    static func isSlow(_ app: NSRunningApplication) -> Bool {
        guard let bundle = app.bundleIdentifier else { return (app.localizedName ?? "").lowercased().contains("whatsapp") }
        return slowBundles.contains { bundle == $0 || bundle.hasPrefix($0 + ".") }
    }

    /// Brings `app` to the front, removes `removeCount` typed characters (or presses Escape once for a spreadsheet cell),
    /// then presses Command-V. `done` runs after the paste was sent.
    static func removeThenPaste(in app: NSRunningApplication, removeCount: Int, keepCell: Bool = false, done: @escaping () -> Void = {}) {
        let slow = isSlow(app)
        Task { @MainActor in
            app.activate(options: [])
            await waitUntilFront(app, limit: slow ? 0.9 : 0.12)
            if slow { try? await Task.sleep(nanoseconds: 120_000_000) } else { try? await Task.sleep(nanoseconds: 30_000_000) }
            if keepCell {
                press(kVK_Escape)
                try? await Task.sleep(nanoseconds: 120_000_000)
            } else if removeCount > 0 {
                for _ in 0..<min(removeCount, 200) {
                    press(kVK_Delete)
                    if slow { try? await Task.sleep(nanoseconds: 14_000_000) }
                }
                try? await Task.sleep(nanoseconds: slow ? 160_000_000 : 20_000_000)
            }
            pasteKeys(withCommandKey: slow)
            done()
        }
    }

    /// Removes typed characters only (no paste), with the same pacing.
    static func remove(in app: NSRunningApplication, count: Int, done: @escaping () -> Void = {}) {
        let slow = isSlow(app)
        Task { @MainActor in
            app.activate(options: [])
            await waitUntilFront(app, limit: slow ? 0.9 : 0.1)
            for _ in 0..<min(max(0, count), 200) {
                press(kVK_Delete)
                if slow { try? await Task.sleep(nanoseconds: 14_000_000) }
            }
            done()
        }
    }

    private static func waitUntilFront(_ app: NSRunningApplication, limit: Double) async {
        let start = Date()
        while NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier, Date().timeIntervalSince(start) < limit {
            try? await Task.sleep(nanoseconds: 30_000_000)
        }
    }

    private static func post(_ key: Int, down: Bool, flags: CGEventFlags = []) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: down) else { return }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: KeyDoCompanion.marker)
        event.post(tap: .cghidEventTap)
    }

    static func press(_ key: Int) {
        post(key, down: true)
        post(key, down: false)
    }

    /// Command-V. Chat apps also get a real Command key press around the V.
    static func pasteKeys(withCommandKey: Bool) {
        if withCommandKey { post(kVK_Command, down: true, flags: .maskCommand) }
        post(kVK_ANSI_V, down: true, flags: .maskCommand)
        post(kVK_ANSI_V, down: false, flags: .maskCommand)
        if withCommandKey { post(kVK_Command, down: false) }
    }
}
