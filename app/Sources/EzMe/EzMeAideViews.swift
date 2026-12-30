// EzMeAideViews.swift
// The assistant's pieces inside KeyDo's window: the day on Today, the brands page and the browser's start page. And the watcher that learns names.
import SwiftUI
import AppKit
import ApplicationServices

/// The next meeting and the one thing for today, under the box on Today. Shows nothing until there is something to show.
@MainActor struct KDDayStrip: View {
    var run: (String) -> Void
    @ObservedObject private var day = KDDay.shared

    var body: some View {
        let next = day.today.first { !$0.allDay && $0.end > Date() }
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide))).font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa)
                Text(next.map { KDFacts.clock($0.start) + "  " + $0.title } ?? (day.allowed ? "No more meetings today" : "Your meetings can show here")).font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).lineLimit(1)
            }
            if !day.focus.isEmpty { Text(day.focus).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1).padding(.horizontal, 12).frame(height: 32).background(Butter.butter, in: Capsule()) }
            Spacer(minLength: 8)
            if let link = next?.link { Button("Join") { NSWorkspace.shared.open(link) }.buttonStyle(.kdBordered) }
            if day.allowed { Button("Your brief") { run("brief me") }.buttonStyle(.kdBordered) } else { Button("Show my meetings") { Task { @MainActor in if !(await KDDay.shared.allow()) { KDDay.openSettings() } } }.buttonStyle(.kdBordered) }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onAppear { day.refresh() }
    }
}

@MainActor struct KDBrandsView: View {
    @State private var brands = KDBrands.all
    @State private var site = ""
    @State private var status = ""
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Paste a website. KeyDo takes the name, the logo and the colours.").font(ZervaFonts.text(17, .semibold)).foregroundStyle(Butter.cocoa)
                HStack(spacing: 10) {
                    TextField("yourshop.com", text: $site).textFieldStyle(.kdField).onSubmit(add)
                    Button(busy ? "Reading" : "Add brand", action: add).buttonStyle(.kdProminent).disabled(busy || KDBrandRead.host(site) == nil)
                }
                Text(status.isEmpty ? "Then say: make a poster for your brand, summer sale on 29 September" : status).font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted)
            }
            .padding(20).background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) { ForEach(brands) { brand in tile(brand) } }
        }
        .frame(maxWidth: 980, alignment: .leading).frame(maxWidth: .infinity)
    }

    private func tile(_ brand: KDBrand) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) { KDToneDot.colour(brand.ground); KDToneDot.colour(brand.main).frame(width: 90) }.frame(height: 74)
            HStack(spacing: 12) {
                if let image = Self.picture(brand.logo) { Image(nsImage: image).resizable().scaledToFit().frame(width: 40, height: 40).background(Color.white, in: RoundedRectangle(cornerRadius: 8)) }
                VStack(alignment: .leading, spacing: 2) { Text(brand.name).font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa).lineLimit(1); Text(brand.site).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).lineLimit(1) }
                Spacer(minLength: 4)
                Button("Card") { KDAideRunner.shared.showCard(brand) }.buttonStyle(.kdBordered)
                Button("Poster") { KDMadeTray.shared.show(.poster(KDPoster.read("make a poster for " + brand.name)), app: nil) }.buttonStyle(.kdBordered)
            }
            .padding(14)
        }
        .background(Butter.surface).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contextMenu {
            Button("Swap the two colours") { var next = brand; (next.ground, next.main) = (brand.main, brand.ground); KDBrands.save(next); brands = KDBrands.all }
            Button("Remove", role: .destructive) { KDBrands.remove(brand); brands = KDBrands.all }
        }
    }
    static func picture(_ address: String) -> NSImage? { address.split(separator: ",").last.flatMap { Data(base64Encoded: String($0)) }.flatMap { NSImage(data: $0) } }

    private func add() {
        guard !busy, let host = KDBrandRead.host(site) else { return }
        busy = true
        status = "Reading " + host
        Task { @MainActor in
            do { let made = try await KDBrandRead.read(host); KDBrands.save(made); brands = KDBrands.all; site = ""; status = made.name + " is ready. Right-click it to swap its colours." } catch { status = "That website could not be read. Check the address." }
            busy = false
        }
    }
}

