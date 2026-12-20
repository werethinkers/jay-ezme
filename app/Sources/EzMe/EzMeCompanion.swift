// EzMeCompanion.swift
// KeyDo's companion cursor: say "click Send" and a coral cursor flies to the button in the app you are using, then presses it.
// It reads other apps through macOS Accessibility (no screen recording, nothing is sent anywhere), presses buttons without
// moving your own pointer where it can, types, scrolls and presses keys. Anything that looks like send, delete or pay asks first.
// It never types into a password field. It is not part of the key tap; keys it types carry a marker so the tap lets them through.
import SwiftUI
import AppKit
import ApplicationServices

/// A found control in another app. The Accessibility element is only used for one press, so crossing threads is safe.
struct CompanionHit: @unchecked Sendable {
    let element: AXUIElement
    let frame: CGRect
    let role: String
    let label: String
}

final class CompanionModel: ObservableObject {
    @Published var caption = ""
    @Published var pulse = false
}

struct CompanionCursorView: View {
    @ObservedObject var model: CompanionModel

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(Butter.coral.opacity(0.25))
                    .frame(width: model.pulse ? 44 : 26, height: model.pulse ? 44 : 26)
                    .animation(.easeOut(duration: 0.6), value: model.pulse)
                Circle().fill(Butter.coral).frame(width: 20, height: 20)
                Image(systemName: "cursorarrow").font(.system(size: 11, weight: .bold)).foregroundStyle(Color(white: 0.1))
            }
            .frame(width: 44, height: 44)
            if !model.caption.isEmpty {
                Text(model.caption)
                    .font(ZervaFonts.text(12, .semibold)).foregroundStyle(Color(white: 0.1))
                    .lineLimit(1)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Butter.cream, in: Capsule())
                    .overlay(Capsule().stroke(Butter.coral, lineWidth: 1))
            }
            Spacer(minLength: 0)
        }
        .frame(width: 300, height: 44, alignment: .leading)
    }
}

@MainActor
final class KeyDoCompanion {
    static let shared = KeyDoCompanion()
    static let enabledKey = "keydoCompanionEnabled"
    static let marker: Int64 = 0x4B44434F

    private var lastExternal: NSRunningApplication?
    private var installed = false
    private var panel: NSPanel?
    private let model = CompanionModel()
    private var hideTask: Task<Void, Never>?

    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    // MARK: Which app

