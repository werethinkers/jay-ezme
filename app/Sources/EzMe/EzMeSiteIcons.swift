// Site icons for browser tabs: remembered per site, shown straight away, kept until the tab is closed.
import SwiftUI
import AppKit

@MainActor
enum SiteIconCache {
    private static var memory: [String: NSImage] = [:]
    private static var missing = Set<String>()

    private static var directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("MiniJDev/SiteIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func host(_ urlString: String) -> String? {
        guard let host = URL(string: urlString)?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private static func file(_ host: String) -> URL {
        directory.appendingPathComponent(host.replacingOccurrences(of: "/", with: "_") + ".png")
    }

    /// The remembered icon for this page's site: memory first, then the saved file (read once).
    static func lookup(_ urlString: String) -> NSImage? {
        guard let host = host(urlString) else { return nil }
        if let image = memory[host] { return image }
        if missing.contains(host) { return nil }
        if let image = NSImage(contentsOf: file(host)) { memory[host] = image; return image }
        missing.insert(host)
        return nil
    }

    /// An older version kept the warning sign WhatsApp shows in its tab. It is fetched again, once, some seconds after KeyDo opened.
    static func freshen() {
        // Google Calendar, Drive and the others had Google's own G, because all of them live on google.com. Fetched again once, now with their own signs.
        if !UserDefaults.standard.bool(forKey: "keydoIconsFresh2") {
            UserDefaults.standard.set(true, forKey: "keydoIconsFresh2")
            for host in SiteIconFetcher.names.keys { try? FileManager.default.removeItem(at: file(host)); memory[host] = nil; missing.remove(host) }
        }
        guard !UserDefaults.standard.bool(forKey: "keydoIconsFresh") else { return }
        UserDefaults.standard.set(true, forKey: "keydoIconsFresh")
        try? FileManager.default.removeItem(at: file("web.whatsapp.com"))
        memory["web.whatsapp.com"] = nil
    }

    /// Sites that draw a count or a warning into their tab icon. The tab shows it, but it is not what the site looks like everywhere else.
    static func changes(_ urlString: String) -> Bool { ["web.whatsapp.com", "mail.google.com", "calendar.google.com", "web.telegram.org"].contains(host(urlString) ?? "") }

    /// Remembers the icon. Incognito and Private Mode keep it in memory only.
    static func store(_ image: NSImage, urlString: String, persist: Bool) {
        guard let host = host(urlString) else { return }
        memory[host] = image
        missing.remove(host)
        guard persist, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: file(host), options: .atomic)
    }
}

/// The icon, or while there is none the first letter of the site's name, so a tab never looks empty or jumps.
/// Whether an icon is dark ink on nothing, like ChatGPT's or GitHub's. On a dark page it would not be seen, so it gets a white plate there.
@MainActor enum SiteIconInk {
    private static let known = NSMapTable<NSImage, NSNumber>.weakToStrongObjects()
    static func dark(_ image: NSImage) -> Bool {
        if let answer = known.object(forKey: image) { return answer.boolValue }
        let answer = look(image)
        known.setObject(NSNumber(value: answer), forKey: image)
        return answer
    }
    private static func look(_ image: NSImage) -> Bool {
        let side = 20
        var dots = [UInt8](repeating: 0, count: side * side * 4)
        guard let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return false }
        let drawn = dots.withUnsafeMutableBytes { room -> Bool in
            guard let paper = CGContext(data: room.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            paper.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return false }
        var ink = 0.0, light = 0.0
        for at in stride(from: 0, to: dots.count, by: 4) {
            let red = Double(dots[at]) * 0.3, green = Double(dots[at + 1]) * 0.59, blue = Double(dots[at + 2]) * 0.11
            ink += Double(dots[at + 3])
            light += red + green + blue
        }
        let full = ink / (255 * Double(side * side))
        // Premultiplied: the light of the ink alone is light divided by ink.
        return full > 0.02 && full < 0.86 && light / max(ink, 1) < 0.3
    }
}

struct SiteIconView: View {
    @Environment(\.colorScheme) private var scheme
    var icon: NSImage?
    var title: String
    var selected = false
    var size: CGFloat = 14

    var body: some View {
        if let icon {
            let plate = scheme == .dark && SiteIconInk.dark(icon)
            Image(nsImage: icon).resizable().interpolation(.high).scaledToFit()
                .frame(width: plate ? size * 0.8 : size, height: plate ? size * 0.8 : size).frame(width: size, height: size)
                .background(plate ? Color.white : Color.clear).clipShape(RoundedRectangle(cornerRadius: size * 0.22))
        } else {
            Text(String(title.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
                .font(ZervaFonts.text(size * 0.62, .heavy))
                .foregroundStyle(selected ? Butter.onCoral : Butter.coral)
                .frame(width: size, height: size)
                .background(selected ? Butter.coral : Butter.coral.opacity(0.16), in: RoundedRectangle(cornerRadius: size * 0.26))
        }
    }
}
