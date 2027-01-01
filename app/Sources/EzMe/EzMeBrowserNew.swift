// EzMeBrowserNew.swift
// How the browser looks: a quiet list on the left with your sites, your tabs and your folders, one address bar, and the page on a sheet of its own.
// The list can be hidden; then the tabs stand in a row on top, as before.
import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers

// MARK: - The list on the left

struct KDBrowserRail: View {
    @ObservedObject var state: EzMeBrowserTabs
    /// The browser's own window: the three window buttons stand on top of the list.
    var window = false
    var hide: () -> Void
    var addSite: () -> Void
    var bring: () -> Void
    var newFolder: () -> Void
    var newGroup: (String) -> Void
    var renameGroup: (String) -> Void
    var history: () -> Void
    @AppStorage("keydoBrowserOpenFolders") private var openFolders = ""
    @State private var dragging: String?
    @State private var overSites = false
    @State private var loads = false
    @ObservedObject private var downloads = KDDownloads.shared

    private var sites: [EzMeSavedSite] { state.saved.filter { $0.id != EzMeBrowserTabs.homeTabID && $0.collection.caseInsensitiveCompare("Favorites") == .orderedSame } }
    private var folders: [String] {
        var names = state.collections.map { $0.title }.filter { $0.caseInsensitiveCompare("Favorites") != .orderedSame }
        for site in state.saved where site.collection.caseInsensitiveCompare("Favorites") != .orderedSame && !names.contains(where: { $0.caseInsensitiveCompare(site.collection) == .orderedSame }) { names.append(site.collection) }
        return names
    }
    private func isOpen(_ folder: String) -> Bool { openFolders.components(separatedBy: "\n").contains(folder) }
    private func flip(_ folder: String) {
        var list = openFolders.components(separatedBy: "\n").filter { !$0.isEmpty }
        if let at = list.firstIndex(of: folder) { list.remove(at: at) } else { list.append(folder) }
        withAnimation(.easeOut(duration: 0.16)) { openFolders = list.joined(separator: "\n") }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Spacer(minLength: 0)
                KDBarButton(symbol: "sidebar.left", help: "Hide the list  \u{21E7}\u{2318}L", action: hide)
                KDBarButton(symbol: "plus", help: "New tab  \u{2318}T") { state.newTab(); state.addressTurn += 1 }
            }
            .padding(.horizontal, 8).frame(height: 50).background { if window { KDDragArea() } }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    if state.isIncognito || state.isPrivateMode { privateLine }
                    tiles
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(state.orderedGroups, id: \.self) { group in
                            if !group.isEmpty { groupLine(group) }
                            if group.isEmpty || !state.collapsedTabGroups.contains(group) { ForEach(state.tabs.filter { (state.tabGroups[$0.id] ?? "") == group }) { tab in row(tab, group: group) } }
                        }
                    }
                    saved
                }
                .padding(.horizontal, 10).padding(.top, 2).padding(.bottom, 12)
            }
            foot
        }
        .frame(width: 236)
        .onDrop(of: [.text], isTargeted: nil) { _ in dragging = nil; return false }
    }

    private var privateLine: some View {
        HStack(spacing: 8) {
            Image(systemName: state.isPrivateMode ? "lock.fill" : "eye.slash.fill").font(.system(size: 12, weight: .semibold))
            Text(state.isPrivateMode ? "Private space" : "Incognito").font(ZervaFonts.text(13.5, .semibold))
            Spacer(minLength: 0)
            Button(state.isPrivateMode ? "Lock" : "Close") { if state.isPrivateMode { state.lockPrivateMode() } else { state.toggleIncognito() } }.buttonStyle(.kdPress).font(ZervaFonts.text(13, .semibold)).underline()
        }
        .foregroundStyle(Butter.chosenInk).padding(.horizontal, 12).frame(height: 36).background(Butter.chosen, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // Sites

    private var usual: [(title: String, url: String)] {
        let own: Set<String> = Set(sites.compactMap { SiteIconCache.host($0.url) })
        return KDBrowserStart.usual.filter { one in !own.contains(SiteIconCache.host(one.url) ?? "") }
    }
    private var tiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            ForEach(sites.prefix(16)) { site in
                Button { go(site.url) } label: {
                    tile(site.title, site.url)
                }
                .buttonStyle(.kdPress).help(site.title).accessibilityLabel(site.title)
                .contextMenu { siteMenu(site) }
            }
            // Until there are sites of your own, six that most people open every day.
            if sites.count < 2 { ForEach(usual, id: \.url) { site in Button { go(site.url) } label: { tile(site.title, site.url) }.buttonStyle(.kdPress).help(site.title).accessibilityLabel(site.title) } }
        }
        .onDrop(of: [.text], isTargeted: $overSites) { _ in
            defer { dragging = nil }
            guard let id = dragging, let tab = state.tabs.first(where: { $0.id == id }), tab.url.hasPrefix("http") else { return false }
            state.saveCurrent(title: tab.title, url: tab.url, tags: [], note: "", collection: "Favorites")
            return true
        }
    }
    private func tile(_ title: String, _ url: String) -> some View {
        WebsiteIcon(url: url, title: title, size: 22).frame(maxWidth: .infinity).frame(height: 44).background(Butter.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Butter.cocoa, lineWidth: overSites ? 1.5 : 0)).contentShape(Rectangle())
    }
    @ViewBuilder private func siteMenu(_ site: EzMeSavedSite) -> some View {
        Button("Open in a new tab") { state.newTab(site.url) }
        Menu("Move to") { ForEach(["Favorites"] + folders, id: \.self) { name in Button(name == "Favorites" ? "On top" : name) { if let at = state.saved.firstIndex(where: { $0.id == site.id }) { state.saved[at].collection = name } } } }
        Divider()
        Button("Remove", role: .destructive) { state.removeBookmark(site.id) }
    }
    /// A tab that shows this site already comes forward. Otherwise a new one.
    private func go(_ url: String) {
        let host = SiteIconCache.host(url)
        if let have = state.tabs.first(where: { $0.url.hasPrefix("http") && SiteIconCache.host($0.url) == host && KDPlace.plain($0.url).hasPrefix(KDPlace.plain(url)) }) { state.select(have.id) } else { state.newTab(url) }
    }

    // Tabs

    private func groupLine(_ group: String) -> some View {
        Button { withAnimation(.easeOut(duration: 0.16)) { state.toggleGroup(group) } } label: {
            HStack(spacing: 8) {
                Circle().fill(Self.colour(group)).frame(width: 9, height: 9).frame(width: 18)
                Text(group).font(ZervaFonts.text(13, .bold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Butter.inkMuted).rotationEffect(.degrees(state.collapsedTabGroups.contains(group) ? -90 : 0))
            }
            .padding(.horizontal, 9).frame(height: 30).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).padding(.top, 6)
        .contextMenu {
            Button("Rename group") { renameGroup(group) }
            Button("Ungroup") { for tab in state.tabs where state.tabGroups[tab.id] == group { state.assignGroup(tab.id, nil) } }
            Button("Keep as a folder") { state.ensureCollection(group); for tab in state.tabs where state.tabGroups[tab.id] == group && tab.url.hasPrefix("http") { state.saveCurrent(title: tab.title, url: tab.url, tags: [], note: "", collection: group) } }
            Divider()
            Button("Close these tabs", role: .destructive) { for tab in state.tabs where state.tabGroups[tab.id] == group { state.close(tab.id) } }
        }
    }
    /// The same colour for a name every time.
    static func colour(_ name: String) -> Color { [Butter.coral, Butter.teal, Butter.plum, Butter.leaf, Butter.rose][name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % 5] }

    /// A tab that was let go outside the list is not grey for ever.
    private func letGo() {
        Task { @MainActor in
            repeat { try? await Task.sleep(nanoseconds: 250_000_000) } while NSEvent.pressedMouseButtons & 1 == 1
            try? await Task.sleep(nanoseconds: 300_000_000)
            dragging = nil
        }
    }
    private func row(_ tab: EzMeBrowserTab, group: String) -> some View {
        KDTabRow(state: state, tab: tab, group: group)
            .opacity(dragging == tab.id ? 0.35 : 1)
            .onDrag { dragging = tab.id; letGo(); return NSItemProvider(object: tab.url as NSString) }
            .onDrop(of: [.text], delegate: KDTabDrop(target: tab.id, state: state, dragging: $dragging))
            .contextMenu {
                if tab.id != EzMeBrowserTabs.homeTabID {
                    Button("Duplicate") { state.duplicate(tab.id) }
                    Button("Put on top with my sites") { state.saveCurrent(title: tab.title, url: tab.url, tags: [], note: "", collection: "Favorites") }
                    Button("Show next to this page") { state.secondaryID = tab.id; state.splitEnabled = true }
                    Menu("Group") {
                        ForEach(state.orderedGroups.filter { !$0.isEmpty }, id: \.self) { name in Button(name) { state.assignGroup(tab.id, name) } }
                        if !group.isEmpty { Button("No group") { state.assignGroup(tab.id, nil) } }
                        Divider()
                        Button("New group\u{2026}") { newGroup(tab.id) }
                    }
                    Button("Copy the link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(tab.url, forType: .string); PillCenter.shared.done("Copied") }
                    Divider()
                    Button("Close") { state.close(tab.id) }
                    Button("Close all others") { state.closeOthers(tab.id) }
                }
                if !state.closed.isEmpty { Button("Bring back the closed tab") { state.reopen() } }
            }
    }

    // Folders

    @ViewBuilder private var saved: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Folders").font(ZervaFonts.text(13, .bold)).foregroundStyle(Butter.cocoa)
                Spacer(minLength: 0)
                Button(action: newFolder) { Image(systemName: "folder.badge.plus").font(.system(size: 13, weight: .medium)).foregroundStyle(Butter.cocoa).frame(width: 28, height: 26).contentShape(Rectangle()) }.buttonStyle(.kdPress).help("New folder").accessibilityLabel("New folder")
            }
            .padding(.leading, 9)
            ForEach(folders, id: \.self) { folder in
                let links = state.saved.filter { $0.collection.caseInsensitiveCompare(folder) == .orderedSame && $0.id != EzMeBrowserTabs.homeTabID }
                Button { flip(folder) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: isOpen(folder) ? "folder.fill" : "folder").font(.system(size: 13, weight: .medium)).foregroundStyle(Butter.cocoa).frame(width: 18)
                        Text(folder).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.cocoa).lineLimit(1)
                        Spacer(minLength: 0)
                        Text("\(links.count)").font(ZervaFonts.text(12, .medium)).foregroundStyle(Butter.inkMuted).monospacedDigit()
                    }
                    .padding(.horizontal, 9).frame(height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.kdPress)
                .contextMenu {
                    if !links.isEmpty { Button("Open all") { for site in links.prefix(12) { state.newTab(site.url) } } }
                    if links.isEmpty { Button("Remove this folder", role: .destructive) { state.collections.removeAll { $0.title.caseInsensitiveCompare(folder) == .orderedSame } } }
                }
                if isOpen(folder) {
                    ForEach(links) { site in
                        Button { go(site.url) } label: {
                            HStack(spacing: 9) {
                                WebsiteIcon(url: site.url, title: site.title, size: 16).frame(width: 18)
                                Text(site.title).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.cocoa).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.leading, 26).padding(.trailing, 9).frame(height: 30).contentShape(Rectangle())
                        }
                        .buttonStyle(.kdPress).help(site.url).contextMenu { siteMenu(site) }
                    }
                }
            }
            if folders.isEmpty, sites.count < 3 {
                Button(action: bring) { Label("Bring my Chrome bookmarks", systemImage: "square.and.arrow.down").font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.cocoa).padding(.horizontal, 9).frame(height: 32).contentShape(Rectangle()) }.buttonStyle(.kdPress)
            }
        }
    }

    // At the bottom

    private var foot: some View {
        HStack(spacing: 2) {
            if window {
                Button { NSApp.activate(ignoringOtherApps: true); KDMainWindow.show() } label: {
                    Group { if let icon = keyDoIconImage() { Image(nsImage: icon).resizable().scaledToFit() } else { Text("K").font(ZervaFonts.text(14, .bold)) } }.frame(width: 24, height: 24).frame(width: 34, height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.kdPress).help("Open KeyDo").accessibilityLabel("Open KeyDo")
            }
            KDBarButton(symbol: "clock", help: "History  \u{2318}Y", action: history)
            KDBarButton(symbol: downloads.busy ? "arrow.down.circle.fill" : "arrow.down.circle", help: "Downloads") { loads = true }
                .popover(isPresented: $loads, arrowEdge: .top) { KDDownloadList() }
            KDBarButton(symbol: "bookmark", help: "Add a site", action: addSite)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).frame(height: 46)
    }
}

