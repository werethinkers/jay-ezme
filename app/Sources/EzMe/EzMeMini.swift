// EzMeMini.swift
// The very small popup that appears where you type. Press \ and it opens under the text cursor with the best matches.
// Apps that do not say where their cursor is get the same list from the island instead.
import SwiftUI
import AppKit

// MARK: - Where the cursor is

enum KDCaret {
    /// The text cursor in screen coordinates (origin at the bottom left), or nil when the app does not say.
    /// Asks the other app through Accessibility, so it runs away from the main thread and gives up quickly.
    static func find(screenTop: CGFloat) -> NSRect? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.1)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.1)
        let field = frame(element)
        // Some apps, WhatsApp among them, can give a place that is not in the box being typed in. Then the answer is not used.
        func usable(_ box: CGRect) -> Bool { Self.usable(box) && (field.map { $0.insetBy(dx: -30, dy: -30).intersects(box) } ?? true) }
        if let range = range(element) {
            if let box = box(element, CFRange(location: range.location, length: max(0, range.length))), usable(box) { return flip(box, screenTop) }
            // Many apps only answer for a letter, so ask for the one before the cursor and take its right edge.
            if range.location > 0, let box = box(element, CFRange(location: range.location - 1, length: 1)), usable(box) {
                return flip(CGRect(x: box.maxX, y: box.minY, width: 1, height: box.height), screenTop)
            }
        }
        // A one-line box without a cursor position: right under it.
        if let frame = field, frame.height > 10, frame.height < 80, frame.width > 40 { return flip(CGRect(x: frame.minX + 6, y: frame.minY, width: 1, height: frame.height), screenTop) }
        return nil
    }

    private static func usable(_ box: CGRect) -> Bool { box.height > 5 && box.height < 160 && box.origin.x.isFinite && box.origin.y.isFinite && !(box.origin.x == 0 && box.origin.y == 0) }
    private static func flip(_ box: CGRect, _ top: CGFloat) -> NSRect { NSRect(x: box.minX, y: top - box.maxY, width: max(1, box.width), height: box.height) }

    private static func range(_ element: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success, let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        return AXValueGetValue(value as! AXValue, .cfRange, &range) ? range : nil
    }

    private static func box(_ element: AXUIElement, _ range: CFRange) -> CGRect? {
        var range = range
        guard let ask = AXValueCreate(.cfRange, &range) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, ask, &value) == .success, let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var box = CGRect.zero
        return AXValueGetValue(value as! AXValue, .cgRect, &box) ? box : nil
    }

    private static func frame(_ element: AXUIElement) -> CGRect? {
        var place: CFTypeRef?, extent: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &place) == .success, AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &extent) == .success,
              let place, let extent, CFGetTypeID(place) == AXValueGetTypeID(), CFGetTypeID(extent) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(place as! AXValue, .cgPoint, &point), AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }
}

// MARK: - The window

/// The window never changes size. Only what is drawn in it does, so growing by a row is one smooth movement.
@MainActor final class KDMini {
    static let shared = KDMini()
    static let width: CGFloat = 296
    private static let room = CGSize(width: 340, height: 252)
    static let air: CGFloat = 22
    private(set) var above = false
    private lazy var window: PillWindow = {
        let made = PillWindow(contentRect: NSRect(origin: .zero, size: Self.room), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        made.contentView = KDStillView(KDMiniHost(rootView: KDMiniView(pill: PillCenter.shared, mini: KDMiniState.shared)))
        return made
    }()
    var view: NSView? { window.contentView }

    func show(at caret: NSRect) {
        let middle = NSPoint(x: caret.midX, y: caret.midY)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(middle) }) else { return }
        let free = screen.visibleFrame
        // Under the line being typed, or above it near the bottom of the screen.
        above = caret.minY - 210 < free.minY
        let x = min(max(free.minX - Self.air + 6, caret.minX - Self.air - 12), free.maxX - Self.room.width + Self.air - 6)
        let y = above ? caret.maxY + 6 - Self.air : caret.minY - 6 - Self.room.height + Self.air
        window.setFrameOrigin(NSPoint(x: x, y: y))
        KDMiniState.shared.above = above
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
        withAnimation(.easeOut(duration: 0.12)) { KDMiniState.shared.on = true }
    }

    func hide() {
        guard KDMiniState.shared.on else { return }
        window.ignoresMouseEvents = true
        withAnimation(.easeIn(duration: 0.09)) { KDMiniState.shared.on = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            if !KDMiniState.shared.on { self?.window.orderOut(nil) }
        }
    }
}