/// The first page of a new tab: a greeting, one box that also takes commands, and your sites.
@MainActor struct KDBrowserStart: View {
    @ObservedObject var state: EzMeBrowserTabs
    var saved: [EzMeSavedSite]
    var add: () -> Void
    @ObservedObject private var day = KDDay.shared
    @State private var words = ""
    @State private var hello = KDHello.line()
    @FocusState private var typing: Bool
    private let doing: [(String, String, String)] = [("Brief me", "sunrise", "brief me"), ("New on WhatsApp", "bubble.left", "read my whatsapp messages"), ("My mail", "envelope", "read my last mails"), ("Let\u{2019}s talk", "waveform", "let's talk"), ("Carousel", "rectangle.stack", "")]

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                VStack(spacing: 8) {
                    Text(KDHello.opening(Date(), name: KDMe.name)).font(ZervaFonts.display(54)).tracking(-2.2).foregroundStyle(Color.white).multilineTextAlignment(.center).minimumScaleFactor(0.6).lineLimit(1)
                    Text(hello).font(ZervaFonts.text(20, .medium)).foregroundStyle(Color.white).multilineTextAlignment(.center)
                    TimelineView(.everyMinute) { now in Text(now.date.formatted(date: .omitted, time: .shortened) + "   \u{00B7}   " + line).font(ZervaFonts.text(15, .semibold)).foregroundStyle(Color.white.opacity(0.94)).monospacedDigit().multilineTextAlignment(.center) }
                }
                .shadow(color: .black.opacity(0.25), radius: 6, y: 1)
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundStyle(Butter.onCoral)
                    // The box is white in both looks, so its letters are always the dark ones, the hint included.
                    ZStack(alignment: .leading) {
                        if words.isEmpty { Text("Search, or tell KeyDo what to do").font(ZervaFonts.text(18, .medium)).foregroundStyle(Color(red: 0.32, green: 0.34, blue: 0.37)).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true) }
                        TextField("", text: $words).textFieldStyle(.plain).font(ZervaFonts.text(18, .medium)).foregroundStyle(Color(red: 0.09, green: 0.10, blue: 0.11)).focused($typing).onSubmit(go).accessibilityLabel("Search, or tell KeyDo what to do")
                    }
                    .environment(\.colorScheme, .light)
                    Button(action: go) { Image(systemName: "arrow.right").font(.system(size: 15, weight: .bold)).foregroundStyle(Butter.onCoral).frame(width: 42, height: 42).background(Butter.coral, in: Circle()) }.buttonStyle(.kdPress).accessibilityLabel("Go")
                }
                .padding(.leading, 20).padding(.trailing, 9).frame(height: 60).frame(maxWidth: 600)
                .background(Color.white, in: Capsule()).shadow(color: .black.opacity(0.22), radius: 22, y: 10)
                HStack(spacing: 8) {
                    ForEach(doing, id: \.0) { item in
                        Button { if item.2.isEmpty { words = "make a carousel about "; typing = true } else { command(item.2) } } label: {
                            Label(item.0, systemImage: item.1).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Color.white).padding(.horizontal, 14).frame(height: 36).background(Color(red: 0.05, green: 0.13, blue: 0.24).opacity(0.62), in: Capsule()).contentShape(Capsule())
                        }
                        .buttonStyle(.kdPress)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 70), spacing: 10), count: 7), spacing: 18) {
                    ForEach(Array(places.enumerated()), id: \.element.url) { index, site in KDBounceTile(title: site.title, lean: index % 2 == 0 ? -4 : 4, action: { state.open(site.url) }) { WebsiteIcon(url: site.url, title: site.title, size: 30) } }
                    KDBounceTile(title: "Add a site", lean: 4, action: add) { Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(Butter.onCoral) }
                }
                .frame(maxWidth: 620)
                BrowserHomeFolders(state: state).padding(18).frame(maxWidth: 640).background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(.horizontal, 28).padding(.vertical, 60).frame(maxWidth: .infinity)
        }
        .background(KDBrowserSky())
        .onAppear { day.refresh() }
    }

    /// The box takes commands too. A question or a search goes to the web, as in any browser.
    private func command(_ text: String) -> Void { if let job = KDAide.read(text, strict: true) { KDAideRunner.shared.run(job, into: nil) } }

    /// The person's own sites, or six everyday ones until there are some.
    private var places: [(title: String, url: String)] {
        let own = saved.map { (title: $0.title, url: $0.url) }
        return own.count > 1 ? own : own + [(title: "Gmail", url: "https://mail.google.com"), (title: "Calendar", url: "https://calendar.google.com"), (title: "WhatsApp", url: "https://web.whatsapp.com"), (title: "YouTube", url: "https://www.youtube.com"), (title: "Claude", url: "https://claude.ai"), (title: "ChatGPT", url: "https://chatgpt.com")].prefix(6 - own.count)
    }
    private var line: String {
        let next = day.today.first { !$0.allDay && $0.end > Date() }
        return [Date().formatted(.dateTime.weekday(.wide).day().month(.wide)), day.focus, next.map { "Next: " + $0.title + " at " + KDFacts.clock($0.start) } ?? ""].filter { !$0.isEmpty }.joined(separator: "   \u{00B7}   ")
    }
    private func go() {
        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        words = ""
        if let job = KDAide.read(text, strict: true, hasApp: { _ in false }) { KDAideRunner.shared.run(job, into: nil); return }
        if let made = KDMade.heard(text, tidy: KDUnderstand.tidy(text)) { KDMadeTray.shared.show(made, app: nil); return }
        if !text.contains(" "), let host = KDBrandRead.host(text), text.lowercased().contains(host) { state.open(text.lowercased().hasPrefix("http") ? text : "https://" + text); return }
        var link = URLComponents(string: "https://www.google.com/search")
        link?.queryItems = [URLQueryItem(name: "q", value: text)]
        if let url = link?.url { state.open(url.absoluteString) }
    }
}