private struct KDTabDrop: DropDelegate {
    let target: String
    let state: EzMeBrowserTabs
    @Binding var dragging: String?
    func dropEntered(info: DropInfo) { if let id = dragging, id != target { withAnimation(.easeOut(duration: 0.14)) { state.move(id, before: target) } } }
    func dropUpdated(info: DropInfo) -> DropProposal? { dragging == nil ? nil : DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { let had = dragging != nil; dragging = nil; return had }
}

private struct KDTabRow: View {
    @ObservedObject var state: EzMeBrowserTabs
    var tab: EzMeBrowserTab
    var group: String
    @State private var over = false
    private var chosen: Bool { state.selectedID == tab.id }
    private var start: Bool { tab.id == EzMeBrowserTabs.homeTabID || tab.url == EzMeBrowserTabs.homeURL }
    private var name: String { start ? "Start" : ["New tab", "Web page", "Loading\u{2026}", ""].contains(tab.title) ? (SiteIconCache.host(tab.url) ?? "New tab") : tab.title }

    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                if start { Image(systemName: "house").font(.system(size: 13, weight: .semibold)).foregroundStyle(Butter.cocoa) }
                else { KDTabIcon(id: tab.id, icon: state.icon(for: tab), name: name) }
            }
            .frame(width: 18, height: 18)
            Text(name).font(ZervaFonts.text(13.5, chosen ? .semibold : .medium)).foregroundStyle(Butter.cocoa).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
            if state.splitSecondary?.id == tab.id { Image(systemName: "rectangle.split.2x1").font(.system(size: 11, weight: .semibold)).foregroundStyle(Butter.teal) }
            if tab.id != EzMeBrowserTabs.homeTabID, over || chosen {
                Button { state.close(tab.id) } label: { Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 22, height: 22).contentShape(Rectangle()) }.buttonStyle(.kdPress).help("Close  \u{2318}W").accessibilityLabel("Close " + name)
            }
        }
        .padding(.leading, group.isEmpty ? 9 : 16).padding(.trailing, 5).frame(height: 36)
        .background(chosen ? Butter.surface : over ? Butter.cocoa.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(chosen ? 0.07 : 0), radius: 4, y: 1)
        .overlay(alignment: .leading) { if !group.isEmpty { Capsule().fill(KDBrowserRail.colour(group)).frame(width: 3, height: 18).padding(.leading, 5) } }
        .contentShape(Rectangle())
        .onHover { over = $0 }
        .onTapGesture { state.select(tab.id) }
        .help(tab.title)
        .accessibilityElement(children: .combine).accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// The site's icon, or a small wheel while its page comes.
