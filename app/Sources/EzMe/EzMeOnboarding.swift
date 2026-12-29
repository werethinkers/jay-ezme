// First-launch welcome: seven short steps (welcome, what you get, Pro, permissions, connectors, learn, try it now),
// in the same order as a Raycast first run but in KeyDo's own Butter colours. It never touches the key tap itself; it only
// asks macOS for permissions through the same calls the Setup page already uses.
import SwiftUI
import AppKit
import AVFoundation
import Contacts
import IOKit.hid
import ServiceManagement
import Carbon.HIToolbox

/// ⌘Space (or ⌘K, chosen in Settings) opens the KeyDo popup from any app, in addition to the backslash. A registered system hot key, so it needs no key tap and
/// cannot hold back any other key.
enum KeyDoCommandK {
    static let key = "keydoCommandK"
    /// "space" (Command-Space, the default), "k" (Command-K) or "off". The backslash always works.
    static let modeKey = "keydoPopupHotKey"
    private static var ref: EventHotKeyRef?
    private static var handler: EventHandlerRef?
    static var mode: String { UserDefaults.standard.string(forKey: modeKey) ?? ((UserDefaults.standard.object(forKey: key) as? Bool) == false ? "off" : "space") }
    static var enabled: Bool { mode != "off" }
    static var label: String { mode == "k" ? "\u{2318}K" : "\u{2318}Space" }
    static let spotlightSettings = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!

    @MainActor static func apply() { uninstall(); install() }

    @MainActor static func install() {
        guard ref == nil, enabled else { return }
        if let old = handler { RemoveEventHandler(old); handler = nil }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            guard hk.signature == OSType(0x4B44_434B) else { return OSStatus(eventNotHandledErr) } // "KDCK"
            DispatchQueue.main.async { NotificationCenter.default.post(name: .miniJOpenPicker, object: nil, userInfo: ["hotkey": true]) }
            return noErr
        }, 1, &spec, nil, &handler)
        let id = EventHotKeyID(signature: OSType(0x4B44_434B), id: 1)
        RegisterEventHotKey(UInt32(mode == "k" ? kVK_ANSI_K : kVK_Space), UInt32(cmdKey), id, GetApplicationEventTarget(), 0, &ref)
    }

    @MainActor static func uninstall() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
}

/// What the welcome asks the main window to do.
struct KeyDoOnboardingActions {
    var requestAccessibility: () -> Void
    var requestInputMonitoring: () -> Void
    var finish: (_ goTo: String?) -> Void
}

