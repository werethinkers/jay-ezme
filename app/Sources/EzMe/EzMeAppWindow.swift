// An app in its own window, so two things can be open side by side (a Wish Studio card next to the browser, say).
// The window shares the library that is open in the main KeyDo window; it does not load a second copy. Pages that need the
// main window's own tools (My Files, Ez Tools, Shortcut ideas) stay in the main window for now. Saving from a window goes
// through KeyDoWindowBridge, so it lands in the same library as the main window.
import SwiftUI
import AppKit

struct AppWindowView: View {
    let section: String
    @State private var db: DB? = AppDesignContext.shared.db

    /// The pages that can open in their own window.
    static let supported: Set<String> = ["WishStudio", "AppDesigner", "Ask KeyDo", "AppBuilder", "Collection Builder", "Marketplace", "Ezyourlife apps", "My Files", "Ez Studio", "Apps & links", "Desktop apps", "Clipboard", "API configuration", "KeyDo credits", "Connectors", "Learn", "User guide"]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                KeyDoBrandMark(height: 24)
                Text(KeyDoVoiceWindows.title(section)).font(ZervaFonts.display(18)).tracking(-0.3).foregroundStyle(Butter.cocoa)
                Spacer()
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(Butter.cream)
            Rectangle().fill(Butter.honey).frame(height: 1)
            windowContent
        }
        .background(Butter.butter)
        .frame(minWidth: 900, minHeight: 600)
    }

    private var windowContent: some View {
        Group {
            if let db {
                AppWindowBody(db: db, section: section)
            } else {
                VStack(spacing: 10) {
                    Text("Open the main KeyDo window first").font(ZervaFonts.text(15, .semibold))
                    Text("This window uses your library, which is open in the main KeyDo window.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
                    Button("Try again") { db = AppDesignContext.shared.db }
                }.padding(40)
            }
        }
    }
}

private struct AppWindowBody: View {
    @ObservedObject var db: DB
    let section: String

    var body: some View {
        switch section {
        case "AppDesigner":
            AppDesignerView(wishDirectory: db.dir, clips: db.clips, records: db.collectionRecords, collections: db.visibleCollections, definitions: db.collectionDefinitions)
        case "Ask KeyDo":
            KeyDoChatPage()
        case "AppBuilder", "Collection Builder", "My Files":
            let bridge = KeyDoWindowBridge.shared
            ZStack(alignment: .topLeading) {
                AIBuildersWorkspace(
                    attachmentDirectory: db.dir.appendingPathComponent("Attachments", isDirectory: true),
                    clips: db.clips, records: db.collectionRecords,
                    onEnsureCollections: { items in for item in items where !db.collections.contains(where: { $0.caseInsensitiveCompare(item) == .orderedSame }) { db.collections.append(item); AppCollections.register(item) } },
                    onSaveCollection: { clips, collection in bridge.commit?(clips, collection, nil, 0) },
                    onPublishCollection: { clips, collection, title, price in bridge.commit?(clips, collection, title, price) },
                    onInvoiceSave: { clip in bridge.saveClip?(clip) },
                    onOpenShortcuts: { query in db.search = query; bridge.goto?("My shortcuts") },
                    pinned: section == "My Files" ? "MyDatabase" : (section == "Collection Builder" ? "Collection Builder" : ""))
                if section == "AppBuilder" { ProLockOverlay(feature: .appBuilder) }
            }
        case "Clipboard":
            ClipboardHistoryView()
        case "API configuration":
            APIConfigurationView()
        case "KeyDo credits":
            ScrollView { CreditsView().padding(24) }
        case "Connectors":
            ConnectorsView(onImport: { clips, name in KeyDoWindowBridge.shared.commit?(clips, name, nil, 0) })
        case "Learn":
            LearnView(open: { target in KeyDoWindowBridge.shared.goto?(target) })
        case "User guide":
            HelpGuideView(showTour: {}, addShortcut: { KeyDoWindowBridge.shared.goto?("My shortcuts") }, showIdeas: { KeyDoWindowBridge.shared.goto?("Shortcut ideas") })
        case "Ez Studio":
            let bridge = KeyDoWindowBridge.shared
            ZStack(alignment: .topLeading) {
                EzStudioWorkspace(clips: db.availableClips,
                                  attachmentDirectory: db.dir.appendingPathComponent("Attachments", isDirectory: true),
                                  saveClip: { clip in bridge.saveClip?(clip) },
                                  replaceMedia: { source, paths in if let index = db.clips.firstIndex(where: { $0.id == source.id }) { db.clips[index].files = paths } },
                                  exportToDesktop: { source in bridge.exportStudio?(source) })
                ProLockOverlay(feature: .ezTools)
            }
        case "Apps & links":
            if let links = KeyDoWindowBridge.shared.appLinks {
                ScrollView { AppsLinksView(store: links, open: { url in KeyDoWindowBridge.shared.openSite?(url) }).padding(24) }
            } else { Text("Open the main KeyDo window first").padding(40) }
        case "Desktop apps":
            if let catalog = KeyDoWindowBridge.shared.desktopApps {
                DesktopAppsWorkspace(catalog: catalog, open: { app in KeyDoWindowBridge.shared.openDesktopApp?(app) }, refresh: { KeyDoWindowBridge.shared.refreshDesktop?() })
            } else { Text("Open the main KeyDo window first").padding(40) }
        case "Marketplace":
            let bridge = KeyDoWindowBridge.shared
            if let store = bridge.marketplace {
                MarketplaceView(db: db, store: store, seller: bridge.sellerName(),
                                onInstall: { pack in bridge.installPack?(pack) },
                                onPublish: { collection, title, price in bridge.publish?(collection, title, price) },
                                onShare: { listing in bridge.share?(listing) })
            } else { Text("Open the main KeyDo window first").padding(40) }
        case "Ezyourlife apps":
            EzyAppsView(onSaveShortcut: { clip in KeyDoWindowBridge.shared.ezySave?(clip) }).ezyLight()
        default:
            ZStack(alignment: .topLeading) {
                WishStudioWorkspace(directory: db.dir, collections: db.visibleCollections, records: db.collectionRecords, clips: db.clips)
                ProLockOverlay(feature: .fullWishStudio)
            }
        }
    }
}

/// The main KeyDo window hands its save, install and publish actions to this bridge, so a page open in its own window saves
/// into the very same library instead of keeping a second copy.
@MainActor final class KeyDoWindowBridge {
    static let shared = KeyDoWindowBridge()
    var commit: (([Clip], String, String?, Double) -> Void)?
    var saveClip: ((Clip) -> Void)?
    var ezySave: ((Clip) -> Void)?
    var installPack: ((String) -> Void)?
    var publish: ((String, String, Double) -> Void)?
    var share: ((MarketplaceListing) -> Void)?
    var goto: ((String) -> Void)?
    var marketplace: MarketplaceStore?
    var appLinks: EzMeAppLinks?
    var desktopApps: DesktopAppCatalog?
    var openSite: ((String) -> Void)?
    var openDesktopApp: ((DesktopApp) -> Void)?
    var refreshDesktop: (() -> Void)?
    var exportStudio: ((Clip) -> Void)?
    var sellerName: () -> String = { "" }
}