private struct KDTabIcon: View {
    var id: String
    var icon: NSImage?
    var name: String
    @ObservedObject private var load = KDPageLoad.shared
    var body: some View { if load.progress[id] != nil { ProgressView().controlSize(.small).scaleEffect(0.62) } else { SiteIconView(icon: icon, title: name, size: 16) } }
}

/// Back, forward, and load again or stop. By itself, so a page that loads does not redraw the whole browser.
struct KDNavButtons: View {
    @ObservedObject var state: EzMeBrowserTabs
    @ObservedObject private var load = KDPageLoad.shared
    var body: some View {
        let id = state.selectedID, page = state.webViews[id], home = state.current?.url == EzMeBrowserTabs.homeURL, loading = load.progress[id] != nil
        KDBarButton(symbol: "chevron.left", help: "Back  \u{2318}[", able: !home && load.ways[id]?.back == true) { page?.goBack() }
        KDBarButton(symbol: "chevron.right", help: "Forward  \u{2318}]", able: !home && load.ways[id]?.forward == true) { page?.goForward() }
        KDBarButton(symbol: loading ? "xmark" : "arrow.clockwise", help: loading ? "Stop" : "Reload  \u{2318}R", able: !home) { if loading { page?.stopLoading() } else { page?.reload() } }
    }
}

