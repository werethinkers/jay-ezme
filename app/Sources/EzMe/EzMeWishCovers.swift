// EzMeWishCovers.swift
// Cover pictures made from an app's name, drawn on this Mac (no credits, no internet).
// Birthday and anniversary apps use the real card KeyDo draws; every other app gets a poster:
// a warm gradient chosen from its name, the name in big condensed capitals, its icon and sparkles.
import AppKit
import SwiftUI

@MainActor enum WishCoverArt {
    private static let palettes: [(NSColor, NSColor)] = [
        (NSColor(srgbRed: 0.98, green: 0.45, blue: 0.35, alpha: 1), NSColor(srgbRed: 0.96, green: 0.72, blue: 0.52, alpha: 1)),
        (NSColor(srgbRed: 0.42, green: 0.27, blue: 0.62, alpha: 1), NSColor(srgbRed: 0.93, green: 0.45, blue: 0.62, alpha: 1)),
        (NSColor(srgbRed: 0.10, green: 0.36, blue: 0.40, alpha: 1), NSColor(srgbRed: 0.95, green: 0.78, blue: 0.45, alpha: 1)),
        (NSColor(srgbRed: 0.55, green: 0.12, blue: 0.24, alpha: 1), NSColor(srgbRed: 0.95, green: 0.62, blue: 0.40, alpha: 1)),
        (NSColor(srgbRed: 0.13, green: 0.20, blue: 0.45, alpha: 1), NSColor(srgbRed: 0.55, green: 0.72, blue: 0.95, alpha: 1)),
        (NSColor(srgbRed: 0.18, green: 0.42, blue: 0.30, alpha: 1), NSColor(srgbRed: 0.85, green: 0.88, blue: 0.50, alpha: 1))
    ]