struct KeyDoOnboardingView: View {
    let actions: KeyDoOnboardingActions
    @State private var step = 0
    @State private var accessibility = AXIsProcessTrusted()
    @State private var inputMonitoring = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var contacts = CNContactStore.authorizationStatus(for: .contacts) == .authorized
    @State private var microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @AppStorage("keydoFilesAsked") private var filesAsked = false
    @AppStorage(KeyDoCommandK.modeKey) private var hotKeyMode = "space"
    private let total = 7
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Butter.butter.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: 20)
                page.frame(maxWidth: 620).padding(.horizontal, 30)
                Spacer(minLength: 20)
                footer
            }
        }
        .onReceive(timer) { _ in refresh() }
        .animation(.easeInOut(duration: 0.18), value: step)
    }

    // MARK: Pages

    @ViewBuilder private var page: some View {
        switch step {
        case 0: welcome
        case 1: outOfTheBox
        case 2: unlockMore
        case 3: permissions
        case 4: connectors
        case 5: stayInTouch
        default: tryItNow
        }
    }

    private func heading(_ title: String, _ sub: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(ZervaFonts.text(30, .bold)).foregroundStyle(Butter.cocoa).multilineTextAlignment(.center)
            Text(sub).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa.opacity(0.7)).multilineTextAlignment(.center)
        }
    }

    private var welcome: some View {
        VStack(spacing: 22) {
            if let icon = keyDoIconImage() {
                Image(nsImage: icon).resizable().scaledToFit().frame(width: 84, height: 84)
            }
            heading("Your Mac. Faster.", "Type a short word anywhere and KeyDo fills in the rest. Your words, your collections, your cards, one key away.")
            HStack(spacing: 10) {
                Button("Sign in") { step = 1 }.buttonStyle(KDQuietButton())
                Button("Get started") { step = 1 }.buttonStyle(KDPrimaryButton())
            }
        }
    }

    private struct Feature: Identifiable { var id: String { title }; var icon: String; var title: String; var line: String }

    private func grid(_ items: [Feature]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(items) { f in
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: f.icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.burnt)
                    Text(f.title).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa)
                    Text(f.line).font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading).padding(12)
                .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
            }
        }
    }

    private var outOfTheBox: some View {
        VStack(spacing: 22) {
            heading("Out of the box", "Everything below works the moment you finish this tour.")
            grid([
                Feature(icon: "bolt.fill", title: "Shortcuts", line: "Type \\ then a short word anywhere."),
                Feature(icon: "square.stack.3d.up.fill", title: "Collections", line: "Folders of shortcuts: people, products, replies."),
                Feature(icon: "photo.on.rectangle.angled", title: "Media", line: "Paste pictures, sounds and videos in one tap."),
                Feature(icon: "clock.badge.checkmark.fill", title: "Live values", line: "Today's date and time fill in by themselves."),
                Feature(icon: "globe", title: "Browse", line: "A browser with tabs and an AI side panel."),
                Feature(icon: "folder.fill", title: "My Files", line: "Find and organise files, contacts and links."),
            ])
        }
    }

    private var unlockMore: some View {
        VStack(spacing: 22) {
            heading("Unlock a new level of productivity", "Build your own tools from your own data.")
            grid([
                Feature(icon: "wand.and.stars", title: "Shortcut Builder", line: "Turn people, pictures, past and present into shortcuts."),
                Feature(icon: "party.popper.fill", title: "WishStudio", line: "Cards, quotes, messages and more from any background."),
                Feature(icon: "paintpalette.fill", title: "AppDesigner", line: "Design apps by voice. Fill boxes from your data."),
                Feature(icon: "mic.fill", title: "Voice", line: "Say it and KeyDo types it or opens the page."),
                Feature(icon: "icloud.fill", title: "Cloud sync", line: "Your library on every Mac you sign in on."),
                Feature(icon: "sparkles", title: "Ask KeyDo", line: "Say what you want. KeyDo shows which app helps."),
            ])
        }
    }

    private var permissions: some View {
        VStack(spacing: 18) {
            heading("Unlock the full potential", "KeyDo asks only for what it needs. You can change any of these later in Setup.")
            VStack(spacing: 0) {
                toggleRow("power", "Open at login", "Start KeyDo when you log in, so \\ and ⌘Space always work.", on: $openAtLogin) { on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { openAtLogin = SMAppService.mainApp.status == .enabled }
                }
                Divider().overlay(Butter.cocoa.opacity(0.1))
                row("hand.raised.fill", "Accessibility", "Required to type the shortcut for you in other apps.", required: true, granted: accessibility) { actions.requestAccessibility() }
                Divider().overlay(Butter.cocoa.opacity(0.1))
                row("keyboard", "Input Monitoring", "Lets KeyDo notice the backslash. If it is not listed, add KeyDo with +.", required: false, granted: inputMonitoring) { actions.requestInputMonitoring() }
                Divider().overlay(Butter.cocoa.opacity(0.1))
                row("folder", "Files and Folders", "Desktop, Documents and Downloads, for My Files and previews.", required: false, granted: filesAsked) { askFiles() }
                Divider().overlay(Butter.cocoa.opacity(0.1))
                row("person.crop.circle", "Contacts", "To turn your Mac contacts into shortcuts.", required: false, granted: contacts) {
                    CNContactStore().requestAccess(for: .contacts) { ok, _ in DispatchQueue.main.async { contacts = ok } }
                }
                Divider().overlay(Butter.cocoa.opacity(0.1))
                row("mic", "Microphone", "Only for voice commands and dictation.", required: false, granted: microphone) {
                    AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { microphone = ok } }
                }
            }
            .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
        }
    }

    private var connectors: some View {
        VStack(spacing: 22) {
            heading("Connect what you already use", "Google, Zoho and other tools can feed your shortcuts, so everything around you becomes a shortcut.")
            grid([
                Feature(icon: "person.2.fill", title: "Contacts", line: "Mac, Google and Zoho contacts."),
                Feature(icon: "doc.fill", title: "Files", line: "Drive, Dropbox and your folders."),
                Feature(icon: "map.fill", title: "Maps", line: "Places you go, saved as shortcuts."),
            ])
            HStack(spacing: 10) {
                Button("I'll do this later") { step += 1 }.buttonStyle(KDQuietButton())
                Button("Open Connectors") { actions.finish("Connectors") }.buttonStyle(KDPrimaryButton())
            }
        }
    }

    private var stayInTouch: some View {
        VStack(spacing: 22) {
            heading("Learn it in minutes", "Seven short lessons show how to turn people, places and papers into shortcuts and collections.")
            grid([
                Feature(icon: "graduationcap.fill", title: "Learn", line: "Short lessons inside KeyDo."),
                Feature(icon: "book.fill", title: "Guide", line: "A picture guide to every page."),
                Feature(icon: "questionmark.bubble.fill", title: "Ask KeyDo", line: "Ask in your own words."),
            ])
            HStack(spacing: 10) {
                Button("Maybe later") { step += 1 }.buttonStyle(KDQuietButton())
                Button("Open Learn") { actions.finish("Learn") }.buttonStyle(KDPrimaryButton())
            }
        }
    }

    private func keyCap(_ text: String) -> some View {
        Text(text).font(KeyDoType.title).foregroundStyle(Butter.cocoa)
            .frame(minWidth: 52, minHeight: 52).padding(.horizontal, 6)
            .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.15), lineWidth: 0.5))
    }

    private var tryItNow: some View {
        VStack(spacing: 22) {
            heading("Try it now", "Press ⌘Space or the backslash key in any app to open KeyDo.")
            HStack(spacing: 16) {
                HStack(spacing: 6) { keyCap("⌘"); keyCap("Space") }
                Text("or").font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa.opacity(0.6))
                keyCap("\\")
            }
            KDSegmentedPicker(selection: $hotKeyMode, options: [KDSegmentOption(value: "space", title: "\u{2318}Space", icon: nil), KDSegmentOption(value: "k", title: "\u{2318}K", icon: nil), KDSegmentOption(value: "off", title: "Off", icon: nil)], label: "Open KeyDo with").frame(maxWidth: 300).foregroundStyle(Butter.cocoa)
                .onChange(of: hotKeyMode) { _ in KeyDoCommandK.apply() }
            Text("\u{2318}Space is Spotlight's shortcut. To give it to KeyDo, turn off Spotlight's shortcut in System Settings, Keyboard, Keyboard Shortcuts, Spotlight. The backslash always works.")
                .font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa.opacity(0.75)).multilineTextAlignment(.center).frame(maxWidth: 420)
            Button("Open Keyboard settings") { NSWorkspace.shared.open(KeyDoCommandK.spotlightSettings) }.buttonStyle(.link)
            Button("Open KeyDo") { actions.finish(nil) }.buttonStyle(KDPrimaryButton())
        }
    }

    // MARK: Rows

    private func row(_ icon: String, _ title: String, _ line: String, required: Bool, granted: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Butter.burnt).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa)
                    if required { Text("Required").font(ZervaFonts.text(10, .semibold)).foregroundStyle(Butter.burnt) }
                }
                Text(line).font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if granted {
                Label("Granted", systemImage: "checkmark.circle.fill").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Color(red: 0.25, green: 0.55, blue: 0.3))
            } else {
                Button("Grant Access", action: action).buttonStyle(KDQuietButton())
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private func toggleRow(_ icon: String, _ title: String, _ line: String, on: Binding<Bool>, change: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Butter.burnt).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa)
                Text(line).font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa.opacity(0.65))
            }
            Spacer(minLength: 8)
            Toggle("", isOn: on).labelsHidden().toggleStyle(.kdSwitch).tint(Butter.coral).onChange(of: on.wrappedValue) { change($0) }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                if step > 0 {
                    Button { step -= 1 } label: { Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold)).frame(width: 26, height: 26).contentShape(Rectangle()) }
                        .buttonStyle(.kdPress).foregroundStyle(Butter.cocoa).help("Back")
                }
                ForEach(0..<total, id: \.self) { i in
                    Capsule().fill(i <= step ? Butter.coral : Butter.cocoa.opacity(0.18)).frame(width: 22, height: 4)
                }
            }
            Spacer()
            if step == 3 {
                Button("Skip for now") { step += 1 }.buttonStyle(.kdPress).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa.opacity(0.6))
            }
            if step == 1 || step == 2 || step == 3 {
                Button("Continue") { step += 1 }.buttonStyle(KDPrimaryButton()).disabled(step == 3 && !accessibility)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 16)
    }

    // MARK: Helpers

    private func refresh() {
        accessibility = AXIsProcessTrusted()
        inputMonitoring = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
        contacts = CNContactStore.authorizationStatus(for: .contacts) == .authorized
        microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        openAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// macOS has no "ask for folders" call: reading each folder is what shows its own prompt.
    private func askFiles() {
        let fm = FileManager.default
        for dir in [FileManager.SearchPathDirectory.desktopDirectory, .documentDirectory, .downloadsDirectory] {
            if let url = fm.urls(for: dir, in: .userDomainMask).first { _ = try? fm.contentsOfDirectory(atPath: url.path) }
        }
        filesAsked = true
    }
}