/// One size and one look for every small button of the browser.
struct KDBarButton: View {
    var symbol: String
    var help: String
    var on = false
    var able = true
    var action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(on ? Butter.burnt : Butter.cocoa).opacity(able ? 1 : 0.32)
                .frame(width: 34, height: 34).background(over && able ? Butter.cocoa.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).disabled(!able).help(help).accessibilityLabel(help.components(separatedBy: "  ")[0]).onHover { over = $0 }
    }
}

// MARK: - The address bar

struct KDAddressBar: View {
    @ObservedObject var state: EzMeBrowserTabs
    var more: () -> Void
    @ObservedObject private var history = KDWebHistory.shared
    @State private var typed = ""
    @State private var places: [KDPlace] = []
    @State private var picked = 0
    @State private var star = false
    @FocusState private var typing: Bool

    private var url: String { state.current?.url ?? "" }
    private var web: Bool { url.hasPrefix("http") }
    private var kept: EzMeSavedSite? { web ? state.isSaved(url) : nil }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: !web || typing ? "magnifyingglass" : url.hasPrefix("https") ? "lock.fill" : "lock.open").font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.inkMuted).frame(width: 16)
                .help(url.hasPrefix("http://") ? "This page is not encrypted" : "")
            ZStack(alignment: .leading) {
                if typed.isEmpty, typing || !web { Text("Search or enter a website").font(ZervaFonts.text(14.5, .medium)).foregroundStyle(Butter.inkMuted).allowsHitTesting(false).accessibilityHidden(true) }
                TextField("", text: $typed).textFieldStyle(.plain).font(ZervaFonts.text(14.5, .medium)).foregroundStyle(Butter.cocoa).focused($typing).opacity(typing || !web ? 1 : 0)
                    .accessibilityLabel("Address and search")
                    .onSubmit(go)
                    .onKeyPress(.downArrow) { guard !places.isEmpty else { return .ignored }; picked = min(places.count - 1, picked + 1); return .handled }
                    .onKeyPress(.upArrow) { guard !places.isEmpty else { return .ignored }; picked = max(0, picked - 1); return .handled }
                    .onKeyPress(.escape) { leave(); return .handled }
                if !typing, web {
                    HStack(spacing: 0) {
                        Text(SiteIconCache.host(url) ?? url).font(ZervaFonts.text(14.5, .semibold)).foregroundStyle(Butter.cocoa)
                        Text(tail).font(ZervaFonts.text(14.5)).foregroundStyle(Butter.inkMuted).truncationMode(.tail)
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onTapGesture(perform: begin)
                }
            }
            if web, !typing {
                Button { KDReader.turn(state.webViews[state.selectedID]) } label: { Image(systemName: "text.justify.leading").font(.system(size: 13, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 28, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(.kdPress).help("Only the article  \u{21E7}\u{2318}E. Right click to hear it.").accessibilityLabel("Read without the rest").keyboardShortcut("e", modifiers: [.command, .shift])
                    .contextMenu { Button("Read it aloud") { KDReader.listen(state.webViews[state.selectedID]) } }
                Button { if kept == nil { state.saveCurrent(title: state.current?.title ?? "", url: url, tags: [], note: "", collection: "Favorites") }; star = true } label: {
                    Image(systemName: kept == nil ? "star" : "star.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(kept == nil ? Butter.cocoa : Butter.burnt).frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.kdPress).help(kept == nil ? "Keep this page  \u{2318}D" : "Kept. Change or remove it.").accessibilityLabel("Keep this page")
                .popover(isPresented: $star, arrowEdge: .bottom) { if let kept { KDStarCard(state: state, site: kept, more: { star = false; more() }, done: { star = false }) } }
            }
        }
        .padding(.leading, 12).padding(.trailing, 5).frame(height: 36)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(typing ? Butter.cocoa : Butter.honey, lineWidth: typing ? 1.5 : 1))
        .overlay(alignment: .top) { if typing, !places.isEmpty { list.offset(y: 42) } }
        .onChange(of: typing) { _, now in if now { NotificationCenter.default.post(name: .keydoAddressOpen, object: nil) } else { places = []; typed = "" } }
        .onChange(of: typed) { _, text in look(text) }
        .onChange(of: state.addressTurn) { _, _ in begin() }
        .onChange(of: state.selectedID) { _, _ in if typing { typing = false } }
        .onChange(of: state.starTurn) { _, _ in if web { if kept == nil { state.saveCurrent(title: state.current?.title ?? "", url: url, tags: [], note: "", collection: "Favorites") }; star = true } }
    }

    private var tail: String {
        guard let parts = URLComponents(string: url) else { return "" }
        let path = parts.path == "/" ? "" : parts.path.removingPercentEncoding ?? parts.path
        return String(path.prefix(120))
    }
    private func begin() {
        typed = web ? url : ""
        typing = true
        DispatchQueue.main.async { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
    }
    private func leave() { typing = false; if let page = state.webViews[state.selectedID] { page.window?.makeFirstResponder(page) } }
    private func look(_ text: String) {
        picked = 0
        // The address that stands there from the start is not a search.
        places = typing && text != url ? KDPlace.find(text, tabs: state.tabs, here: state.selectedID, saved: state.saved, visits: history.visits) : []
    }
    private func go() {
        if web, typed == url { leave(); state.webViews[state.selectedID]?.reload() } else if places.indices.contains(picked) { open(places[picked]) } else if !typed.isEmpty { state.address = typed; state.navigate(); leave() }
    }
    private func open(_ place: KDPlace) {
        leave()
        if case .tab(let id) = place.kind { state.select(id); return }
        state.address = place.url
        state.navigate()
    }

    private var list: some View {
        VStack(spacing: 2) {
            ForEach(Array(places.enumerated()), id: \.element.id) { at, place in
                Button { open(place) } label: {
                    HStack(spacing: 11) {
                        Group {
                            switch place.kind {
                            case .search: Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .semibold)).foregroundStyle(Butter.cocoa)
                            default: SiteIconView(icon: SiteIconCache.lookup(place.url), title: place.title, size: 18)
                            }
                        }
                        .frame(width: 22)
                        Text(place.title).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1).layoutPriority(1)
                        Text(place.line).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                        Spacer(minLength: 0)
                        if case .tab = place.kind { Image(systemName: "arrow.right.square").font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.inkMuted) }
                    }
                    .padding(.horizontal, 11).frame(height: 38).background(at == picked ? Butter.tile : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).onHover { if $0 { picked = at } }
                .contextMenu { if case .visit = place.kind { Button("Forget this page") { history.remove(place.url); look(typed) } } }
            }
        }
        .padding(6).background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        .shadow(color: .black.opacity(0.20), radius: 22, y: 10)
    }
}

