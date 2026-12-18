// A small clipboard window that opens over any app with Control-Command-C. Pick an item with the arrow keys and Return,
// or press Command 1 to 9 for the latest ones, and it is pasted into the window you were using.
import SwiftUI
import AppKit
import Carbon.HIToolbox

enum KeyDoClipboardHotKey {
    static let key = "keydoClipboardHotKey"
    private static var ref: EventHotKeyRef?
    private static var handler: EventHandlerRef?
    private static var doubleCopyMonitor: Any?
    private static var lastCopy = Date.distantPast
    static var enabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    @MainActor static func apply() { enabled ? install() : uninstall() }

    @MainActor static func install() {
        guard ref == nil, enabled else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            guard hk.signature == OSType(0x4B44_4342) else { return OSStatus(eventNotHandledErr) } // "KDCB"
            DispatchQueue.main.async { KeyDoClipboardPanel.shared.toggle() }
            return noErr
        }, 1, &spec, nil, &handler)
        let id = EventHotKeyID(signature: OSType(0x4B44_4342), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | cmdKey), id, GetApplicationEventTarget(), 0, &ref)
        // Press Command-C twice quickly: the first copies as always, the second opens the clipboard window.
        // A global monitor only listens. It cannot swallow or change a key, so typing and copying are never blocked.
        if doubleCopyMonitor == nil {
            doubleCopyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
                guard !event.isARepeat, event.keyCode == UInt16(kVK_ANSI_C),
                      event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else { return }
                let now = Date()
                let quick = now.timeIntervalSince(lastCopy) < 0.45
                lastCopy = quick ? .distantPast : now
                if quick { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { if !KeyDoClipboardPanel.shared.isShowing { KeyDoClipboardPanel.shared.toggle() } } }
            }
        }
    }

    @MainActor static func uninstall() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        if let doubleCopyMonitor { NSEvent.removeMonitor(doubleCopyMonitor) }
        doubleCopyMonitor = nil
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
}

private final class ClipboardKeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor final class KeyDoClipboardPanel: NSObject, NSWindowDelegate {
    static let shared = KeyDoClipboardPanel()
    private var panel: NSPanel?
    private var returnApp: NSRunningApplication?

    var isShowing: Bool { panel != nil }

    func toggle() { isShowing ? close() : show() }

    func show() {
        guard panel == nil else { return }
        KeyDoClipboard.shared.start()
        returnApp = NSWorkspace.shared.frontmostApplication
        let size = NSSize(width: 560, height: 520)
        let p = ClipboardKeyPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.appearance = NSAppearance(named: .darkAqua)   // Zerva dark surface: always dark, so cream text stays readable
        p.isFloatingPanel = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.delegate = self
        p.contentView = NSHostingView(rootView: ClipboardPopupView(choose: { [weak self] entry in self?.paste(entry) }, close: { [weak self] in self?.close() }).keyDoThemed())
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        p.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2 + 60))
        panel = p
        p.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
    }

    func windowDidResignKey(_ notification: Notification) { close() }

    /// Puts the item on the clipboard and pastes it into the window the person was using.
    private func paste(_ entry: ClipboardEntry) {
        KeyDoClipboard.shared.copy(entry)
        let app = returnApp
        close()
        guard AXIsProcessTrusted() else { return } // Without that permission it is copied; the person presses Command V.
        app?.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let source = CGEventSource(stateID: .hidSystemState)
            let down = CGEvent(keyboardEventSource: source, virtualKey: UInt16(kVK_ANSI_V), keyDown: true)
            down?.flags = .maskCommand
            down?.post(tap: .cghidEventTap)
            let up = CGEvent(keyboardEventSource: source, virtualKey: UInt16(kVK_ANSI_V), keyDown: false)
            up?.flags = .maskCommand
            up?.post(tap: .cghidEventTap)
        }
    }
}

/// How one item looks in the list: a number for the latest nine, a small picture or icon, and one or two lines.
struct ClipboardRowLabel: View {
    let entry: ClipboardEntry
    let number: Int?
    var selected = false
    var dark = true
    private var fg: Color { dark ? Zerva.text : Butter.cocoa }
    private var fgMuted: Color { dark ? Zerva.muted : Butter.inkMuted }
    private var accent: Color { dark ? Zerva.accent : Butter.coral }

