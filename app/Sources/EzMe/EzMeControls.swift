// EzMeControls.swift
// One look for the plain controls: text fields, text areas and boxes. They follow light and dark by themselves.
// Also the window without a title strip, so the dock hangs from the very top.
import SwiftUI
import AppKit

extension Butter {
    /// The inside of a field you can type in.
    static let field = pair(0xFFFFFF, 0x1A1D21)
    static let fieldLine = pair(0xBFC6CB, 0x434A52)
}

// MARK: - Text fields

/// A roomy field with a thin outline. It replaces the system's small square field in every tool.
struct KDFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .textFieldStyle(.plain)
            .foregroundStyle(Butter.cocoa)
            .padding(.horizontal, 10).padding(.vertical, 6.5)
            .background(Butter.field, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Butter.fieldLine, lineWidth: 1))
    }
}

extension TextFieldStyle where Self == KDFieldStyle {
    static var kdField: KDFieldStyle { KDFieldStyle() }
}

extension View {
    /// The same field look around a text area. The area itself must hide its own background.
    func kdTextBox() -> some View {
        self.padding(7)
            .background(Butter.field, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Butter.fieldLine, lineWidth: 1))
    }
}

/// The money sign of the person's own country, for new bills and offers.
enum KDMoney { static let sign: String = Locale.current.currencySymbol ?? "$" }

// MARK: - Boxes

/// A white (or dark) card with a bold title, in place of the system's grey box.
struct KDBoxStyle: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            configuration.label.font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa)
            configuration.content
        }
        .padding(16)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - The window

/// Puts the red, yellow and green buttons on the same line as the dock. Nothing here handles keys.
@MainActor enum KDWindowChrome {
    static let barHeight: CGFloat = 52
    private static var tokens: [NSObjectProtocol] = []

    static func adopt(_ window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = false
        KDMainWindow.keep(window)
        place(window)
        guard tokens.isEmpty else { return }
        for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didExitFullScreenNotification, NSWindow.didEndLiveResizeNotification] {
            tokens.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak window] _ in
                MainActor.assumeIsolated { if let window { place(window) } }
            })
        }
    }

    private static func place(_ window: NSWindow) {
        guard !window.styleMask.contains(.fullScreen),
              let close = window.standardWindowButton(.closeButton), let small = window.standardWindowButton(.miniaturizeButton), let zoom = window.standardWindowButton(.zoomButton),
              let bar = close.superview, let box = bar.superview else { return }
        var frame = box.frame
        frame.size.height = barHeight
        frame.origin.y = window.frame.height - barHeight
        if box.frame != frame { box.frame = frame }
        for (index, button) in [close, small, zoom].enumerated() {
            let spot = NSPoint(x: 20 + CGFloat(index) * 20, y: (barHeight - button.frame.height) / 2)
            if button.frame.origin != spot { button.setFrameOrigin(spot) }
        }
    }
}

/// KeyDo's main window. Closing it only hides it: the \ popup, the island and talking are answered from this window,
/// so when it was really closed, typing \ did nothing until KeyDo was opened again.
@MainActor enum KDMainWindow {
    private(set) static weak var window: NSWindow?
    private static var keepers: [Keeper] = []

    /// Stands in front of SwiftUI's own window delegate and answers one question itself. Everything else goes on to SwiftUI.
    private final class Keeper: NSObject, NSWindowDelegate {
        weak var inner: AnyObject?
        init(_ inner: AnyObject?) { self.inner = inner; super.init() }

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            if sender.styleMask.contains(.fullScreen) {
                // A full screen window has its own space. Leave it first, or an empty black space stays behind.
                sender.toggleFullScreen(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { sender.orderOut(nil); Self.tell() }
            } else {
                sender.orderOut(nil)
                Self.tell()
            }
            return false
        }
        private static func tell() { NotificationCenter.default.post(name: .keydoMainWindowHidden, object: nil) }

        override func responds(to selector: Selector!) -> Bool { super.responds(to: selector) || (inner?.responds(to: selector) ?? false) }
        override func forwardingTarget(for selector: Selector!) -> Any? { inner }
    }

    static func keep(_ window: NSWindow) {
        // A second main window may close for real; the first one stays.
        guard self.window == nil || self.window === window else { return }
        self.window = window
        window.isReleasedWhenClosed = false
        guard !(window.delegate is Keeper) else { return }
        let keeper = Keeper(window.delegate)
        keepers = [keeper]
        window.delegate = keeper
    }

    /// Brings the window forward, also when it was closed or put in the Dock.
    static func show() {
        NSApp.activate(ignoringOtherApps: true)
        guard let window = window ?? NSApp.windows.first(where: { !($0 is NSPanel) && $0.canBecomeMain }) else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }
}

extension Notification.Name {
    static let keydoMainWindowHidden = Notification.Name("KeyDoMainWindowHidden")
}

/// Finds the window a view is in, once.
struct KDWindowFinder: NSViewRepresentable {
    var found: @MainActor (NSWindow) -> Void

    final class Finder: NSView {
        var found: (@MainActor (NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, let found else { return }
            self.found = nil
            DispatchQueue.main.async { MainActor.assumeIsolated { found(window) } }
        }
    }
    func makeNSView(context: Context) -> Finder { let view = Finder(); view.found = found; return view }
    func updateNSView(_ view: Finder, context: Context) {}
}

/// Dragging the empty part of the top bar moves the window; a double click zooms it, like any title bar.
struct KDDragArea: NSViewRepresentable {
    final class Area: NSView {
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: event) }
        }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ view: Area, context: Context) {}
}