    func install() {
        guard !installed else { return }
        installed = true
        let own = Bundle.main.bundleIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier != own, front.activationPolicy == .regular { lastExternal = front }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            Task { @MainActor in
                guard let running = NSRunningApplication(processIdentifier: pid) else { return }
                if running.bundleIdentifier != Bundle.main.bundleIdentifier, running.activationPolicy == .regular { self?.lastExternal = running }
            }
        }
    }

    /// The app to work in: the one in front, or the last one you used before KeyDo.
    func targetApp() -> NSRunningApplication? {
        let own = Bundle.main.bundleIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier != own, front.activationPolicy == .regular { return front }
        return lastExternal
    }

    func apps(named name: String) -> NSRunningApplication? {
        let want = Self.norm(name)
        guard !want.isEmpty else { return nil }
        let regular = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
        if let exact = regular.first(where: { Self.norm($0.localizedName ?? "") == want }) { return exact }
        return regular.first(where: { Self.norm($0.localizedName ?? "").contains(want) })
    }

    static func trusted(prompt: Bool) -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }

    // MARK: Looking for a control

    nonisolated static func norm(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    nonisolated static func attr(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, name as CFString, &value) == .success else { return nil }
        return value
    }

    nonisolated static func text(_ e: AXUIElement, _ name: String) -> String { (attr(e, name) as? String) ?? "" }

    nonisolated static func frame(of e: AXUIElement) -> CGRect? {
        guard let pv = attr(e, kAXPositionAttribute), let sv = attr(e, kAXSizeAttribute) else { return nil }
        var p = CGPoint.zero
        var s = CGSize.zero
        guard AXValueGetValue(pv as! AXValue, .cgPoint, &p), AXValueGetValue(sv as! AXValue, .cgSize, &s) else { return nil }
        return CGRect(origin: p, size: s)
    }

    nonisolated static func score(label: String, want: String, wantWords: [String]) -> Int {
        let l = norm(label)
        if l.isEmpty || l.count > 120 { return 0 }
        if l == want { return 100 }
        if l.hasPrefix(want) { return 80 - min(20, l.count - want.count) }
        if l.contains(want) { return 60 - min(30, (l.count - want.count) / 2) }
        if wantWords.count > 1 && wantWords.allSatisfy({ l.contains($0) }) { return 45 }
        return 0
    }

    nonisolated static let interactive: Set<String> = ["AXButton", "AXMenuItem", "AXMenuBarItem", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXLink", "AXTextField", "AXTextArea", "AXComboBox", "AXTab", "AXTabGroup", "AXDisclosureTriangle", "AXToolbar"]

    /// Walks the windows and menu bar of an app (up to a few thousand elements) and returns the best match for the words.
    nonisolated static func search(pid: pid_t, target: String) -> CompanionHit? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1.0)
        AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let want = norm(target)
        let wantWords = target.lowercased().split(separator: " ").map { norm(String($0)) }.filter { !$0.isEmpty }
        guard !want.isEmpty else { return nil }

        var queue: [AXUIElement] = []
        if let windows = attr(app, kAXWindowsAttribute) as? [AXUIElement] { queue.append(contentsOf: windows) }
        if let bar = attr(app, kAXMenuBarAttribute) { queue.append(bar as! AXUIElement) }

        var best: CompanionHit?
        var bestScore = 0
        var index = 0
        while index < queue.count && index < 3500 {
            let e = queue[index]
            index += 1
            let role = text(e, kAXRoleAttribute)
            let rect = frame(of: e) ?? .zero
            let visible = rect.width > 1 && rect.height > 1
            if visible || role == "AXMenuBar" || role == "AXMenu" || role == "AXMenuBarItem" {
                if visible {
                    var labels = [text(e, kAXTitleAttribute), text(e, kAXDescriptionAttribute), text(e, kAXPlaceholderValueAttribute), text(e, kAXHelpAttribute)]
                    if let v = attr(e, kAXValueAttribute) as? String { labels.append(v) }
                    var top = 0
                    var topLabel = ""
                    for label in labels {
                        let s = score(label: label, want: want, wantWords: wantWords)
                        if s > top { top = s; topLabel = label }
                    }
                    if top > 0 {
                        let total = top + (interactive.contains(role) ? 12 : 0)
                        if total > bestScore && total >= 45 {
                            bestScore = total
                            best = CompanionHit(element: e, frame: rect, role: role, label: topLabel)
                        }
                    }
                }
                if let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] { queue.append(contentsOf: kids) }
            }
        }
        return best
    }

    func find(_ target: String, in app: NSRunningApplication) async -> CompanionHit? {
        let pid = app.processIdentifier
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: KeyDoCompanion.search(pid: pid, target: target))
            }
        }
    }

    // MARK: The cursor

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 44), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .screenSaver
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.contentView = NSHostingView(rootView: CompanionCursorView(model: model))
        panel = p
        return p
    }

    /// Accessibility positions have their origin at the top left of the main display; AppKit's at the bottom left.
    private func cocoaPoint(_ p: CGPoint) -> NSPoint {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return NSPoint(x: p.x, y: height - p.y)
    }

    func fly(to point: CGPoint, caption: String) async {
        hideTask?.cancel()
        let p = ensurePanel()
        model.caption = caption
        model.pulse = false
        if !p.isVisible {
            let start = NSEvent.mouseLocation
            p.setFrameOrigin(NSPoint(x: start.x - 22, y: start.y - 22))
            p.alphaValue = 1
            p.orderFrontRegardless()
        } else {
            p.alphaValue = 1
        }
        let dest = cocoaPoint(point)
        let target = NSRect(x: dest.x - 22, y: dest.y - 22, width: 300, height: 44)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.6
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            p.animator().setFrame(target, display: true)
        }, completionHandler: nil)
        try? await Task.sleep(nanoseconds: 700_000_000)
        model.pulse = true
    }

    func rest(after seconds: Double = 1.6) {
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self, let p = self.panel else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.35
                p.animator().alphaValue = 0
            }, completionHandler: { p.orderOut(nil) })
            self.model.caption = ""
            self.model.pulse = false
        }
    }

    // MARK: Acting

    /// Presses the control. Uses the Accessibility press so your own pointer does not move; a real click is the fallback.
    func press(_ hit: CompanionHit) {
        let role = hit.role
        if ["AXTextField", "AXTextArea", "AXComboBox"].contains(role) {
            if AXUIElementSetAttributeValue(hit.element, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success { return }
        } else if AXUIElementPerformAction(hit.element, kAXPressAction as CFString) == .success {
            return
        }
        click(at: CGPoint(x: hit.frame.midX, y: hit.frame.midY))
    }

    func click(at point: CGPoint) {
        let before = CGEvent(source: nil)?.location ?? point
        for kind in [CGEventType.leftMouseDown, CGEventType.leftMouseUp] {
            let e = CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left)
            e?.setIntegerValueField(.eventSourceUserData, value: Self.marker)
            e?.post(tap: .cghidEventTap)
        }
        CGWarpMouseCursorPosition(before)
    }

    /// Keys and text go to whichever app is in front, so bring the target forward first.
    func bringForward(_ app: NSRunningApplication) async {
        if NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier {
            app.activate(options: [])
            try? await Task.sleep(nanoseconds: 450_000_000)
        }
    }

    nonisolated static func focusIsPassword() -> Bool {
        guard let focused = attr(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute) else { return false }
        return text(focused as! AXUIElement, kAXSubroleAttribute) == "AXSecureTextField"
    }

    func type(_ string: String) async {
        let units = Array(string.utf16)
        var i = 0
        while i < units.count {
            let end = min(i + 18, units.count)
            var chunk = Array(units[i..<end])
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                e?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                e?.setIntegerValueField(.eventSourceUserData, value: Self.marker)
                e?.post(tap: .cghidEventTap)
            }
            i = end
            try? await Task.sleep(nanoseconds: 14_000_000)
        }
    }

    static let keyCodes: [String: CGKeyCode] = ["enter": 36, "return": 36, "escape": 53, "tab": 48, "space": 49, "backspace": 51, "delete": 51, "left": 123, "right": 124, "down": 125, "up": 126]

    func key(_ code: CGKeyCode, command: Bool = false) {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            if command { e?.flags = .maskCommand }
            e?.setIntegerValueField(.eventSourceUserData, value: Self.marker)
            e?.post(tap: .cghidEventTap)
        }
    }

    func scroll(lines: Int32, near point: CGPoint) async {
        for _ in 0..<3 {
            let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0)
            e?.location = point
            e?.setIntegerValueField(.eventSourceUserData, value: Self.marker)
            e?.post(tap: .cghidEventTap)
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
    }

    /// The middle of the front window of an app, where a scroll should land.
    static func windowCenter(pid: pid_t) -> CGPoint {
        let app = AXUIElementCreateApplication(pid)
        if let w = attr(app, kAXFocusedWindowAttribute), let rect = frame(of: w as! AXUIElement) { return CGPoint(x: rect.midX, y: rect.midY) }
        let main = NSScreen.screens.first?.frame ?? .zero
        return CGPoint(x: main.midX, y: main.midY)
    }
}

