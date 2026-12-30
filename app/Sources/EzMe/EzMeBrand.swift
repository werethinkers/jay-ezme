// EzMeBrand.swift
// A brand, read once from its website: name, colours, logo and one line. After that "make a poster for The Dutch Disc summer sale" comes out in that brand.
// Only the public home page and its style sheets are read, straight from this Mac.
import SwiftUI
import AppKit

struct KDBrand: Codable, Identifiable, Equatable {
    var id: String { site }
    var name: String
    var site: String
    var line = ""
    /// Two colours, without the #. The first is the paper, the second the drawing.
    var ground = ""
    var main = ""
    /// A small picture as a data address.
    var logo = ""
    /// The picture the site shows when it is shared. Optional, because brands saved before did not have it.
    var photo: String?
}

enum KDBrandRead {
    static func host(_ words: String) -> String? {
        guard let hit = words.range(of: "(?:https?://)?(?:www\\.)?(?:[a-z0-9-]+\\.)+[a-z]{2,}", options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(words[hit]).lowercased().replacingOccurrences(of: "^https?://", with: "", options: .regularExpression).replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
    }

    static func meta(_ html: String, _ names: [String]) -> String {
        for name in names {
            let key = NSRegularExpression.escapedPattern(for: name)
            for pattern in ["<meta[^>]*(?:property|name)=[\"']" + key + "[\"'][^>]*content=[\"']([^\"']+)", "<meta[^>]*content=[\"']([^\"']+)[\"'][^>]*(?:property|name)=[\"']" + key + "[\"']"] {
                if let found = first(pattern, html) { return tidy(found) }
            }
        }
        return ""
    }
    static func first(_ pattern: String, _ text: String) -> String? {
        guard let rule = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let whole = text as NSString
        guard let hit = rule.firstMatch(in: text, options: [], range: NSRange(location: 0, length: whole.length)), hit.numberOfRanges > 1, hit.range(at: 1).location != NSNotFound else { return nil }
        return whole.substring(with: hit.range(at: 1))
    }
    static func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&#39;", with: "\u{2019}").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&nbsp;", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The colours a page uses most, leaving out white, black and grey.
    static func colours(_ css: String) -> [String] {
        guard let rule = try? NSRegularExpression(pattern: "#([0-9a-f]{6}|[0-9a-f]{3})\\b", options: [.caseInsensitive]) else { return [] }
        let whole = css as NSString
        var count: [String: Int] = [:]
        for hit in rule.matches(in: css, options: [], range: NSRange(location: 0, length: min(whole.length, 900_000))) {
            var hex = whole.substring(with: hit.range(at: 1)).uppercased()
            if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
            guard vivid(hex) else { continue }
            count[hex, default: 0] += 1
        }
        return count.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map { $0.key }
    }
    static func parts(_ hex: String) -> [Double] {
        let value = Int(hex, radix: 16) ?? 0
        return [Double(value >> 16 & 255), Double(value >> 8 & 255), Double(value & 255)]
    }
    static func vivid(_ hex: String) -> Bool { let p = parts(hex); return (p.max() ?? 0) - (p.min() ?? 0) > 42 }
    static func apart(_ a: String, _ b: String) -> Double { zip(parts(a), parts(b)).map { ($0 - $1) * ($0 - $1) }.reduce(0, +).squareRoot() }

    /// A paper and a drawing colour that can be told apart.
    static func pair(_ found: [String]) -> (String, String) {
        guard let main = found.first else { return ("FFF6E6", "16181B") }
        if let second = found.dropFirst().first(where: { apart($0, main) > 150 }) { return (main, second) }
        let light = parts(main).reduce(0, +) / 3
        return light > 150 ? (main, "16181B") : ("FFF6E6", main)
    }

    static func read(_ raw: String) async throws -> KDBrand {
        guard let host = host(raw), let url = URL(string: "https://" + host) else { throw KDWriterProblem.nothingToUse("That does not look like a website") }
        let (html, base) = try await page(url)
        var css = html
        guard let rule = try? NSRegularExpression(pattern: "<link[^>]+href=[\"']([^\"']+\\.css[^\"']*)", options: [.caseInsensitive]) else { throw URLError(.cannotParseResponse) }
        let whole = html as NSString
        for hit in rule.matches(in: html, options: [], range: NSRange(location: 0, length: whole.length)).prefix(4) {
            if let sheet = URL(string: tidy(whole.substring(with: hit.range(at: 1))), relativeTo: base), let more = try? await page(sheet.absoluteURL).0 { css += more }
        }
        var found = colours(css)
        let theme = meta(html, ["theme-color"]).replacingOccurrences(of: "#", with: "").uppercased()
        if theme.count == 6, vivid(theme) { found.removeAll { $0 == theme }; found.insert(theme, at: 0) }
        var brand = KDBrand(name: name(html, host), site: host, line: String(meta(html, ["og:description", "description"]).prefix(90)))
        (brand.ground, brand.main) = pair(found)
        for address in [first("<link[^>]*rel=[\"']apple-touch-icon[^\"']*[\"'][^>]*href=[\"']([^\"']+)", html), first("<img[^>]*(?:class|alt|id)=[\"'][^\"']*logo[^\"']*[\"'][^>]*src=[\"']([^\"']+)", html), first("<img[^>]*src=[\"']([^\"']*logo[^\"']*)", html), first("<link[^>]*rel=[\"'][^\"']*icon[^\"']*[\"'][^>]*href=[\"']([^\"']+)", html)].compactMap({ $0 }) {
            guard let place = URL(string: tidy(address), relativeTo: base)?.absoluteURL, place.scheme == "https", let (data, _) = try? await URLSession.shared.data(from: place), data.count < 4_000_000, let small = shrink(data) else { continue }
            brand.logo = small
            break
        }
        let shared = meta(html, ["og:image", "twitter:image"])
        if !shared.isEmpty, let place = URL(string: shared, relativeTo: base)?.absoluteURL, place.scheme == "https", let (data, _) = try? await URLSession.shared.data(from: place), data.count < 8_000_000 { brand.photo = shrink(data, to: 700) }
        return brand
    }

    static func name(_ html: String, _ host: String) -> String {
        let site = meta(html, ["og:site_name", "application-name"])
        if !site.isEmpty, site.count < 40 { return site }
        let title = tidy(first("<title[^>]*>([^<]+)", html) ?? "")
        let part = title.components(separatedBy: CharacterSet(charactersIn: "|\u{2013}\u{2014}:\u{00B7}")).first?.components(separatedBy: " - ").first?.trimmingCharacters(in: .whitespaces) ?? ""
        if !part.isEmpty, part.count < 34 { return part }
        return host.split(separator: ".").first.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? host
    }

    private static func page(_ url: URL) async throws -> (String, URL) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 14
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.4 Safari/605.1.15 KeyDo", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw KDWriterProblem.nothingToUse("The website did not answer") }
        return (String(decoding: data.prefix(1_500_000), as: UTF8.self), response.url ?? url)
    }