extension Notification.Name { static let keydoAddressOpen = Notification.Name("KeyDoAddressOpen") }

/// The star was pressed: the page is kept already. Here its name and its folder can be changed.
private struct KDStarCard: View {
    @ObservedObject var state: EzMeBrowserTabs
    var site: EzMeSavedSite
    var more: () -> Void
    var done: () -> Void
    @State private var name = ""
    @State private var place = "Favorites"

    private var folders: [String] { ["Favorites"] + state.collections.map { $0.title }.filter { $0.caseInsensitiveCompare("Favorites") != .orderedSame } }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Kept").font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa)
            TextField("Name", text: $name).textFieldStyle(.kdField).onSubmit(keep)
            HStack {
                Text("In").font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted)
                Picker("", selection: $place) { ForEach(folders, id: \.self) { Text($0 == "Favorites" ? "My sites, on top" : $0).tag($0) } }.labelsHidden()
            }
            HStack {
                Button("Remove") { state.removeBookmark(site.id); done() }.buttonStyle(.kdBordered)
                Button("More", action: more).buttonStyle(.kdBordered)
                Spacer()
                Button("Done", action: keep).buttonStyle(.kdProminent)
            }
        }
        .padding(18).frame(width: 330).background(Butter.cream)
        .onAppear { name = site.title; place = folders.first { $0.caseInsensitiveCompare(site.collection) == .orderedSame } ?? "Favorites" }
    }
    private func keep() {
        if let at = state.saved.firstIndex(where: { $0.id == site.id }) { state.saved[at].title = name.trimmingCharacters(in: .whitespaces).isEmpty ? site.title : name; state.saved[at].collection = place }
        done()
    }
}