// MARK: Voice commands

extension KeyDoLive {
    private static let companionPrefixes = ["on my mac ", "on the screen ", "on screen ", "on mac "]
    private static let riskyWords = ["delete", "remove", "erase", "send", "submit", "pay", "buy", "purchase", "order", "transfer", "confirm", "sign out", "log out", "logout", "empty trash", "format", "install", "allow", "post", "publish", "checkout", "subscribe", "reset"]

    /// True when the words start a companion command: a clear verb while another app is in front, or "on screen ..." from anywhere.
    static func companionTriggers(_ w: [String]) -> Bool {
        guard KeyDoCompanion.enabled, let first = w.first else { return false }
        let text = w.joined(separator: " ") + " "
        if companionPrefixes.contains(where: { text.hasPrefix($0) }) { return true }
        if NSApp.isActive { return false }
        if text.hasPrefix("where is ") || text.hasPrefix("point to ") || text.hasPrefix("point at ") || text.hasPrefix("switch to ") || text.hasPrefix("show me where ") { return true }
        return ["click", "press", "tap", "type", "scroll"].contains(first) && w.count >= 2
    }

    func companionCommand(_ original: [String], _ w: [String]) -> Bool {
        guard Self.companionTriggers(w) else { return false }
        var words = w
        var words0 = original
        let text = w.joined(separator: " ") + " "
        for prefix in Self.companionPrefixes where text.hasPrefix(prefix) {
            let n = prefix.split(separator: " ").count
            words = Array(w.dropFirst(n))
            words0 = Array(original.dropFirst(n))
            break
        }
        guard let verb = words.first else { return false }
        var tail = Array(words.dropFirst())
        var tail0 = Array(words0.dropFirst())

        if verb == "where" || verb == "point" || (verb == "show" && tail.first == "me") {
            if verb == "show" { tail = Array(tail.dropFirst(2)); tail0 = Array(tail0.dropFirst(2)) }
            else if verb == "where" { tail = Array(tail.dropFirst()); tail0 = Array(tail0.dropFirst()) }
            else { tail = Array(tail.dropFirst()); tail0 = Array(tail0.dropFirst()) }
            let target = Self.cleanTarget(tail)
            guard !target.isEmpty else { return false }
            work(target: target, pointOnly: true)
            return true
        }
        if verb == "switch" {
            let name = tail.first == "to" ? tail0.dropFirst().joined(separator: " ") : tail0.joined(separator: " ")
            guard let app = KeyDoCompanion.shared.apps(named: name) else { self.say("I could not find an open app called \u{201C}\(name)\u{201D}."); return true }
            app.activate(options: [])
            self.say("Switched to \(app.localizedName ?? name).")
            return true
        }
        if verb == "type" {
            let string = tail0.joined(separator: " ")
            guard !string.isEmpty else { return false }
            typeInto(string)
            return true
        }
        if verb == "scroll" {
            let down = !(tail.contains("up") || tail.contains("top"))
            scrollTarget(down: down)
            return true
        }
        if verb == "click" || verb == "press" || verb == "tap" {
            if verb == "press", tail.count == 1, let code = KeyDoCompanion.keyCodes[tail[0]] { pressKey(name: tail[0], code: code); return true }
            let target = Self.cleanTarget(tail)
            guard !target.isEmpty else { return false }
            work(target: target, pointOnly: false)
            return true
        }
        return false
    }