    /// PNG data of a cover for this app (3:4, 900 x 1200).
    static func png(for app: WishApp) -> Data? {
        let lower = app.name.lowercased()
        if lower.contains("birthday") || lower.contains("hbd") || lower.contains("anniversary") || lower.contains("hwa"),
           let card = ZervaSamples.card(for: app.name), let tiff = card.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
            return rep.representation(using: .png, properties: [:])
        }
        let w = 900, h = 1200
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        defer { NSGraphicsContext.restoreGraphicsState() }
        let seed = app.name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let (c1, c2) = palettes[seed % palettes.count]
        let rect = NSRect(x: 0, y: 0, width: w, height: h)
        NSGradient(starting: c1, ending: c2)?.draw(in: rect, angle: 62)
        // Soft light blobs
        for (i, spot) in [(0.2, 0.82), (0.85, 0.35), (0.5, 0.1)].enumerated() {
            let r = CGFloat(260 + i * 60)
            let blob = NSRect(x: CGFloat(w) * spot.0 - r, y: CGFloat(h) * spot.1 - r, width: r * 2, height: r * 2)
            NSColor.white.withAlphaComponent(0.10).setFill()
            NSBezierPath(ovalIn: blob).fill()
        }
        // Icon
        if let symbol = NSImage(systemSymbolName: app.artwork, accessibilityDescription: nil) ?? NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: 300, weight: .semibold)
            if let big = symbol.withSymbolConfiguration(config) {
                let tinted = NSImage(size: big.size, flipped: false) { r in
                    big.draw(in: r); NSColor.white.withAlphaComponent(0.95).set(); r.fill(using: .sourceAtop); return true
                }
                let box = NSRect(x: (CGFloat(w) - tinted.size.width) / 2, y: 640, width: tinted.size.width, height: tinted.size.height)
                tinted.draw(in: box)
            }
        }
        // Sparkles
        for (x, y, size) in [(150.0, 1000.0, 46.0), (760.0, 930.0, 34.0), (700.0, 640.0, 26.0), (210.0, 700.0, 22.0)] { sparkle(CGPoint(x: x, y: y), CGFloat(size)) }
        // Name in big condensed capitals
        let title = app.name.uppercased()
        let font = fitted(title, maxWidth: 780, start: 190)
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byWordWrapping; para.lineHeightMultiple = 0.88
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: para, .kern: -2]
        let textRect = NSRect(x: 60, y: 150, width: 780, height: 420)
        let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.25); shadow.shadowBlurRadius = 18; shadow.shadowOffset = NSSize(width: 0, height: -6)
        NSGraphicsContext.current?.saveGraphicsState(); shadow.set()
        NSAttributedString(string: title, attributes: attrs).draw(with: textRect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        NSGraphicsContext.current?.restoreGraphicsState()
        // Tag line
        let tag = app.tagline.isEmpty ? app.kind.title : app.tagline
        let tagAttrs: [NSAttributedString.Key: Any] = [.font: NSFont(name: "PlusJakartaSans-Bold", size: 40) ?? NSFont.systemFont(ofSize: 40, weight: .bold), .foregroundColor: NSColor.white.withAlphaComponent(0.92), .paragraphStyle: para]
        NSAttributedString(string: tag, attributes: tagAttrs).draw(with: NSRect(x: 60, y: 70, width: 780, height: 70), options: [.usesLineFragmentOrigin])
        return rep.representation(using: .png, properties: [:])
    }

    private static func fitted(_ text: String, maxWidth: CGFloat, start: CGFloat) -> NSFont {
        var size = start
        let name = "BigShouldersDisplayThin-Black"
        while size > 70 {
            let font = NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size, weight: .black)
            let words = text.split(separator: " ").map(String.init)
            let widest = words.map { ($0 as NSString).size(withAttributes: [.font: font, .kern: -2]).width }.max() ?? 0
            let lines = max(1, Int(ceil(Double(text.count) / 10)))
            if widest <= maxWidth && CGFloat(lines) * size * 0.88 <= 420 { return font }
            size -= 8
        }
        return NSFont(name: name, size: 70) ?? NSFont.systemFont(ofSize: 70, weight: .black)
    }

    private static func sparkle(_ c: CGPoint, _ r: CGFloat) {
        let path = NSBezierPath()
        path.move(to: CGPoint(x: c.x, y: c.y + r))
        path.curve(to: CGPoint(x: c.x + r, y: c.y), controlPoint1: CGPoint(x: c.x + r * 0.1, y: c.y + r * 0.1), controlPoint2: CGPoint(x: c.x + r * 0.1, y: c.y + r * 0.1))
        path.curve(to: CGPoint(x: c.x, y: c.y - r), controlPoint1: CGPoint(x: c.x + r * 0.1, y: c.y - r * 0.1), controlPoint2: CGPoint(x: c.x + r * 0.1, y: c.y - r * 0.1))
        path.curve(to: CGPoint(x: c.x - r, y: c.y), controlPoint1: CGPoint(x: c.x - r * 0.1, y: c.y - r * 0.1), controlPoint2: CGPoint(x: c.x - r * 0.1, y: c.y - r * 0.1))
        path.curve(to: CGPoint(x: c.x, y: c.y + r), controlPoint1: CGPoint(x: c.x - r * 0.1, y: c.y + r * 0.1), controlPoint2: CGPoint(x: c.x - r * 0.1, y: c.y + r * 0.1))
        NSColor.white.withAlphaComponent(0.9).setFill(); path.fill()
    }

    /// Makes and saves a cover for the app; returns false when it could not be made.
    @discardableResult
    static func create(for app: WishApp, store: WishStore) -> Bool {
        guard let data = png(for: app) else { return false }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cover-" + UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: temp) }
        guard (try? data.write(to: temp)) != nil, let imported = store.importMedia(from: temp) else { return false }
        var updated = store.app(id: app.id) ?? app
        updated.coverFile = imported.file
        updated.coverFraming = nil
        store.updateApp(updated)
        return true
    }
}