// MARK: - Find on the page

struct KDFindBar: View {
    @ObservedObject var state: EzMeBrowserTabs
    @State private var words = ""
    @State private var missing = false
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.inkMuted)
            TextField("Find on this page", text: $words).textFieldStyle(.plain).font(ZervaFonts.text(14, .medium)).foregroundStyle(Butter.cocoa).frame(width: 220).focused($typing).onSubmit { find(false) }
            if missing, !words.isEmpty { Text("Not here").font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.burnt) }
            KDBarButton(symbol: "chevron.up", help: "Before") { find(true) }
            KDBarButton(symbol: "chevron.down", help: "Next  \u{2318}G") { find(false) }
            KDBarButton(symbol: "xmark", help: "Close") { state.finding = false }
        }
        .padding(.leading, 14).padding(.trailing, 4).frame(height: 40).background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.honey, lineWidth: 1)).shadow(color: .black.opacity(0.16), radius: 14, y: 6)
        .onAppear { typing = true }
        .onChange(of: words) { _, _ in find(false) }
        .onChange(of: state.findTurn) { old, new in if new != old { find(new < old) } }
        .onDisappear { state.webViews[state.selectedID]?.evaluateJavaScript("window.getSelection().removeAllRanges()", completionHandler: nil) }
    }
    private func find(_ back: Bool) {
        guard !words.isEmpty, let page = state.webViews[state.selectedID] else { missing = false; return }
        let how = WKFindConfiguration()
        how.backwards = back
        how.wraps = true
        page.find(words, configuration: how) { found in missing = !found.matchFound }
    }
}