    private static func cleanTarget(_ words: [String]) -> String {
        let drop: Set<String> = ["the", "a", "an", "on", "button", "link", "tab", "icon", "in", "at", "to"]
        return words.filter { !drop.contains($0) }.joined(separator: " ")
    }

    private func ready() -> NSRunningApplication? {
        if !KeyDoCompanion.trusted(prompt: true) {
            self.say("Allow KeyDo in System Settings, Privacy, Accessibility, then say it again.")
            KeyDoCompanion.openAccessibilitySettings()
            return nil
        }
        guard let app = KeyDoCompanion.shared.targetApp() else { self.say("I do not see another app to work in. Open one first."); return nil }
        return app
    }

    private func work(target: String, pointOnly: Bool) {
        guard let app = ready() else { return }
        let name = app.localizedName ?? "that app"
        self.say("Looking for \u{201C}\(target)\u{201D} in \(name)\u{2026}")
        Task { @MainActor in
            guard let hit = await KeyDoCompanion.shared.find(target, in: app) else {
                self.say("I could not find \u{201C}\(target)\u{201D} on screen in \(name).")
                return
            }
            let center = CGPoint(x: hit.frame.midX, y: hit.frame.midY)
            if pointOnly {
                await KeyDoCompanion.shared.fly(to: center, caption: hit.label)
                self.say("It is here: \(hit.label).")
                KeyDoCompanion.shared.rest(after: 3)
                return
            }
            let labelWords = hit.label.lowercased() + " " + target.lowercased()
            let risky = Self.riskyWords.contains { labelWords.contains($0) }
            let run: () -> Void = {
                Task { @MainActor in
                    await KeyDoCompanion.shared.fly(to: center, caption: "Clicking \(hit.label)")
                    KeyDoCompanion.shared.press(hit)
                    self.say("Clicked \u{201C}\(hit.label)\u{201D} in \(name).")
                    KeyDoCompanion.shared.rest()
                }
            }
            if risky {
                self.start(Ask(title: "Click \u{201C}\(hit.label)\u{201D} in \(name)?", detail: "It looks like it sends, deletes or pays. Say yes or tap Click.", step: 1, of: 1, yesLabel: "Click"), steps: [run], finalWords: ["click", "confirm"])
            } else {
                run()
            }
        }
    }

    private func typeInto(_ string: String) {
        guard let app = ready() else { return }
        Task { @MainActor in
            await KeyDoCompanion.shared.bringForward(app)
            if KeyDoCompanion.focusIsPassword() { self.say("That is a password box. I never type into those."); return }
            await KeyDoCompanion.shared.type(string)
            self.say("Typed in \(app.localizedName ?? "that app").")
        }
    }

    private func pressKey(name: String, code: CGKeyCode) {
        guard let app = ready() else { return }
        Task { @MainActor in
            await KeyDoCompanion.shared.bringForward(app)
            KeyDoCompanion.shared.key(code)
            self.say("Pressed \(name) in \(app.localizedName ?? "that app").")
        }
    }

    private func scrollTarget(down: Bool) {
        guard let app = ready() else { return }
        let pid = app.processIdentifier
        Task { @MainActor in
            let center = KeyDoCompanion.windowCenter(pid: pid)
            await KeyDoCompanion.shared.scroll(lines: down ? -5 : 5, near: center)
            self.say("Scrolled \(down ? "down" : "up") in \(app.localizedName ?? "that app").")
        }
    }
}