    private static func shrink(_ data: Data, to most: CGFloat = 360) -> String? {
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let k = min(1, most / max(image.size.width, image.size.height)), size = NSSize(width: max(1, image.size.width * k), height: max(1, image.size.height * k))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:]).map { "data:image/png;base64," + $0.base64EncodedString() }
    }
}

enum KDBrands {
    static let key = "keydoBrands"
    static var all: [KDBrand] {
        guard let data = UserDefaults.standard.data(forKey: key), let list = try? JSONDecoder().decode([KDBrand].self, from: data) else { return [] }
        return list
    }
    static func save(_ brand: KDBrand) {
        var list = all.filter { $0.site != brand.site }
        list.insert(brand, at: 0)
        store(Array(list.prefix(30)))
    }
    static func remove(_ brand: KDBrand) { store(all.filter { $0.site != brand.site }) }
    private static func store(_ list: [KDBrand]) { if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) } }

    /// The brand named in a sentence: its name, its name without "the", or its website.
    static func named(in words: String, among list: [KDBrand] = all) -> (brand: KDBrand, said: String)? {
        for brand in list {
            let bare = brand.name.replacingOccurrences(of: "^the ", with: "", options: [.regularExpression, .caseInsensitive]), stem = String(brand.site.split(separator: ".").first ?? "")
            for name in [brand.site, "the " + bare, brand.name, bare, stem, bare.replacingOccurrences(of: " ", with: "")] where name.count > 2 {
                let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: name) + "(?:'s|\u{2019}s)?(?![\\p{L}\\p{N}])"
                if let hit = words.range(of: pattern, options: [.regularExpression, .caseInsensitive]) { return (brand, String(words[hit])) }
            }
        }
        return nil
    }

    /// Words for the poster without the brand, which goes on it as a logo.
    static func strip(_ words: String, _ said: String) -> String {
        words.replacingOccurrences(of: "(?:\\b(?:for|from|of|by)\\s+)?" + NSRegularExpression.escapedPattern(for: said) + "(?:\\s+(?:for|about|saying)\\b)?", with: " for ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).replacingOccurrences(of: "( for)+ (?=for )", with: " ", options: .regularExpression).replacingOccurrences(of: " for$", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    static func dress(_ poster: KDPoster, _ brand: KDBrand) -> KDPoster {
        var made = poster
        made.ground = brand.ground
        made.main = brand.main
        made.logo = brand.logo
        made.brand = brand.name
        // No drawing fits the subject: the site's own picture is better than a plain shape.
        if made.theme == "any", made.photo.isEmpty, let photo = brand.photo { made.photo = photo }
        return made
    }
    /// One picture that is only the brand: its logo, its line and its address.
    static func card(_ brand: KDBrand) -> KDPoster {
        var made = KDPoster()
        made.design = "logo"
        made.title = brand.name
        made.line = brand.line
        made.foot = brand.site
        made.ground = brand.ground
        made.main = brand.main
        made.logo = brand.logo
        return made
    }
}
