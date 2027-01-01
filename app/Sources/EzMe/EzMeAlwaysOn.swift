// EzMeAlwaysOn.swift
// KeyDo keeps working with its window closed: it can start with the Mac, and a small icon in the menu bar shows that it is there.
import AppKit
import ServiceManagement

@MainActor final class KDMenuBar: NSObject, NSMenuDelegate {
    static let shared = KDMenuBar()
    static let key = "keydoMenuBar"
    static var wanted: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    private var item: NSStatusItem?

    func update() {
        guard Self.wanted, !KDShots.on else { if let item { NSStatusBar.system.removeStatusItem(item) }; item = nil; return }
        guard item == nil else { return }
        let made = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { box in
            NSApp.applicationIconImage?.draw(in: box.insetBy(dx: -1, dy: -1)); return true
        }
        made.button?.image = icon
        made.button?.setAccessibilityLabel("KeyDo")
        let menu = NSMenu()
        menu.delegate = self
        made.menu = menu
        item = made
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector) { let one = NSMenuItem(title: title, action: action, keyEquivalent: ""); one.target = self; menu.addItem(one) }
        add("Talk to KeyDo", #selector(talk))
        add("My day", #selector(day))
        add("Open KeyDo", #selector(open))
        menu.addItem(.separator())
        let on = KDRoutines.shared.all.filter(\.on).count
        add(on == 0 ? "Routines" : on == 1 ? "1 routine is on" : "\(on) routines are on", #selector(routines))
        add("What KeyDo did", #selector(did))
        menu.addItem(.separator())
        add("Quit KeyDo", #selector(quit))
    }
    @objc private func talk() { KDTalk.shared.toggle() }
    @objc private func day() { KDAideRunner.shared.brief(aloud: true) }
    @objc private func open() { KDMainWindow.show() }
    @objc private func routines() { KDMainWindow.show(); NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDLibrary.routines]) }
    @objc private func did() { KDDiary.show() }
    @objc private func quit() { NSApp.terminate(nil) }
}

@MainActor enum KDAtLogin {
    static var on: Bool { SMAppService.mainApp.status == .enabled }
    /// True when macOS did what was asked.
    @discardableResult static func set(_ wanted: Bool) -> Bool {
        do { if wanted { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { return false }
        return on == wanted
    }
}

/// Is a film, a game or a slide show on the whole screen? Only sizes of windows are looked at, never what is in them.
@MainActor enum KDFullScreen {
    static var busy: Bool {
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ProcessInfo.processInfo.processIdentifier, let screen = NSScreen.screens.first else { return false }
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        return list.contains { one in
            guard (one[kCGWindowOwnerPID as String] as? pid_t) == front.processIdentifier, let box = one[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return (box["Width"] ?? 0) >= screen.frame.width && (box["Height"] ?? 0) >= screen.frame.height
        }
    }
}
