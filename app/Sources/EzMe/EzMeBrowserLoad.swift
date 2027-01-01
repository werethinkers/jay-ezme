// EzMeBrowserLoad.swift
// What a tab shows while its page comes, and when it does not come: a thin line, and a clear page with one button instead of white nothing.
import SwiftUI
import WebKit

@MainActor final class KDPageLoad: ObservableObject {
    static let shared = KDPageLoad()
    @Published private(set) var progress: [String: Double] = [:]
    @Published private(set) var problems: [String: (title: String, line: String)] = [:]
    private var crashes: [String: [Date]] = [:]
    /// If there is a page to go back or forward to.
    @Published private(set) var ways: [String: (back: Bool, forward: Bool)] = [:]
    func way(_ id: String, back: Bool, forward: Bool) { if ways[id]?.back != back || ways[id]?.forward != forward { ways[id] = (back, forward) } }

    func moved(_ id: String, _ value: Double, loading: Bool) {
        let next: Double? = loading && value < 1 ? max(0.08, value) : nil
        if progress[id] != next { progress[id] = next }
    }
    func began(_ id: String) { if problems[id] != nil { problems[id] = nil } }
    func failed(_ id: String, _ error: Error, host: String) {
        guard let said = Self.words((error as NSError).code, host: host) else { return }
        problems[id] = said
        progress[id] = nil
    }
    func forget(_ id: String) { ways[id] = nil; progress[id] = nil; problems[id] = nil; crashes[id] = nil }

    /// A page that stopped working is loaded again by itself, but not for ever.
    func mayReload(_ id: String, now: Date = Date()) -> Bool {
        let recent = (crashes[id] ?? []).filter { now.timeIntervalSince($0) < 60 } + [now]
        crashes[id] = recent
        if recent.count <= 2 { return true }
        problems[id] = ("This page keeps stopping", "It may need more memory than is free. Close a few tabs and try again.")
        return false
    }

    /// Nil when it is no problem: the person went somewhere else, or the page became a download.
    nonisolated static func words(_ code: Int, host: String) -> (title: String, line: String)? {
        let site = host.isEmpty ? "This page" : host
        switch code {
        case NSURLErrorCancelled, 102, 204: return nil
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed: return ("You are offline", "Check the Wi-Fi. The page comes back when you try again.")
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed: return ("There is no website at " + site, "Check the address for a typing mistake.")
        case NSURLErrorTimedOut: return (site + " is slow to answer", "It may be busy. Try again in a moment.")
        case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateNotYetValid, NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorSecureConnectionFailed: return ("KeyDo stopped here to keep you safe", site + " could not prove that it is the real one.")
        default: return (site + " did not open", "Try again. If it stays like this, the website itself may be down.")
        }
    }
}

/// The line at the top of a page that is still coming.
struct KDPageLine: View {
    var id: String
    @ObservedObject private var load = KDPageLoad.shared