// MARK: - History and downloads

struct KDHistoryView: View {
    @ObservedObject var state: EzMeBrowserTabs
    var done: () -> Void
    @ObservedObject private var history = KDWebHistory.shared
    @AppStorage(KDWebHistory.key) private var keeps = true
    @State private var words = ""

    private var found: [KDVisit] { words.trimmingCharacters(in: .whitespaces).isEmpty ? Array(history.visits.prefix(300)) : Array(history.visits.filter { KDPlace.fit(words, title: $0.title, url: $0.url) != nil }.prefix(300)) }
    private func day(_ date: Date) -> String { Calendar.current.isDateInToday(date) ? "Today" : Calendar.current.isDateInYesterday(date) ? "Yesterday" : date.formatted(.dateTime.weekday(.wide).day().month(.wide)) }
    private var days: [(String, [KDVisit])] {
        var list: [(String, [KDVisit])] = []
        for one in found { let name = day(one.last); if list.last?.0 == name { list[list.count - 1].1.append(one) } else { list.append((name, [one])) } }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("History").font(ZervaFonts.text(24, .bold)).tracking(-0.6).foregroundStyle(Butter.cocoa)
                Spacer()
                Menu("Clear") {
                    Button("The last hour") { history.clear(since: Date().addingTimeInterval(-3600)) }
                    Button("Today") { history.clear(since: Calendar.current.startOfDay(for: Date())) }
                    Button("Everything", role: .destructive) { history.clear(since: nil) }
                }
                .fixedSize()
                Button("Done", action: done).buttonStyle(.kdBordered).keyboardShortcut(.cancelAction)
            }
            TextField("Find a page", text: $words).textFieldStyle(.kdField)
            if found.isEmpty {
                Text(keeps ? (words.isEmpty ? "Pages you open show up here." : "No page with these words.") : "History is off.").font(ZervaFonts.text(15)).foregroundStyle(Butter.inkMuted).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(days, id: \.0) { day in
                            Text(day.0).font(ZervaFonts.text(14, .bold)).foregroundStyle(Butter.cocoa).padding(.top, 10).padding(.leading, 10)
                            ForEach(day.1) { one in
                                Button { done(); state.newTab(one.url) } label: {
                                    HStack(spacing: 11) {
                                        SiteIconView(icon: SiteIconCache.lookup(one.url), title: one.title, size: 18).frame(width: 22)
                                        Text(one.title).font(ZervaFonts.text(14, .medium)).foregroundStyle(Butter.cocoa).lineLimit(1).layoutPriority(1)
                                        Text(SiteIconCache.host(one.url) ?? "").font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                                        Spacer(minLength: 0)
                                        Text(one.last.formatted(date: .omitted, time: .shortened)).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).monospacedDigit()
                                    }
                                    .padding(.horizontal, 10).frame(height: 36).contentShape(Rectangle())
                                }
                                .buttonStyle(.kdPress).help(one.url).contextMenu { Button("Forget this page") { history.remove(one.id) } }
                            }
                        }
                    }
                }
            }
            HStack {
                Text("On this Mac only. Private pages and sign-ins are never kept.").font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted)
                Spacer()
                Toggle("Keep history", isOn: $keeps).toggleStyle(.kdSwitch).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.cocoa)
            }
        }
        .padding(22).frame(width: 640, height: 560).background(Butter.cream)
    }
}