    var body: some View {
        HStack(spacing: 10) {
            Text(number.map(String.init) ?? "")
                .font(ZervaFonts.text(12, .heavy)).foregroundStyle(selected ? (dark ? Zerva.ink : Butter.cocoa) : fg)
                .frame(width: 22, height: 22)
                .background((selected ? accent : (dark ? Color.white.opacity(number == nil ? 0 : 0.10) : Butter.honey.opacity(number == nil ? 0 : 0.6))), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            if entry.isImage {
                ClipboardThumb(file: entry.imageFile).frame(width: 84, height: 56)
            } else {
                Image(systemName: entry.isLink ? "link" : "text.alignleft").foregroundStyle(fgMuted).frame(width: 18)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(!entry.title.isEmpty ? entry.title : (entry.isImage ? "Image" : entry.text.trimmingCharacters(in: .whitespacesAndNewlines)))
                    .font(entry.title.isEmpty ? KeyDoType.body : KeyDoType.rowTitle).foregroundStyle(fg).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                if !entry.title.isEmpty && !entry.isImage {
                    Text(entry.text.trimmingCharacters(in: .whitespacesAndNewlines)).font(KeyDoType.small).foregroundStyle(fgMuted).lineLimit(1)
                }
                Text((entry.app.isEmpty ? "" : entry.app + " \u{00B7} ") + entry.date.formatted(.relative(presentation: .named)) + "  \u{00B7}  " + displayTrigger(KeyDoClipboard.shared.suggestedShortcut(for: entry)))
                    .font(KeyDoType.caption).foregroundStyle(fgMuted)
            }
            if entry.pinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(accent) }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(selected ? (dark ? Color.white.opacity(0.09) : Butter.coral.opacity(0.14)) : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }
}

struct ClipboardPopupView: View {
    var choose: (ClipboardEntry) -> Void
    var close: () -> Void
    @ObservedObject private var store = KeyDoClipboard.shared
    @State private var query = ""
    @State private var selection = 0
    @FocusState private var focused: Bool

    private var shown: [ClipboardEntry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let all = store.openEntries
        let list = q.isEmpty ? all : all.filter { ($0.isImage ? "image picture screenshot" : $0.text.lowercased()).contains(q) || $0.app.lowercased().contains(q) }
        return Array(list.prefix(60))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard.fill").foregroundStyle(Zerva.accent)
                TextField("Search your clipboard", text: $query).textFieldStyle(.plain).font(ZervaFonts.text(16, .medium)).foregroundStyle(Zerva.text).focused($focused)
                    .onSubmit { pick(selection) }
                    .onChange(of: query) { _ in selection = 0 }
                    .onKeyPress(.downArrow) { move(1); return .handled }
                    .onKeyPress(.upArrow) { move(-1); return .handled }
                    .onExitCommand { close() }
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            Divider()
            if shown.isEmpty {
                Spacer()
                Text(store.openEntries.isEmpty ? "Nothing yet. Copy something and it appears here." : "No match.").font(KeyDoType.body).foregroundStyle(Zerva.muted)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(shown.enumerated()), id: \.element.id) { index, entry in
                                HStack(spacing: 4) {
                                    ClipboardRowLabel(entry: entry, number: index < 9 ? index + 1 : nil, selected: index == selection)
                                        .onTapGesture { pick(index) }
                                    ClipboardRowTools(entry: entry, dark: true).padding(.trailing, 8)
                                }
                                .id(entry.id)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: selection) { value in if value < shown.count { proxy.scrollTo(shown[value].id) } }
                }
            }
            Divider()
            HStack(spacing: 14) {
                Text("\u{2318}1\u{2013}9 paste the latest").font(KeyDoType.caption)
                Text("\u{2191}\u{2193} choose \u{00B7} Return pastes").font(KeyDoType.caption)
                Spacer()
                Text("Esc closes").font(KeyDoType.caption)
            }
            .foregroundStyle(Zerva.muted).padding(.horizontal, 16).padding(.vertical, 8)
            // Command 1 to 9, kept out of sight.
            ZStack {
                ForEach(1..<10, id: \.self) { n in
                    Button("") { pick(n - 1) }.keyboardShortcut(KeyEquivalent(Character(String(n))), modifiers: .command)
                }
            }
            .frame(width: 0, height: 0).opacity(0)
        }
        .preferredColorScheme(.dark)
        .frame(width: 560, height: 520)
        .background(Zerva.bg, in: RoundedRectangle(cornerRadius: Zerva.bigRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Zerva.bigRadius, style: .continuous).stroke(Zerva.line, lineWidth: 1))
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true } }
    }

    private func move(_ delta: Int) {
        guard !shown.isEmpty else { return }
        selection = min(max(selection + delta, 0), shown.count - 1)
    }

    private func pick(_ index: Int) {
        guard index >= 0, index < shown.count else { return }
        choose(shown[index])
    }
}