    var body: some View {
        GeometryReader { room in
            if let part = load.progress[id] {
                Capsule().fill(Butter.coral).frame(width: room.size.width * part, height: 3).animation(.easeOut(duration: 0.25), value: part).transition(.opacity)
            }
        }
        .frame(height: 3).allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct KDPageProblem: View {
    var id: String
    var again: () -> Void
    @ObservedObject private var load = KDPageLoad.shared

    var body: some View {
        if let problem = load.problems[id] {
            VStack(spacing: 14) {
                Text(problem.title).font(ZervaFonts.display(32)).tracking(-1.2).foregroundStyle(Butter.cocoa).multilineTextAlignment(.center)
                Text(problem.line).font(ZervaFonts.text(17)).foregroundStyle(Butter.inkMuted).multilineTextAlignment(.center)
                Button("Try again", action: again).buttonStyle(.kdProminent).controlSize(.large).padding(.top, 6)
            }
            .padding(40).frame(maxWidth: .infinity, maxHeight: .infinity).background(Butter.butter)
        }
    }
}

extension EzMeBrowserSafety {
    /// The full Safari line. Google, Microsoft and Apple refuse sign-in from anything that does not look like a real browser.
    static var fullUserAgent: String {
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) " + engine
    }

    /// Pages where people sign in with a Google, Microsoft or Apple account. These are never sent to the split view or blocked.
    static func isSignInHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        let known = ["accounts.google.com", "accounts.youtube.com", "login.microsoftonline.com", "login.live.com", "appleid.apple.com", "idmsa.apple.com", "github.com", "auth0.com", "okta.com"]
        return known.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// A page asks a yes or no question ("Leave this page?"). The answer is the person's.
    @MainActor static func askPage(_ host: String, _ message: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = host.isEmpty ? "This page asks" : host + " asks"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Sites look at this to decide if a browser is new enough. It names the Safari that has the same engine as this Mac.
    static var engine: String {
        let system = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return "Version/" + (system >= 26 ? "26.2" : system == 15 ? "18.6" : "17.6") + " Safari/605.1.15"
    }
}

/// "Ask this page": the words of the open page, read here, answered in KeyDo's own window.
@MainActor enum KDPageAsk {
    static func start(_ web: WKWebView?, _ question: String = "") {
        guard let web else { return }
        guard KDWriter.able else { KDAideRunner.shared.cannotWrite { start(web, question) }; return }
        PillCenter.shared.say("Reading the page")
        Task { @MainActor in
            let text: String = await withCheckedContinuation { next in
                web.callAsyncJavaScript("const main = document.querySelector('article, main, [role=\"main\"]') || document.body; return (main.innerText || '').slice(0, 9000);", arguments: [:], in: nil, in: .defaultClient) { result in
                    if case .success(let value) = result { next.resume(returning: value as? String ?? "") } else { next.resume(returning: "") }
                }
            }
            guard text.count > 40 else { PillCenter.shared.say("There are no words on this page yet"); return }
            let title = web.title ?? "", scene = KDEyes.Scene(app: "Browser", window: title, text: text)
            do {
                let (words, steps) = KDEyes.split(try await KDWriter.write(KDEyes.prompt(scene, question), maxTokens: 460, cheap: true).replacingOccurrences(of: "**", with: ""))
                if KDAssistant.spoken { Task { await KDVoiceOut.shared.say(words) } }
                KDSheet.shared.show(String((title.isEmpty ? "This page" : title).prefix(70)), text: words, lines: steps.map { step in KDSheetLine(title: step, action: ("Do it", { KDSheet.shared.close(); KDEyes.act(step, scene) })) }, ask: "Ask this page", answered: { start(web, $0) }, buttons: [
                    KDSheetButton(title: "Read it to me", main: true, stays: true, run: { KDSheet.shared.say(words) }),
                    KDSheetButton(title: "Copy", run: { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(words, forType: .string); PillCenter.shared.done("Copied") }),
                    KDSheetButton(title: "Make a carousel of it", run: { KDAideRunner.shared.run(.carousel(title.isEmpty ? words : title), into: nil) }),
                ])
            } catch { if error is KDGeminiPage.Problem, error.localizedDescription.contains("once") { KDAideRunner.shared.openGemini(error.localizedDescription) } else { PillCenter.shared.say(String(error.localizedDescription.prefix(120))) } }
        }
    }
}

/// What was typed in the address bar: a website, or words to search for.
enum KDAddress {
    static func target(_ typed: String) -> String {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        if text.contains("://") { return text }
        let place = text.split(separator: "/", maxSplits: 1).first.map(String.init) ?? text
        let name = place.split(separator: ":").first.map(String.init) ?? place
        let site = !text.contains(" ") && (name == "localhost" || (name.contains(".") && !name.hasPrefix(".") && !name.hasSuffix(".")))
        if site { return "https://" + text }
        var link = URLComponents(string: "https://www.google.com/search")
        link?.queryItems = [URLQueryItem(name: "q", value: text)]
        return link?.url?.absoluteString ?? ""
    }
    /// A site that no longer opens is most often stuck on what it kept on this Mac. This takes that away, for one site, after a yes.
    @MainActor static func repair(_ host: String, then: @escaping () -> Void) {
        let ask = NSAlert()
        ask.messageText = "Repair " + host + "?"
        ask.informativeText = "KeyDo clears what " + host + " stored in this browser and opens it fresh. You may have to sign in there again. Other websites stay as they are."
        ask.addButton(withTitle: "Repair")
        ask.addButton(withTitle: "Cancel")
        guard ask.runModal() == .alertFirstButtonReturn else { return }
        Task { @MainActor in
            await clear(host)
            then()
        }
    }
    @MainActor static func clear(_ host: String) async {
        let kinds = WKWebsiteDataStore.allWebsiteDataTypes(), store = WKWebsiteDataStore.default()
        let kept = await store.dataRecords(ofTypes: kinds).filter { let name = $0.displayName.lowercased(); return host.lowercased() == name || host.lowercased().hasSuffix("." + name) }
        await store.removeData(ofTypes: kinds, for: kept)
    }
}

/// A page that works while the person does something else. macOS puts a page nobody can see to sleep: its clock slows down and its pictures stop moving,
/// and then WhatsApp and Gemini never get ready. So two points of this window stay on the lowest corner of the screen, clear, above everything and letting clicks through.
final class KDRestingWindow: NSWindow {
    private(set) var resting = false
    override var canBecomeKey: Bool { !resting }
    override var canBecomeMain: Bool { !resting && super.canBecomeMain }
    /// macOS pulls windows back onto the screen. This one may hang over the edge.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { resting ? frameRect : super.constrainFrameRect(frameRect, to: screen) }

    func rest() {
        resting = true
        alphaValue = 0.02
        ignoresMouseEvents = true
        hasShadow = false
        isExcludedFromWindowsMenu = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        if let edge = (NSScreen.screens.first ?? NSScreen.main)?.frame { setFrameOrigin(NSPoint(x: edge.maxX - 2, y: edge.minY - frame.height + 2)) }
        orderFrontRegardless()
    }
    /// Back to a window like any other.
    func wake() {
        resting = false
        alphaValue = 1
        ignoresMouseEvents = false
        hasShadow = true
        isExcludedFromWindowsMenu = false
        level = .normal
        collectionBehavior = [.managed]
        center()
    }
    static func keepAwake(_ page: WKWebView) { page.configuration.preferences.inactiveSchedulingPolicy = .none }
}