/// A site as a small tile that leans and lifts when it is pointed at.
private struct KDBounceTile<Icon: View>: View {
    var title: String
    var lean: Double
    var action: () -> Void
    @ViewBuilder var icon: () -> Icon
    @State private var over = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                icon().frame(width: 60, height: 60).background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).shadow(color: .black.opacity(over ? 0.26 : 0.14), radius: over ? 14 : 8, y: over ? 9 : 4)
                    .rotationEffect(.degrees(over && !still ? lean : 0)).offset(y: over && !still ? -5 : 0)
                Text(title).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Color.white).lineLimit(1).shadow(color: .black.opacity(0.3), radius: 3, y: 1)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
        .onHover { inside in withAnimation(.spring(response: 0.32, dampingFraction: 0.55)) { over = inside } }
    }
}

/// Toys floating in the sky, one picture for the day and one for the night. They drift a little with the pointer.
private struct KDBrowserSky: View {
    @State private var shift = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var still
    private static var kept: [String: NSImage] = [:]
    private static func picture(_ name: String) -> NSImage? {
        if let have = kept[name] { return have }
        guard let file = Bundle.main.resourceURL?.appendingPathComponent("Cards/sky/" + name + ".jpg"), let image = NSImage(contentsOf: file) else { return nil }
        kept[name] = image
        return image
    }

    var body: some View {
        let hour = Calendar.current.component(.hour, from: Date()), night = hour < 6 || hour >= 18
        GeometryReader { room in
            ZStack {
                night ? Color(red: 0.07, green: 0.16, blue: 0.28) : Color(red: 0.24, green: 0.55, blue: 0.78)
                if let image = Self.picture(night ? "night" : "day") {
                    Image(nsImage: image).resizable().scaledToFill().frame(width: room.size.width + 48, height: room.size.height + 48).offset(shift).accessibilityHidden(true)
                }
                // White letters need a little more depth behind them by day.
                if !night { RadialGradient(colors: [Color(red: 0.04, green: 0.20, blue: 0.38).opacity(0.46), .clear], center: .center, startRadius: 60, endRadius: max(room.size.width, room.size.height) * 0.52) }
            }
            .frame(width: room.size.width, height: room.size.height).clipped()
            .onContinuousHover { phase in
                guard !still else { return }
                if case .active(let at) = phase { withAnimation(.easeOut(duration: 0.5)) { shift = CGSize(width: (0.5 - at.x / max(1, room.size.width)) * 34, height: (0.5 - at.y / max(1, room.size.height)) * 26) } } else { withAnimation(.easeOut(duration: 0.7)) { shift = .zero } }
            }
        }
        .ignoresSafeArea()
    }
}

/// After KeyDo typed what was said, it looks twice at that same text box. If one word was changed into another that sounds like it, that is the right spelling from now on.
/// Only the box KeyDo typed in is read, only for half a minute, and only the one word is kept.
@MainActor final class KDNameWatch {
    static let shared = KDNameWatch()
    private var turn = 0

    func typed(_ words: String) {
        turn += 1
        let mine = turn
        guard AXIsProcessTrusted(), words.count < 700 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, mine == self.turn, let box = Self.focused(), (Self.text(box) ?? "").contains(words.prefix(12)) else { return }
                for delay in [7.0, 16.0, 30.0] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                        MainActor.assumeIsolated {
                            guard let self, mine == self.turn, let now = Self.text(box), let (wrong, right) = KDNames.spot(typed: words, now: now), KDNames.all[wrong.lowercased()] != right else { return }
                            self.turn += 1
                            KDNames.learn(wrong, right)
                            PillCenter.shared.offer("Learned: " + right, "Forget it") { KDNames.forget(wrong.lowercased()) }
                        }
                    }
                }
            }
        }
    }
    private static func focused() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.3)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let box = value as! AXUIElement
        AXUIElementSetMessagingTimeout(box, 0.3)
        // Never a password.
        var kind: CFTypeRef?
        AXUIElementCopyAttributeValue(box, kAXSubroleAttribute as CFString, &kind)
        return (kind as? String) == (kAXSecureTextFieldSubrole as String) ? nil : box
    }
    private static func text(_ box: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(box, kAXValueAttribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}
