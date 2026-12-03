// An app in its own window, so two things can be open side by side (a Wish Studio card next to the browser, say).
// The window shares the library that is open in the main KeyDo window; it does not load a second copy. Pages that need the
// main window's own tools (AppBuilder, Collection Builder, My Files, Ez Tools) stay in the main window for now.
import SwiftUI
import AppKit

struct AppWindowView: View {
    let section: String
    @State private var db: DB? = AppDesignContext.shared.db

    /// The pages that can open in their own window.
    static let supported: Set<String> = ["WishStudio", "AppDesigner", "Ask KeyDo"]

    var body: some View {
        Group {
            if let db {
                AppWindowBody(db: db, section: section)
            } else {
                VStack(spacing: 10) {
                    Text("Open the main KeyDo window first").font(.system(size: 15, weight: .semibold))
                    Text("This window uses your library, which is open in the main KeyDo window.").font(.system(size: 12)).foregroundStyle(.secondary)
                    Button("Try again") { db = AppDesignContext.shared.db }
                }.padding(40)
            }
        }
        .background(Butter.butter)
        .frame(minWidth: 900, minHeight: 600)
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
        default:
            ZStack(alignment: .topLeading) {
                WishStudioWorkspace(directory: db.dir, collections: db.visibleCollections, records: db.collectionRecords, clips: db.clips)
                ProLockOverlay(feature: .fullWishStudio)
            }
        }
    }
}
