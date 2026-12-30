// EzMeStillWindow.swift
// KeyDo sets the size of its small windows itself. When a SwiftUI view is a window's own content view, macOS also resizes that
// window to follow the view, even in the middle of an animation. The two can then push each other round and round until the app
// is stopped (seen in the invoice window on 29 December 2026). With a plain view in between, the SwiftUI view cannot reach the window.
import SwiftUI

final class KDStillView: NSView {
    private let inner: NSView

    init<Content: View>(_ host: NSHostingView<Content>) {
        host.sizingOptions = []
        inner = host
        super.init(frame: host.frame)
        host.autoresizingMask = [.width, .height]
        addSubview(host)
    }
    required init?(coder: NSCoder) { nil }

    override func resizeSubviews(withOldSize oldSize: NSSize) { inner.frame = bounds }
    override func layout() { super.layout(); if inner.frame != bounds { inner.frame = bounds } }
    /// This layer is never pressed itself: beside the drawing, the window is empty.
    override func hitTest(_ point: NSPoint) -> NSView? { let hit = super.hitTest(point); return hit === self ? nil : hit }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