private struct KDPrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.onCoral)
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Butter.coral.opacity(!enabled ? 0.4 : (configuration.isPressed ? 0.8 : 1))))
            .kdSquash(configuration.isPressed).kdMagnetic()
    }
}

private struct KDQuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Butter.cream.opacity(configuration.isPressed ? 0.7 : 1)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.15), lineWidth: 0.5))
            .kdSquash(configuration.isPressed)
    }
}

/// Settings: how KeyDo is invoked, the old Wish Studio switch and the welcome tour.
struct KeyDoLaunchSettings: View {
    @AppStorage(KeyDoCommandK.modeKey) private var hotKeyMode = "space"
    var replayWelcome: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            KDSegmentedPicker(selection: $hotKeyMode, options: [KDSegmentOption(value: "space", title: "\u{2318}Space", icon: nil), KDSegmentOption(value: "k", title: "\u{2318}K", icon: nil), KDSegmentOption(value: "off", title: "Off (backslash only)", icon: nil)], label: "Open KeyDo in any app with").onChange(of: hotKeyMode) { _ in KeyDoCommandK.apply() }
            Text("\u{2318}Space is Spotlight's shortcut: turn Spotlight's off in System Settings, Keyboard, Keyboard Shortcuts, Spotlight, so KeyDo can use it.").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            Button("Open Keyboard settings") { NSWorkspace.shared.open(KeyDoCommandK.spotlightSettings) }.buttonStyle(.link)
            Text("Every app is made in WishStudio's four steps: Prompt, Design, Activate, Use.").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            Button("Show the welcome tour again", action: replayWelcome).buttonStyle(.kdBordered)
        }
        .toggleStyle(.kdSwitch).tint(Butter.coral).padding(8)
    }
}
