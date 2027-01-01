// Wish Studio: the default backgrounds. KeyDo draws these itself, in a paper-cut style, as transparent PNGs:
// only the decoration and a soft cream writing panel are drawn, so the space around them is the BASE COLOUR, which the
// person can change at any time (Background colour swatches, or by voice). Every new Wish app starts with the whole set.
import SwiftUI
import AppKit

/// Which looks have a light writing panel. Text on them stays dark even when the base colour is dark.
enum WishLookPanel {
    static func mark(_ file: String) { UserDefaults.standard.set(true, forKey: "wishLookPanel." + file) }
    static func has(_ file: String) -> Bool { UserDefaults.standard.bool(forKey: "wishLookPanel." + file) }
}

enum WishPaperLooks {
    struct Spec { var name: String; var panel: Bool }
    /// The base colour a new app starts with. Every template of an app shares one base colour, which the person can change any time.
    static let defaultBase = "#17306B"

    static let specs: [Spec] = [
        Spec(name: "Paper waves", panel: true),
        Spec(name: "Rainbow sky", panel: true),
        Spec(name: "Confetti circles", panel: true),
        Spec(name: "Night lotus", panel: true),
        Spec(name: "Blossom night", panel: true),
        Spec(name: "Sunrise temple", panel: true),
        Spec(name: "Gold mandala", panel: true),
        Spec(name: "Sunshine arches", panel: false),
        Spec(name: "Sun and sea", panel: true),
        Spec(name: "Playful ribbons", panel: true)
    ]

    static var count: Int { specs.count }

    /// All the looks at one size. The first is what a new app shows first.
    @MainActor static func makeAll(size: Int = 1400) -> [NSImage] { (0..<specs.count).compactMap { draw($0, size: size) } }

    // MARK: drawing

    private static func col(_ hex: String, _ alpha: CGFloat = 1) -> NSColor { NSColor(templateHex: hex).withAlphaComponent(alpha) }