private struct KDDownloadList: View {
    @ObservedObject private var store = KDDownloads.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Downloads").font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa)
                Spacer()
                Button("Open folder") { if let place = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first { NSWorkspace.shared.open(place) } }.buttonStyle(.kdBordered)
            }
            if store.items.isEmpty { Text("Nothing downloaded yet.").font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).padding(.vertical, 8) }
            ForEach(store.items.prefix(8)) { item in
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: item.file?.path ?? "")).resizable().frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1).truncationMode(.middle)
                        if !item.problem.isEmpty { Text(item.problem).font(ZervaFonts.text(12)).foregroundStyle(Butter.burnt).lineLimit(1) }
                        else if item.done { Text(item.host).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1) }
                        else if let progress = item.progress { ProgressView(progress).progressViewStyle(.linear).labelsHidden().tint(Butter.coral) }
                    }
                    Spacer(minLength: 0)
                    if item.done, let file = item.file { Button("Show") { NSWorkspace.shared.activateFileViewerSelecting([file]) }.buttonStyle(.kdBordered) }
                }
            }
            if store.items.contains(where: { $0.done || !$0.problem.isEmpty }) { Button("Clear the list") { store.clear() }.buttonStyle(.kdPress).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa) }
        }
        .padding(16).frame(width: 340).background(Butter.cream)
    }
}

/// A page tried to open a window without a press. One line, and it is the person's choice.
struct KDHeldWindow: View {
    @ObservedObject var state: EzMeBrowserTabs
    var body: some View {
        if let held = state.heldWindow {
            HStack(spacing: 10) {
                Image(systemName: "macwindow.badge.plus").font(.system(size: 14, weight: .semibold)).foregroundStyle(Butter.cocoa)
                Text("This page wants to open " + (held.host ?? "a window")).font(ZervaFonts.text(14, .medium)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer(minLength: 0)
                Button("Open") { state.heldWindow = nil; _ = state.newPopupTab(held.absoluteString, opener: state.selectedID) }.buttonStyle(.kdBordered)
                KDBarButton(symbol: "xmark", help: "No") { state.heldWindow = nil }
            }
            .padding(.leading, 14).padding(.trailing, 6).frame(height: 44).background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

// MARK: - The browser's own window

/// The three window buttons in the middle of the bar, like in KeyDo's main window.
@MainActor enum KDBrowserChrome {
    private static var tokens: [ObjectIdentifier: [NSObjectProtocol]] = [:]
    static func adopt(_ window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = false
        place(window)
        let id = ObjectIdentifier(window)
        guard tokens[id] == nil else { return }
        var list: [NSObjectProtocol] = []
        for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didExitFullScreenNotification] {
            list.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak window] _ in MainActor.assumeIsolated { if let window { place(window) } } })
        }
        list.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in MainActor.assumeIsolated { for token in tokens.removeValue(forKey: id) ?? [] { NotificationCenter.default.removeObserver(token) } } })
        tokens[id] = list
    }
    private static func place(_ window: NSWindow) {
        let high: CGFloat = 50
        guard !window.styleMask.contains(.fullScreen), let close = window.standardWindowButton(.closeButton), let small = window.standardWindowButton(.miniaturizeButton), let zoom = window.standardWindowButton(.zoomButton), let bar = close.superview, let box = bar.superview else { return }
        var frame = box.frame
        frame.size.height = high
        frame.origin.y = window.frame.height - high
        if box.frame != frame { box.frame = frame }
        for (at, button) in [close, small, zoom].enumerated() {
            let spot = NSPoint(x: 18 + CGFloat(at) * 20, y: (high - button.frame.height) / 2)
            if button.frame.origin != spot { button.setFrameOrigin(spot) }
        }
    }
}
