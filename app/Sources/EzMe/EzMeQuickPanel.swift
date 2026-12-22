// EzMeQuickPanel.swift
// Fn + Space in any app: a small panel with three tabs, Data, Apps and Templates. KeyDo listens while it is open, and a tap
// runs the same thing as saying or typing the command. It never takes the keyboard away from the app you are typing in.
import SwiftUI
import AppKit

extension Notification.Name {
    /// A phrase to run as if it had been spoken. The main window listens.
    static let keydoQuickRun = Notification.Name("KeyDoQuickRun")
}

@MainActor final class KeyDoQuickPanel {
    static let shared = KeyDoQuickPanel()
    private var panel: NSPanel?

    var isShowing: Bool { panel?.isVisible == true }

    func show() {
        if panel == nil {
            let host = NSHostingView(rootView: QuickPanelView(close: { [weak self] in self?.hide() }))
            host.frame = NSRect(x: 0, y: 0, width: 400, height: 330)
            let made = NSPanel(contentRect: host.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.contentView = host
            made.isOpaque = false
            made.backgroundColor = .clear
            made.hasShadow = true
            made.level = .floating
            made.hidesOnDeactivate = false
            made.isReleasedWhenClosed = false
            made.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            panel = made
        }
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.maxY - panel.frame.height - 70))
        }
        panel.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }
}

struct QuickPanelView: View {
    var close: () -> Void
    @ObservedObject private var voice = KeyDoVoice.shared
    @State private var tab = "Data"
    @State private var hint = ""

    private struct Item: Identifiable { let id = UUID(); let title: String; let symbol: String; let phrase: String; let say: String }

    private var listening: Bool { voice.phase == .listening && !voice.wakeOnly }

    private var items: [Item] {
        switch tab {
        case "Data":
            var list = [Item(title: "Connectors", symbol: "link", phrase: "open connectors", say: "open connectors"),
                        Item(title: "My Files", symbol: "folder.fill", phrase: "open my files", say: "open my files"),
                        Item(title: "Clipboard", symbol: "doc.on.clipboard", phrase: "open clipboard", say: "open clipboard")]
            for name in (UserDefaults.standard.stringArray(forKey: "ezmeShortcutCollections") ?? []).prefix(3) {
                list.append(Item(title: name, symbol: "tray.full.fill", phrase: "open " + name, say: "open " + name))
            }
            return list
        case "Apps":
            let apps = AppStudioVoice.entries().reduce(into: [String: AppStudioVoice.Entry]()) { if $0[$1.app] == nil { $0[$1.app] = $1 } }
            let cardApps = Set(CardTemplateStore.load().map { CardTemplateStore.appName(for: $0) })
            return apps.values.filter { !cardApps.contains($0.app) }.sorted { $0.app < $1.app }.prefix(6)
                .map { Item(title: $0.app, symbol: "bolt.fill", phrase: "open " + $0.app, say: $0.phrase) }
        default:
            return CardTemplateStore.load().prefix(6).map { card in
                let phrase = BuilderPhrases.phrases(for: CardTemplateStore.appName(for: card)).first ?? card.prefix
                return Item(title: card.name, symbol: "paintpalette.fill", phrase: "", say: phrase + " \u{2026}")
            }
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Circle().fill(listening ? Butter.coral : Butter.inkMuted.opacity(0.5)).frame(width: 12, height: 12)
                Text(voice.partial.isEmpty ? (listening ? "Listening" : "Paused") : voice.partial)
                    .font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer()
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 26, height: 26).background(Butter.cream, in: Circle()) }
                    .buttonStyle(.plain)
            }
            HStack(spacing: 4) {
                ForEach([("Data", "link"), ("Apps", "bolt.fill"), ("Templates", "paintpalette.fill")], id: \.0) { entry in
                    Button { tab = entry.0; hint = "" } label: {
                        Label(entry.0, systemImage: entry.1).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(tab == entry.0 ? Color(white: 0.1) : Butter.cocoa)
                            .frame(maxWidth: .infinity, minHeight: 30).background(tab == entry.0 ? Butter.coral : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3).background(Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
            let list = items
            if list.isEmpty {
                Text("Nothing here yet").font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).frame(maxWidth: .infinity, minHeight: 120)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(list) { item in chip(item) }
                }
            }
            Spacer(minLength: 0)
            HStack {
                Text(hint.isEmpty ? "Say it, or tap it" : hint).font(ZervaFonts.text(12, .semibold)).foregroundStyle(hint.isEmpty ? Butter.inkMuted : Butter.cocoa).lineLimit(1)
                Spacer()
                Button { AppStudioWindow.show(); close() } label: { Label("Set up", systemImage: "slider.horizontal.3").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.coralInk) }
                    .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(width: 400, height: 330)
        .background(Butter.butter, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        .environment(\.colorScheme, .light)
        .onChange(of: voice.phase) { _, phase in
            if phase == .off { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if KeyDoVoice.shared.phase == .off { close() } } }
        }
    }

    private func chip(_ item: Item) -> some View {
        Button {
            if item.phrase.isEmpty {
                hint = "Say: " + item.say
            } else {
                hint = item.title
                NSApp.activate(ignoringOtherApps: true)
                NotificationCenter.default.post(name: .keydoQuickRun, object: nil, userInfo: ["phrase": item.phrase])
                close()
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: item.symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(Butter.coralInk).frame(width: 26, height: 26)
                    .background(Butter.coral.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(item.title).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 40)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// App Studio in its own window, so it opens from any app.
@MainActor enum AppStudioWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let made = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            made.title = "App Studio"
            made.isReleasedWhenClosed = false
            made.contentView = NSHostingView(rootView: AppStudioView(onClose: { window?.close() }))
            made.center()
            window = made
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Sits invisibly in the main window and runs phrases sent from the quick panel.
struct QuickRunListener: View {
    var run: (String) -> Void
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .onReceive(NotificationCenter.default.publisher(for: .keydoQuickRun)) { note in
                if let phrase = note.userInfo?["phrase"] as? String { run(phrase) }
            }
    }
}
