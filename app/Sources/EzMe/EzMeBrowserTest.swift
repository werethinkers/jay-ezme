// EzMeBrowserTest.swift
// The part of the page test that tries the browser and the voice on a real Mac: a sign-in in a small window that answers the page that opened it,
// questions of a page, closed tabs, what the address bar offers, "Hey KeyDo", and a picture of every state. The pages are written here; nothing of the person is read.
import SwiftUI
import AppKit
import WebKit
import AVFoundation
import Combine

@MainActor enum KDBrowserTest {
    private static let shop = """
    <html><head><title>Shop</title></head><body style="font:18px -apple-system;padding:40px"><h1>Shop</h1><p>Two lamps and a chair. The chair is oak.</p><script>
    window.addEventListener('message',function(e){document.title='Signed in as '+e.data});
    function go(){var w=window.open('','signin','width=480,height=600');if(!w){document.title='blocked';return}
    w.document.write("<title>Sign in</title><p>Sign in</p><scr"+"ipt>setTimeout(function(){opener.postMessage('Clara','*');setTimeout(function(){window.close()},200)},400)</scr"+"ipt>");w.document.close()}
    function page(){var w=window.open('about:blank','_blank');document.title=w?'page opened':'blocked'}
    function sure(){document.title=confirm('Delete the chair?')?'deleted':'kept'}
    </script></body></html>
    """

