// Illustrations for KeyDo. Six original pictures (home, create, manage, browse, setup, empty) drawn for KeyDo in the
// palette of the app (deep green ink, forest, burnt orange, sand, mint). They are PNG files in the app's Resources
// (KeyDoArt-<name>.png), so a missing file just shows nothing. A banner under the top bar shows the one that belongs
// to the tab you are on, with a headline in the same heavy, tight lettering. It can be hidden and shown again.
import SwiftUI
import AppKit

enum KeyDoArtScene: String { case home, create, manage, browse, setup, empty, clipboard, update, welcome, search, shortcuts }

@MainActor
enum KeyDoArtStore {
    private static var cache: [String: NSImage] = [:]
    static func image(_ scene: KeyDoArtScene) -> NSImage? {
        if let hit = cache[scene.rawValue] { return hit }
        guard let url = Bundle.main.url(forResource: "KeyDoArt-" + scene.rawValue, withExtension: "png"), let image = NSImage(contentsOf: url) else { return nil }
        cache[scene.rawValue] = image
        return image
    }
}

/// One illustration at a given height. Decorative: hidden from VoiceOver.
struct KeyDoArt: View {
    var scene: KeyDoArtScene
    var height: CGFloat = 120
    var body: some View {
        if let image = KeyDoArtStore.image(scene) {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFit().frame(height: height).accessibilityHidden(true)
        }
    }
}

/// The banner under the top bar: headline, one quiet line, and the illustration of the current tab.
struct KeyDoArtBanner: View {
    var section: String
    @AppStorage("keydoArtBanner") private var shown = true

    struct Look { var scene: KeyDoArtScene; var line1: String; var line2: String; var note: String }

    /// The picture and words for one tab (also used by the tour). A few tabs have their own picture; the rest follow their area.
    static func look(for section: String) -> Look {
        switch section {
        case "Clipboard", "Clipboard Dashboard": return Look(scene: .clipboard, line1: "Copy once.", line2: "Find it again.", note: "Everything you copy, kept for you, with counts and patterns.")
        case "Collection Builder", "My shortcuts", "Collections": return Look(scene: .shortcuts, line1: "Say it once.", line2: "Type it in a tap.", note: "Turn the words you repeat into shortcuts and collections.")
        default: break
        }
        let area = section == "Home" ? "Home" : (ButterNav.areas.first(where: { $0.items.contains(where: { $0.id == section }) })?.id ?? "Home")
        switch area {
        case "Create": return Look(scene: .create, line1: "Make it once.", line2: "Reuse it forever.", note: "Cards, apps, prompts and shortcuts, built with a little help.")
        case "Manage": return Look(scene: .manage, line1: "Find it fast.", line2: "Keep it tidy.", note: "Your files, clipboard, contacts and links, all in one place.")
        case "Browse": return Look(scene: .browse, line1: "Look it up.", line2: "Keep what you find.", note: "A browser that knows your shortcuts.")
        case "Setup": return Look(scene: .setup, line1: "Make it yours.", line2: "Set it once.", note: "Keys, voice, looks and accounts.")
        default: return Look(scene: .home, line1: "Type less.", line2: "Say more.", note: "Shortcuts, prompts and cards, one backslash away.")
        }
    }

    private var look: Look { Self.look(for: section) }

    var body: some View {
        VStack(spacing: 0) {
            if shown { expanded } else { collapsed }
            Rectangle().fill(Butter.cocoa.opacity(0.1)).frame(height: 0.5)
        }
        .background(Butter.cream)
    }

    private var expanded: some View {
        let l = look
        let isHome = l.scene == .home
        return HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(l.line1).font(ZervaFonts.display(isHome ? 34 : 28)).tracking(-1.0).foregroundStyle(Butter.cocoa)
                Text(l.line2).font(ZervaFonts.display(isHome ? 34 : 28)).tracking(-1.0).foregroundStyle(Butter.burnt)
                Text(l.note).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted).lineLimit(2).padding(.top, 2)
            }
            Spacer(minLength: 12)
            KeyDoArt(scene: l.scene, height: isHome ? 128 : 92)
        }
        .padding(.leading, 22).padding(.trailing, 44).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            Button { withAnimation(.easeInOut(duration: 0.18)) { shown = false } } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Butter.inkMuted).frame(width: 24, height: 24)
                    .background(Circle().fill(Butter.surface.opacity(0.8)))
            }
            .buttonStyle(.kdPress).padding(8).help("Hide the illustration (a small bar stays to bring it back)")
        }
        .transition(.opacity)
    }

    private var collapsed: some View {
        Button { withAnimation(.easeInOut(duration: 0.18)) { shown = true } } label: {
            HStack(spacing: 6) {
                Image(systemName: "photo.on.rectangle.angled").font(.system(size: 11, weight: .semibold))
                Text("Show illustration").font(ZervaFonts.text(12, .semibold))
                Spacer()
            }
            .foregroundStyle(Butter.inkMuted).padding(.horizontal, 22).padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
    }
}

/// An empty list or screen: a picture and two lines, instead of a grey system symbol. Same call shape as ContentUnavailableView.
struct KeyDoEmptyState: View {
    var title: String
    var systemImage: String
    var description: Text?
    init(_ title: String, systemImage: String, description: Text? = nil) { self.title = title; self.systemImage = systemImage; self.description = description }
    private var scene: KeyDoArtScene { systemImage.contains("magnifyingglass") ? .search : (systemImage.contains("doc") || systemImage.contains("clock") ? .clipboard : .empty) }
    var body: some View {
        VStack(spacing: 8) {
            KeyDoArt(scene: scene, height: 120)
            Text(title).font(ZervaFonts.text(18, .bold)).foregroundStyle(Butter.cocoa).multilineTextAlignment(.center)
            if let description { description.font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(16).frame(maxWidth: .infinity)
    }
}