    @MainActor static func draw(_ index: Int, size: Int) -> NSImage? {
        guard let rep = TemplateImages.bitmap(width: size, height: size), let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let art = PaperArt(s: CGFloat(size))
        switch index {
        case 0: art.waves()
        case 1: art.rainbowSky()
        case 2: art.circles()
        case 3: art.nightLotus()
        case 4: art.blossomNight()
        case 5: art.sunriseTemple()
        case 6: art.mandala()
        case 7: art.arches()
        case 8: art.sunSea()
        default: art.ribbons()
        }
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: size, height: size))
        image.addRepresentation(rep)
        return image
    }

    // MARK: the pen

    struct PaperArt {
        let s: CGFloat

        let coral = WishPaperLooks.col("#F26B4B"), coralSoft = WishPaperLooks.col("#FF8E73"), yellow = WishPaperLooks.col("#FFCF1F")
        let blue = WishPaperLooks.col("#2E9BEA"), navy = WishPaperLooks.col("#17306B"), mint = WishPaperLooks.col("#86DFB6")
        let pink = WishPaperLooks.col("#F7A6B5"), pinkDeep = WishPaperLooks.col("#EE7F98"), leaf = WishPaperLooks.col("#63B86E")
        let leafDark = WishPaperLooks.col("#3F9650"), cream = WishPaperLooks.col("#FFF6E6"), gold = WishPaperLooks.col("#D7A13A")
        let goldLight = WishPaperLooks.col("#F2CC6B"), sky = WishPaperLooks.col("#7CCBF6")

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }

        func fill(_ path: NSBezierPath, _ color: NSColor) { color.setFill(); path.fill() }
        func stroke(_ path: NSBezierPath, _ color: NSColor, _ width: CGFloat) { path.lineWidth = width * s; color.setStroke(); path.stroke() }
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: NSColor) {
            fill(NSBezierPath(ovalIn: NSRect(x: (x - r) * s, y: (y - r) * s, width: r * 2 * s, height: r * 2 * s)), color)
        }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat, _ color: NSColor) {
            fill(NSBezierPath(roundedRect: NSRect(x: x * s, y: y * s, width: w * s, height: h * s), xRadius: radius * s, yRadius: radius * s), color)
        }

        /// A soft cream writing panel with a gentle shadow, so paper-cut layers look lifted.
        func panel(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat) {
            for step in 0..<6 {
                let grow = CGFloat(step) * 0.0035
                let shade = NSBezierPath(roundedRect: NSRect(x: (x - grow) * s, y: (y - grow - 0.006) * s, width: (w + grow * 2) * s, height: (h + grow * 2) * s),
                                         xRadius: (radius + grow) * s, yRadius: (radius + grow) * s)
                fill(shade, NSColor.black.withAlphaComponent(0.035))
            }
            rect(x, y, w, h, radius: radius, cream)
        }

        func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: NSColor) {
            let path = NSBezierPath()
            for point in 0..<8 {
                let radius = point % 2 == 0 ? r : r * 0.3
                let angle = CGFloat.pi / 2 + CGFloat(point) * CGFloat.pi / 4
                let spot = CGPoint(x: x * s + cos(angle) * radius * s, y: y * s + sin(angle) * radius * s)
                if point == 0 { path.move(to: spot) } else { path.line(to: spot) }
            }
            path.close(); fill(path, color)
        }

        func rotated(_ path: NSBezierPath, about x: CGFloat, _ y: CGFloat, by angle: CGFloat) -> NSBezierPath {
            var move = AffineTransform(translationByX: x * s, byY: y * s)
            move.rotate(byRadians: angle)
            path.transform(using: move)
            return path
        }

        /// A pointed petal pointing up from the origin, length l (0..1 of the card).
        func petalPath(_ l: CGFloat, _ w: CGFloat) -> NSBezierPath {
            let path = NSBezierPath()
            path.move(to: .zero)
            path.curve(to: CGPoint(x: 0, y: l * s), controlPoint1: CGPoint(x: w * s, y: l * 0.25 * s), controlPoint2: CGPoint(x: w * 0.7 * s, y: l * 0.85 * s))
            path.curve(to: .zero, controlPoint1: CGPoint(x: -w * 0.7 * s, y: l * 0.85 * s), controlPoint2: CGPoint(x: -w * s, y: l * 0.25 * s))
            path.close()
            return path
        }

        func lotus(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ petal: NSColor, _ light: NSColor, tilt: CGFloat = 0) {
            for angle in [-1.05, 1.05] { fill(rotated(petalPath(size, size * 0.34), about: x, y, by: CGFloat(angle) + tilt), petal) }
            for angle in [-0.52, 0.52] { fill(rotated(petalPath(size * 1.05, size * 0.34), about: x, y, by: CGFloat(angle) + tilt), light) }
            fill(rotated(petalPath(size * 1.12, size * 0.36), about: x, y, by: tilt), petal)
            circle(x, y + size * 0.3, size * 0.09, yellow)
        }

        func leafShape(_ x: CGFloat, _ y: CGFloat, _ l: CGFloat, _ angle: CGFloat, _ color: NSColor) {
            fill(rotated(petalPath(l, l * 0.32), about: x, y, by: angle), color)
        }

        func blossom(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            for point in 0..<5 {
                let angle = CGFloat(point) * 2 * CGFloat.pi / 5 + 0.3
                circle(x + cos(angle) * r * 0.62, y + sin(angle) * r * 0.62, r * 0.5, pink)
            }
            circle(x, y, r * 0.34, yellow)
        }

        func branch(from a: CGPoint, to b: CGPoint, bend: CGFloat) {
            let path = NSBezierPath()
            path.move(to: p(a.x, a.y))
            path.curve(to: p(b.x, b.y), controlPoint1: p(a.x + (b.x - a.x) * 0.3, a.y + bend), controlPoint2: p(a.x + (b.x - a.x) * 0.7, b.y - bend))
            stroke(path, WishPaperLooks.col("#8A5A3A"), 0.008)
        }

        func cloud(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ color: NSColor, swirl: NSColor? = nil) {
            let h = w * 0.42
            circle(x - w * 0.25, y + h * 0.1, h * 0.55, color)
            circle(x + w * 0.05, y + h * 0.3, h * 0.72, color)
            circle(x + w * 0.3, y + h * 0.05, h * 0.5, color)
            rect(x - w * 0.5, y - h * 0.32, w, h * 0.56, radius: h * 0.28, color)
            if let swirl {
                let path = NSBezierPath()
                path.appendArc(withCenter: p(x + w * 0.02, y + h * 0.3), radius: h * 0.3 * s, startAngle: 30, endAngle: 300)
                stroke(path, swirl, 0.004)
            }
        }

        func crescent(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: NSColor) {
            let path = NSBezierPath()
            path.appendOval(in: NSRect(x: (x - r) * s, y: (y - r) * s, width: r * 2 * s, height: r * 2 * s))
            path.appendOval(in: NSRect(x: (x - r + r * 0.55) * s, y: (y - r + r * 0.25) * s, width: r * 1.7 * s, height: r * 1.7 * s))
            path.windingRule = .evenOdd
            fill(path, color)
        }

        /// A wavy band filling one corner. `corner` 0 top-left, 1 bottom-right, 2 top-right, 3 bottom-left.
        func band(corner: Int, depth: CGFloat, _ color: NSColor) {
            let path = NSBezierPath()
            switch corner {
            case 0:
                path.move(to: p(0, 1)); path.line(to: p(0, 1 - depth * 0.9))
                path.curve(to: p(depth * 1.1, 1), controlPoint1: p(depth * 0.15, 1 - depth * 0.35), controlPoint2: p(depth * 0.55, 1 - depth * 0.02))
            case 1:
                path.move(to: p(1, 0)); path.line(to: p(1 - depth * 0.9, 0))
                path.curve(to: p(1, depth * 1.1), controlPoint1: p(1 - depth * 0.35, depth * 0.15), controlPoint2: p(1 - depth * 0.02, depth * 0.55))
            case 2:
                path.move(to: p(1, 1)); path.line(to: p(1 - depth * 1.1, 1))
                path.curve(to: p(1, 1 - depth * 0.9), controlPoint1: p(1 - depth * 0.55, 1 - depth * 0.02), controlPoint2: p(1 - depth * 0.15, 1 - depth * 0.35))
            default:
                path.move(to: p(0, 0)); path.line(to: p(0, depth * 1.1))
                path.curve(to: p(depth * 0.9, 0), controlPoint1: p(depth * 0.02, depth * 0.55), controlPoint2: p(depth * 0.35, depth * 0.15))
            }
            path.close(); fill(path, color)
        }

        func watermarkOm() {
            let font = NSFont.systemFont(ofSize: s * 0.13, weight: .light)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(srgbRed: 0.95, green: 0.62, blue: 0.5, alpha: 0.2)]
            NSAttributedString(string: "\u{0950}", attributes: attributes).draw(at: p(0.72, 0.12))
        }

        // MARK: the ten looks

        func waves() {
            panel(0.07, 0.08, 0.86, 0.84, radius: 0.07)
            band(corner: 0, depth: 0.34, blue); band(corner: 0, depth: 0.27, mint); band(corner: 0, depth: 0.2, yellow)
            band(corner: 1, depth: 0.34, blue); band(corner: 1, depth: 0.27, mint); band(corner: 1, depth: 0.2, yellow)
            panel(0.08, 0.1, 0.84, 0.8, radius: 0.065)
            circle(0.93, 0.93, 0.02, yellow); circle(0.07, 0.07, 0.014, pink)
        }

        func rainbowSky() {
            for (i, color) in [coral, yellow, sky, mint, pink].enumerated() {
                let r = 0.36 - CGFloat(i) * 0.045
                circle(0.02, 0.98, r, color)
            }
            star(0.85, 0.93, 0.03, yellow); star(0.7, 0.95, 0.018, yellow); star(0.08, 0.06, 0.025, yellow)
            for (i, color) in [mint, sky, yellow, coral].enumerated() {
                let r = 0.3 - CGFloat(i) * 0.05
                circle(1.0, 0.0, r, color)
            }
            panel(0.09, 0.13, 0.82, 0.72, radius: 0.06)
        }

        func circles() {
            let list: [(CGFloat, CGFloat, CGFloat, NSColor)] = [(0.06, 0.95, 0.15, yellow), (0.34, 1.0, 0.12, coral), (0.72, 1.0, 0.13, blue), (1.0, 0.92, 0.12, mint),
                (0.0, 0.62, 0.11, mint), (1.0, 0.55, 0.1, yellow), (0.0, 0.28, 0.12, coral), (1.0, 0.2, 0.13, coral), (0.2, 0.0, 0.13, mint), (0.58, 0.0, 0.14, yellow), (0.92, 0.0, 0.12, blue)]
            for c in list { circle(c.0, c.1, c.2, c.3) }
            panel(0.07, 0.07, 0.86, 0.86, radius: 0.09)
            star(0.08, 0.9, 0.022, yellow); star(0.93, 0.08, 0.02, yellow)
        }

        func nightLotus() {
            panel(0.07, 0.07, 0.86, 0.86, radius: 0.12)
            crescent(0.13, 0.91, 0.05, yellow)
            let twinkles: [(CGFloat, CGFloat, CGFloat)] = [(0.22, 0.95, 0.02), (0.3, 0.9, 0.012), (0.55, 0.96, 0.015), (0.95, 0.5, 0.015), (0.05, 0.5, 0.014), (0.05, 0.3, 0.012), (0.62, 0.05, 0.015)]
            for d in twinkles { star(d.0, d.1, d.2, yellow) }
            leafShape(0.04, 0.03, 0.2, 0.95, leafDark); leafShape(0.04, 0.03, 0.17, 0.2, leaf); leafShape(0.2, 0.0, 0.16, -0.5, blue)
            lotus(0.1, 0.1, 0.17, coralSoft, yellow, tilt: -0.15)
            leafShape(0.96, 0.78, 0.2, -2.3, leaf)
            lotus(0.9, 0.86, 0.14, coral, coralSoft, tilt: 2.8)
            circle(0.04, 0.52, 0.02, pinkDeep); leafShape(0.04, 0.5, 0.06, 0.0, leaf)
            watermarkOm()
        }

        func blossomNight() {
            panel(0.08, 0.16, 0.84, 0.72, radius: 0.1)
            branch(from: CGPoint(x: 0.0, y: 0.82), to: CGPoint(x: 0.24, y: 0.98), bend: 0.04)
            let flowers: [(CGFloat, CGFloat, CGFloat)] = [(0.04, 0.95, 0.04), (0.13, 0.92, 0.035), (0.2, 0.96, 0.03)]
            for b in flowers { blossom(b.0, b.1, b.2) }
            leafShape(0.08, 0.88, 0.07, -0.6, leaf); leafShape(0.18, 0.93, 0.06, 0.9, leaf)
            crescent(0.88, 0.92, 0.055, coral)
            cloud(0.6, 0.93, 0.2, mint, swirl: WishPaperLooks.col("#5DBE95")); cloud(0.93, 0.78, 0.14, mint, swirl: WishPaperLooks.col("#5DBE95")); cloud(0.05, 0.6, 0.12, mint)
            let twinkles: [(CGFloat, CGFloat, CGFloat)] = [(0.36, 0.95, 0.014), (0.75, 0.97, 0.012), (0.95, 0.6, 0.014)]
            for d in twinkles { star(d.0, d.1, d.2, yellow) }
            // water
            for (i, color) in [WishPaperLooks.col("#1E6FD0"), WishPaperLooks.col("#2B86E6")].enumerated() {
                let path = NSBezierPath()
                let top = 0.1 - CGFloat(i) * 0.03
                path.move(to: p(0, 0)); path.line(to: p(0, top))
                path.curve(to: p(0.5, top + 0.02), controlPoint1: p(0.15, top + 0.05), controlPoint2: p(0.35, top - 0.03))
                path.curve(to: p(1, top), controlPoint1: p(0.65, top + 0.07), controlPoint2: p(0.85, top - 0.02))
                path.line(to: p(1, 0)); path.close(); fill(path, color)
            }
            for i in 0..<5 { rect(0.38 + CGFloat(i) * 0.008, 0.045 + CGFloat(i) * 0.012, 0.24 - CGFloat(i) * 0.016, 0.006, radius: 0.003, yellow) }
            leafShape(0.93, 0.07, 0.12, -0.3, leaf); blossom(0.93, 0.14, 0.03)
            watermarkOm()
        }

        func sunriseTemple() {
            let glow = [WishPaperLooks.col("#FFB199"), WishPaperLooks.col("#FFCB8E"), WishPaperLooks.col("#FFE3A3")]
            for (i, color) in glow.enumerated() { circle(0.5, 0.86, 0.3 - CGFloat(i) * 0.06, color) }
            panel(0.07, 0.1, 0.86, 0.74, radius: 0.08)
            // dome and small domes
            let dome = NSBezierPath()
            dome.move(to: p(0.34, 0.83)); dome.curve(to: p(0.5, 0.95), controlPoint1: p(0.34, 0.9), controlPoint2: p(0.42, 0.95))
            dome.curve(to: p(0.66, 0.83), controlPoint1: p(0.58, 0.95), controlPoint2: p(0.66, 0.9)); dome.close()
            fill(dome, WishPaperLooks.col("#FBD9C7"))
            rect(0.49, 0.945, 0.012, 0.04, radius: 0.004, gold)
            let domeXs: [CGFloat] = [0.24, 0.76]
            for x in domeXs {
                let small = NSBezierPath()
                small.move(to: p(x - 0.07, 0.83)); small.curve(to: p(x, 0.9), controlPoint1: p(x - 0.07, 0.87), controlPoint2: p(x - 0.04, 0.9))
                small.curve(to: p(x + 0.07, 0.83), controlPoint1: p(x + 0.04, 0.9), controlPoint2: p(x + 0.07, 0.87)); small.close()
                fill(small, WishPaperLooks.col("#FBD9C7")); rect(x - 0.004, 0.895, 0.008, 0.025, radius: 0.003, gold)
            }
            rect(0.18, 0.815, 0.64, 0.022, radius: 0.011, gold)
            cloud(0.12, 0.86, 0.16, WishPaperLooks.col("#FFE9E1")); cloud(0.89, 0.86, 0.16, WishPaperLooks.col("#FFE9E1"))
            // lotus pond
            circle(0.0, 0.08, 0.16, mint); circle(0.08, 0.05, 0.13, leaf)
            circle(1.0, 0.08, 0.16, mint); circle(0.92, 0.05, 0.13, leaf)
            rect(0.3, 0.0, 0.4, 0.07, radius: 0.0, blue)
            for i in 0..<4 { rect(0.38 + CGFloat(i) * 0.01, 0.015 + CGFloat(i) * 0.014, 0.24 - CGFloat(i) * 0.02, 0.006, radius: 0.003, yellow) }
            lotus(0.12, 0.08, 0.14, pinkDeep, pink, tilt: -0.1); lotus(0.88, 0.07, 0.12, pinkDeep, pink, tilt: 0.1)
            watermarkOm()
        }

        func mandala() {
            panel(0.11, 0.11, 0.78, 0.78, radius: 0.02)
            let line = NSBezierPath(roundedRect: NSRect(x: 0.122 * s, y: 0.122 * s, width: 0.756 * s, height: 0.756 * s), xRadius: 0.012 * s, yRadius: 0.012 * s)
            stroke(line, gold, 0.004)
            for (x, y) in [(0.0, 1.0), (1.0, 1.0), (0.0, 0.0), (1.0, 0.0)] { rosette(CGFloat(x), CGFloat(y), 0.2) }
            rosette(0.5, 1.0, 0.1); rosette(0.5, 0.0, 0.1)
            let beads: [(CGFloat, CGFloat)] = [(0.3, 0.955), (0.7, 0.955), (0.3, 0.045), (0.7, 0.045)]
            for d in beads { circle(d.0, d.1, 0.006, goldLight) }
            let rule = NSBezierPath(); rule.move(to: p(0.34, 0.058)); rule.line(to: p(0.66, 0.058)); stroke(rule, goldLight, 0.002)
            star(0.05, 0.5, 0.02, goldLight); star(0.95, 0.5, 0.02, goldLight)
        }

        func rosette(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            for ring in 0..<3 {
                let count = 12 + ring * 2
                let length = r * (1.0 - CGFloat(ring) * 0.3)
                for k in 0..<count {
                    let angle = CGFloat(k) * 2 * CGFloat.pi / CGFloat(count)
                    let petal = rotated(petalPath(length, length * 0.22), about: x, y, by: angle)
                    fill(petal, ring % 2 == 0 ? gold : WishPaperLooks.col("#B9792B"))
                    let copy = rotated(petalPath(length, length * 0.22), about: x, y, by: angle)
                    stroke(copy, goldLight, 0.0018)
                }
            }
            circle(x, y, r * 0.16, goldLight)
        }

        func arches() {
            // Light paper look: only a thin double border, arches and lotus. The base colour is the paper.
            let inner = NSBezierPath(roundedRect: NSRect(x: 0.02 * s, y: 0.02 * s, width: 0.96 * s, height: 0.96 * s), xRadius: 0.012 * s, yRadius: 0.012 * s)
            stroke(inner, gold, 0.004)
            let outer = NSBezierPath(roundedRect: NSRect(x: 0.03 * s, y: 0.03 * s, width: 0.94 * s, height: 0.94 * s), xRadius: 0.012 * s, yRadius: 0.012 * s)
            stroke(outer, goldLight, 0.0018)
            let faint = WishPaperLooks.col("#E9B86B", 0.75)
            let archList: [(CGFloat, CGFloat)] = [(0.5, 0.2), (0.3, 0.14), (0.7, 0.14)]
            for (x, w) in archList {
                let arch = NSBezierPath()
                arch.move(to: p(x - w / 2, 0.82)); arch.line(to: p(x - w / 2, 0.93))
                arch.curve(to: p(x, 0.985), controlPoint1: p(x - w / 2, 0.96), controlPoint2: p(x - w * 0.15, 0.97))
                arch.curve(to: p(x + w / 2, 0.93), controlPoint1: p(x + w * 0.15, 0.97), controlPoint2: p(x + w / 2, 0.96))
                arch.line(to: p(x + w / 2, 0.82))
                stroke(arch, faint, 0.004)
                rect(x - w / 2 - 0.006, 0.8, w + 0.012, 0.014, radius: 0.004, WishPaperLooks.col("#F3D79C"))
            }
            let capXs: [CGFloat] = [0.1, 0.9]
            for x in capXs { rect(x - 0.05, 0.93, 0.1, 0.03, radius: 0.01, WishPaperLooks.col("#F3D79C")); circle(x, 0.975, 0.02, WishPaperLooks.col("#F3D79C")) }
            for (x, y, flip) in [(0.08, 0.08, 1.0), (0.92, 0.08, -1.0)] {
                lotus(CGFloat(x), CGFloat(y), 0.1, coralSoft, WishPaperLooks.col("#FFB9A3"), tilt: CGFloat(flip) * 0.1)
                leafShape(CGFloat(x) - 0.03 * CGFloat(flip), CGFloat(y) - 0.04, 0.09, -0.6 * CGFloat(flip) + 1.2, WishPaperLooks.col("#C8B45A"))
            }
            branch(from: CGPoint(x: 0.0, y: 0.76), to: CGPoint(x: 0.08, y: 0.95), bend: 0.02)
            for (x, y) in [(0.03, 0.88), (0.06, 0.93), (0.02, 0.8)] { circle(CGFloat(x), CGFloat(y), 0.008, coral) }
            branch(from: CGPoint(x: 1.0, y: 0.76), to: CGPoint(x: 0.92, y: 0.95), bend: 0.02)
            for (x, y) in [(0.97, 0.88), (0.94, 0.93), (0.98, 0.8)] { circle(CGFloat(x), CGFloat(y), 0.008, coral) }
            watermarkOm()
        }

        func sunSea() {
            panel(0.07, 0.19, 0.86, 0.66, radius: 0.09)
            // sun and clouds
            circle(0.13, 0.9, 0.065, coral)
            for i in 0..<5 {
                let angle = CGFloat.pi * 0.05 + CGFloat(i) * CGFloat.pi * 0.2
                let ray = NSBezierPath(); ray.move(to: p(0.13 + cos(angle) * 0.085, 0.9 + sin(angle) * 0.085)); ray.line(to: p(0.13 + cos(angle) * 0.105, 0.9 + sin(angle) * 0.105))
                stroke(ray, yellow, 0.008)
            }
            cloud(0.1, 0.87, 0.16, cream); cloud(0.86, 0.91, 0.22, mint); cloud(0.9, 0.88, 0.14, cream)
            star(0.45, 0.93, 0.02, yellow); star(0.66, 0.91, 0.014, yellow); star(0.96, 0.78, 0.016, yellow)
            // waves
            for (i, color) in [coral, yellow, blue, navy].enumerated() {
                let path = NSBezierPath()
                let top = 0.16 - CGFloat(i) * 0.035
                path.move(to: p(0, 0)); path.line(to: p(0, top))
                path.curve(to: p(0.5, top + 0.02), controlPoint1: p(0.12, top + 0.06), controlPoint2: p(0.32, top - 0.04))
                path.curve(to: p(1, top + 0.01), controlPoint1: p(0.68, top + 0.08), controlPoint2: p(0.85, top - 0.03))
                path.line(to: p(1, 0)); path.close(); fill(path, color)
            }
            let border = NSBezierPath(roundedRect: NSRect(x: 0.008 * s, y: 0.008 * s, width: 0.984 * s, height: 0.984 * s), xRadius: 0.03 * s, yRadius: 0.03 * s)
            stroke(border, mint, 0.016)
        }

        func ribbons() {
            panel(0.1, 0.1, 0.8, 0.8, radius: 0.16)
            let loopA = NSBezierPath(); loopA.appendOval(in: NSRect(x: 0.02 * s, y: 0.04 * s, width: 0.13 * s, height: 0.13 * s)); stroke(loopA, sky, 0.018)
            let tailA = NSBezierPath(); tailA.move(to: p(0.12, 0.05)); tailA.curve(to: p(0.5, 0.03), controlPoint1: p(0.25, 0.0), controlPoint2: p(0.38, 0.08)); tailA.curve(to: p(0.72, 0.02), controlPoint1: p(0.6, 0.0), controlPoint2: p(0.66, 0.0)); stroke(tailA, sky, 0.018)
            let loopB = NSBezierPath(); loopB.appendOval(in: NSRect(x: 0.66 * s, y: 0.86 * s, width: 0.12 * s, height: 0.12 * s)); stroke(loopB, sky, 0.016)
            let tailB = NSBezierPath(); tailB.move(to: p(0.66, 0.96)); tailB.curve(to: p(0.3, 0.97), controlPoint1: p(0.56, 0.93), controlPoint2: p(0.4, 1.0)); stroke(tailB, sky, 0.016)
            // corner shapes
            let navyShape = NSBezierPath(); navyShape.move(to: p(0, 1)); navyShape.line(to: p(0, 0.83))
            navyShape.curve(to: p(0.17, 1), controlPoint1: p(0.08, 0.86), controlPoint2: p(0.12, 0.95)); navyShape.close(); fill(navyShape, navy)
            for (x, y, c) in [(0.05, 0.95, mint), (0.09, 0.92, yellow), (0.035, 0.91, coral)] { rect(CGFloat(x) - 0.02, CGFloat(y) - 0.02, 0.04, 0.04, radius: 0.012, c) }
            let coralShape = NSBezierPath(); coralShape.move(to: p(1, 0)); coralShape.line(to: p(1, 0.2))
            coralShape.curve(to: p(0.82, 0), controlPoint1: p(0.95, 0.14), controlPoint2: p(0.9, 0.05)); coralShape.close(); fill(coralShape, coral)
            rect(0.93, 0.03, 0.05, 0.05, radius: 0.014, navy); rect(0.88, 0.02, 0.04, 0.04, radius: 0.012, mint); rect(0.955, 0.1, 0.03, 0.03, radius: 0.01, yellow)
            // paper plane and boat
            let plane = NSBezierPath(); plane.move(to: p(0.91, 0.84)); plane.line(to: p(0.98, 0.86)); plane.line(to: p(0.925, 0.91)); plane.close(); fill(plane, coral)
            let planeFold = NSBezierPath(); planeFold.move(to: p(0.91, 0.84)); planeFold.line(to: p(0.98, 0.86)); planeFold.line(to: p(0.93, 0.865)); planeFold.close(); fill(planeFold, coralSoft)
            let boat = NSBezierPath(); boat.move(to: p(0.04, 0.24)); boat.line(to: p(0.14, 0.24)); boat.line(to: p(0.12, 0.2)); boat.line(to: p(0.06, 0.2)); boat.close(); fill(boat, yellow)
            let sail = NSBezierPath(); sail.move(to: p(0.09, 0.245)); sail.line(to: p(0.09, 0.3)); sail.line(to: p(0.135, 0.245)); sail.close(); fill(sail, sky)
            circle(0.93, 0.66, 0.026, yellow); circle(0.06, 0.55, 0.012, coral); circle(0.05, 0.75, 0.01, navy); circle(0.95, 0.4, 0.012, coral)
            star(0.04, 0.42, 0.02, yellow); star(0.94, 0.52, 0.016, yellow)
            watermarkOm()
        }
    }
}