    static func run(open: (KDToolTarget) -> Void, note: @escaping (String) -> Void, save: (NSView?, String) -> Void, wait: (Double) async -> Void) async {
        note("hey keydo " + wake())
        note("address bar " + address())
        // The bubble in its three states.
        let model = KDBubbleModel.shared
        let states: [(String, Bool, Bool)] = [("80-bubble", false, false), ("80-bubble-listening", true, false), ("80-bubble-speaking", false, true)]
        for (name, listening, speaking) in states {
            model.listening = listening; model.speaking = speaking; model.level = listening ? 0.8 : 0
            let view = NSHostingView(rootView: KDBubbleView()); view.frame = NSRect(x: 0, y: 0, width: 92, height: 92)
            let box = NSWindow(contentRect: NSRect(x: -3000, y: 300, width: 92, height: 92), styleMask: [.borderless], backing: .buffered, defer: false)
            box.isReleasedWhenClosed = false; box.backgroundColor = NSColor(Butter.butter); box.contentView = view; box.orderFrontRegardless()
            await wait(0.7)
            save(view, name); box.orderOut(nil)
        }
        model.listening = false; model.speaking = false; model.level = 0

        // The browser's own window, with real pages in it.
        let state = EzMeBrowserTabs.standaloneInstance(), window = NSWindow(contentRect: NSRect(x: -4000, y: 100, width: 1240, height: 820), styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Browser test"
        window.contentView = NSHostingView(rootView: BrowserWorkspace(state: state, showControls: .constant(true), window: true).ignoresSafeArea(.container, edges: .top).frame(minWidth: 760, minHeight: 520))
        KDBrowserChrome.adopt(window)
        window.orderFrontRegardless()
        let kept = state.saved, sets = state.collections
        let some: [(String, String, String)] = [("Gmail", "https://mail.google.com", "Favorites"), ("YouTube", "https://www.youtube.com", "Favorites"), ("Notion", "https://www.notion.so", "Favorites"), ("GitHub", "https://github.com", "Favorites"), ("Wikipedia", "https://www.wikipedia.org", "Reading")]
        var sample: [EzMeSavedSite] = kept
        for one in some { sample.append(EzMeSavedSite(title: one.0, url: one.1, collection: one.2)) }
        state.saved = sample
        state.ensureCollection("Reading")
        let pages: [(String, String)] = [("Green tea, a short history", "https://en.wikipedia.org/wiki/Green_tea"), ("Price list, January", "https://docs.google.com/document/d/1"), ("Flights to Lisbon", "https://www.google.com/travel/flights")]
        for (title, url) in pages { state.tabs.append(EzMeBrowserTab(title: title, url: url)) }
        if let last = state.tabs.last { state.assignGroup(last.id, "Trip") }
        await wait(1.4)
        save(window.contentView, "81-browser-start")

        let began = Date()
        state.newTab("about:blank")
        let shopTab = state.selectedID
        await wait(0.6)
        guard let page = state.webViews[shopTab] else { note("browser  NO page for a new tab"); window.close(); return }
        note(String(format: "browser  new tab in %.2f s", Date().timeIntervalSince(began) - 0.6))
        page.loadHTMLString(shop, baseURL: URL(string: "https://shop.example"))
        await wait(1.2)
        var wrong: [String] = []
        // Who goes to the start page when nobody asked for it.
        var culprit = ""
        let eye = state.$selectedID.sink { id in if id == EzMeBrowserTabs.homeTabID, culprit.isEmpty { culprit = Thread.callStackSymbols.prefix(14).map { String($0.dropFirst(40).prefix(110)) }.joined(separator: " < ") } }
        func title() async -> String { (try? await page.evaluateJavaScript("document.title")) as? String ?? "" }

        // Without a press a page opens nothing.
        KDWeb.untouched()
        page.evaluateJavaScript("setTimeout(go,50)", completionHandler: nil)
        for _ in 0..<12 { await wait(0.3); if await title() != "Shop" { break } }
        let first = await title()
        if KDSignInWindow.count != 0 || first != "blocked" { wrong.append("a page opened a window by itself") }
        // After one it does, and the two talk although the page that asked is not in front.
        KDWeb.pressed()
        page.evaluateJavaScript("setTimeout(go,300)", completionHandler: nil)
        await wait(0.6)
        let shown = KDSignInWindow.count
        await wait(2.2)
        let said = await title()
        if shown != 1 { wrong.append("sign-in window: \(shown)") }
        if said != "Signed in as Clara" { wrong.append("the sign-in did not come back: " + said) }
        if KDSignInWindow.count != 0 { wrong.append("the sign-in window stayed open") }
        // A whole page becomes a tab next to this one, and closing it leads back here.
        KDWeb.pressed()
        page.evaluateJavaScript("setTimeout(page,50)", completionHandler: nil)
        await wait(0.8)
        let popup = state.selectedID, opened = await title()
        if popup == shopTab || opened != "page opened" { wrong.append("no tab for a new page") }
        state.close(popup)
        if state.selectedID != shopTab { wrong.append("closing a tab did not lead back") }
        // A question of the page.
        page.evaluateJavaScript("setTimeout(sure,50)", completionHandler: nil)
        // Looked for often: on a busy Mac it comes late.
        for _ in 0..<40 where window.attachedSheet == nil { await wait(0.1) }
        await wait(0.3)
        if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .alertFirstButtonReturn) } else { wrong.append("confirm was not shown") }
        await wait(0.6)
        let answer = await title()
        if answer != "deleted" { wrong.append("confirm answered " + answer) }
        // No passkeys are promised, because they cannot work here.
        let passkey = (try? await page.evaluateJavaScript("typeof window.PublicKeyCredential")) as? String ?? ""
        if passkey != "undefined" { wrong.append("passkeys are still offered") }
        let agent = (try? await page.evaluateJavaScript("navigator.userAgent")) as? String ?? ""
        if !agent.contains("Safari/605.1.15") { wrong.append("agent " + agent) }
        // Find on the page.
        state.finding = true
        await wait(0.6)
        save(window.contentView, "82-browser-find")
        state.finding = false
        if state.selectedID != shopTab { wrong.append("went to the start page: " + culprit) }
        eye.cancel()
        // Closed and brought back, moved, and the order of the keys.
        let count = state.tabs.count, second = state.tabs[1].id
        state.close(second)
        if state.selectedID != shopTab { wrong.append("closing another tab changed the page") }
        state.reopen()
        if state.tabs.count != count || state.selectedID != second { wrong.append("a closed tab did not come back") }
        state.move(shopTab, before: state.tabs[1].id)
        if state.tabs[1].id != shopTab { wrong.append("a tab did not move") }
        state.pick(1)
        if state.selectedID != EzMeBrowserTabs.homeTabID { wrong.append("Command 1") }
        note("browser  " + (wrong.isEmpty ? "sign-in, questions, tabs, all right" : "WRONG: " + wrong.joined(separator: " | ")))
        state.select(shopTab)
        await wait(0.5)
        save(window.contentView, "83-browser-page")
        UserDefaults.standard.set(false, forKey: "keydoBrowserRail")
        await wait(0.9)
        save(window.contentView, "84-browser-tabs-on-top")
        UserDefaults.standard.removeObject(forKey: "keydoBrowserRail")
        await wait(0.6)
        let list = NSHostingView(rootView: KDHistoryView(state: state, done: {})); list.frame = NSRect(x: 0, y: 0, width: 640, height: 560)
        let past = KDWebHistory.shared
        let visits: [(String, String, Double)] = [("Oak chairs", "https://shop.example/chairs", 90000), ("Flights to Lisbon", "https://www.google.com/travel/flights", 4000), ("Green tea, a short history", "https://en.wikipedia.org/wiki/Green_tea", 60)]
        for (title, url, ago) in visits { past.note(url, title, now: Date().addingTimeInterval(-ago)) }
        let paper = NSWindow(contentRect: list.frame.offsetBy(dx: -3000, dy: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        paper.isReleasedWhenClosed = false; paper.contentView = list; paper.orderFrontRegardless()
        await wait(0.8)
        save(list, "85-browser-history")
        paper.orderOut(nil)
        past.clear(since: nil)
        state.saved = kept; state.collections = sets
        window.close()
    }

    private static func wake() -> String {
        let yes: [String] = ["Hey KeyDo", "hey kiddo what do I have tomorrow", "Hey Key Do, make a poster", "Hi KeyDo.", "ok keydo", "Hey, KeyDo! Open Claude", "hey keto call mom", "so hey key dough"]
        let no: [String] = ["I put the key down", "the kiddo is asleep", "okay key to success", "hello there", "hey kid", "keto diet plan", "He told me to do it"]
        var wrong: [String] = []
        for one in yes where !KDWakeWords.called(one) { wrong.append(one) }
        for one in no where KDWakeWords.called(one) { wrong.append(one) }
        let rests: [(String, String)] = [("Hey KeyDo, what do I have tomorrow?", "what do I have tomorrow"), ("Hey Key Do make a poster", "make a poster"), ("Hey KeyDo.", ""), ("make a poster", "make a poster")]
        for (said, left) in rests where KDWakeWords.rest(said) != left { wrong.append(said + " -> " + KDWakeWords.rest(said)) }
        return wrong.isEmpty ? "\(yes.count + no.count + 4) sentences right" : "WRONG: " + wrong.joined(separator: " | ")
    }
    private static func address() -> String {
        let now = Date()
        let tabs: [EzMeBrowserTab] = [EzMeBrowserTab(id: "a", title: "Inbox (3)", url: "https://mail.google.com/mail/u/0"), EzMeBrowserTab(id: "b", title: "Price list", url: "https://docs.google.com/document/d/1")]
        let saved: [EzMeSavedSite] = [EzMeSavedSite(title: "Notion", url: "https://www.notion.so")]
        let visits: [KDVisit] = [KDVisit(url: "https://www.youtube.com/watch?v=1", title: "Oak chair, how to", last: now, count: 9), KDVisit(url: "https://shop.example/chairs", title: "Chairs", last: now.addingTimeInterval(-900000), count: 1)]
        func first(_ text: String) -> String { KDPlace.find(text, tabs: tabs, here: "a", saved: saved, visits: visits, now: now).first.map { "\($0.kind) " + $0.url } ?? "nothing" }
        func all(_ text: String) -> [String] { KDPlace.find(text, tabs: tabs, here: "a", saved: saved, visits: visits, now: now).map { $0.id } }
        var wrong: [String] = []
        let firsts: [(String, String)] = [("you", "go https://youtube.com"), ("shop.example", "go https://shop.example"), ("green tea", "search https://www.google.com/search?q=green%20tea"), ("notion.so", "go https://notion.so")]
        for (text, right) in firsts where first(text) != right { wrong.append(text + " -> " + first(text)) }
        if !all("price").contains("tab-b") { wrong.append("price finds " + all("price").joined(separator: ",")) }
        if !all("chair").contains("v-https://shop.example/chairs") { wrong.append("chair") }
        if !all("").isEmpty || all("zzqx").count != 1 { wrong.append("nothing") }
        let keeps: [(String, Bool)] = [("https://shop.example/chairs", true), ("https://accounts.google.com/signin", false), ("https://a.com/oauth/callback?code=1", false), ("about:blank", false)]
        for (url, right) in keeps where KDWebHistory.keeps(url) != right { wrong.append("kept " + url) }
        return wrong.isEmpty ? "all right" : "WRONG: " + wrong.joined(separator: " | ")
    }
}