@MainActor final class KDMiniState: ObservableObject {
    static let shared = KDMiniState()
    @Published var on = false
    @Published var above = false
}

/// Presses next to the list belong to the app behind it.
private final class KDMiniHost: NSHostingView<KDMiniView> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview), tall = KDMiniList.height(PillCenter.shared)
        let fromTop = isFlipped ? local.y : bounds.height - local.y
        let depth = (KDMini.shared.above ? bounds.height - fromTop : fromTop) - KDMini.air
        guard KDMiniState.shared.on, depth >= 0, depth <= tall, local.x >= KDMini.air, local.x <= KDMini.air + KDMini.width else { return nil }
        return super.hitTest(point)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct KDMiniView: View {
    @ObservedObject var pill: PillCenter
    @ObservedObject var mini: KDMiniState

    var body: some View {
        VStack(spacing: 0) {
            if mini.above { Spacer(minLength: 0) }
            KDMiniList(pill: pill)
                .frame(width: KDMini.width, height: KDMiniList.height(pill), alignment: .top)
                .background(PillLook.panel)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
                .shadow(color: .black.opacity(0.30), radius: 11, y: 5)
                .scaleEffect(mini.on ? 1 : 0.96, anchor: mini.above ? .bottomLeading : .topLeading)
                .opacity(mini.on ? 1 : 0)
            if !mini.above { Spacer(minLength: 0) }
        }
        .padding(KDMini.air)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }
}

// MARK: - The list

/// The same few rows under the cursor and on the island.
struct KDMiniList: View {
    @ObservedObject var pill: PillCenter
    static let row: CGFloat = 33
    static let most = 5

    static func height(_ pill: PillCenter) -> CGFloat {
        let own: CGFloat = pill.capturing ? 32 : 0
        return own + (pill.rows.isEmpty ? 34 : CGFloat(min(most, pill.rows.count)) * row + 8)
    }

    var body: some View {
        VStack(spacing: 0) {
            if pill.capturing { own }
            if pill.rows.isEmpty { hint } else {
                VStack(spacing: 0) {
                    ForEach(Array(pill.rows.prefix(Self.most).enumerated()), id: \.offset) { index, row in KDMiniRow(row: row, chosen: index == pill.selected) }
                }
                .padding(4)
            }
        }
    }

    private var hint: some View {
        HStack(spacing: 0) {
            Text(pill.typed.isEmpty ? "Type a name" : "Nothing called \u{201C}\(pill.typed)\u{201D}").foregroundStyle(PillLook.cream)
            Text(pill.typed.isEmpty ? ", or hold \\ and talk" : "").foregroundStyle(PillLook.quiet)
            Spacer(minLength: 0)
        }
        .font(ZervaFonts.text(12.5, .medium)).lineLimit(1).padding(.horizontal, 13).frame(height: 34)
    }

    /// What is being typed, when the letters come to KeyDo and not to the app.
    private var own: some View {
        HStack(spacing: 7) {
            Image(systemName: "sparkle.magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(PillLook.coral)
            Text(pill.typed.isEmpty ? "Say it in your own words" : pill.typed + "|").foregroundStyle(pill.typed.isEmpty ? PillLook.quiet : PillLook.cream)
                .font(ZervaFonts.text(13, .medium)).lineLimit(1).truncationMode(.head)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).frame(height: 32)
    }
}

struct KDMiniRow: View {
    var row: PillRow
    var chosen: Bool
    @State private var hovering = false

    var body: some View {
        Button(action: row.run) {
            HStack(spacing: 9) {
                mark
                (Text(row.title).font(ZervaFonts.text(13, .semibold)).foregroundColor(PillLook.cream)
                    + Text(row.text.isEmpty || row.text == row.title ? "" : "  " + row.text).font(ZervaFonts.text(12)).foregroundColor(PillLook.quiet))
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                if chosen { Image(systemName: "return").font(.system(size: 10.5, weight: .bold)).foregroundStyle(PillLook.coral) }
            }
            .padding(.leading, 6).padding(.trailing, 9).frame(height: KDMiniList.row)
            .background(Color.white.opacity(chosen ? 0.14 : hovering ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .accessibilityLabel("\(row.title). \(row.text)")
    }

    private var mark: some View {
        Group {
            if let path = row.imagePath, let image = EzMeImageCache.load(contentsOfFile: path) { Image(nsImage: image).resizable().scaledToFill() }
            else if let web = row.webURL { WebsiteIcon(url: web, title: row.title, size: 15) }
            else { Image(systemName: row.symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(PillLook.coral) }
        }
        .frame(width: 22, height: 22).background(Color.white.opacity(0.10)).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
