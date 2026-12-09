// EzMeWishImagePromptArt.swift
// The drawing side of "Image Prompt Writer": a small 3D figure that can turn 360 degrees and be filmed
// from any angle, a turntable for an uploaded product, the product line-art maker and the GIF writer.
// Everything is drawn locally with SwiftUI Canvas and Core Image. Nothing is uploaded.
import SwiftUI
import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

// MARK: - 3D basics

struct V3 {
    var x: Double
    var y: Double
    var z: Double
    init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    static func + (a: V3, b: V3) -> V3 { V3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: V3, b: V3) -> V3 { V3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: V3, k: Double) -> V3 { V3(a.x * k, a.y * k, a.z * k) }
    var normalized: V3 {
        let n = (x * x + y * y + z * z).squareRoot()
        return n < 0.000001 ? V3(0, 1, 0) : V3(x / n, y / n, z / n)
    }
}

struct IPProjected {
    var pt: CGPoint
    /// Depth toward the camera, in metres (bigger = closer).
    var z: Double
    /// Pixels per metre at this spot.
    var scale: Double
}

struct IPCamera {
    var yaw: Double
    var pitch: Double
    var roll: Double
    var dist: Double
    var unit: Double
    var center: CGPoint
    var focusY: Double

    func project(_ p: V3) -> IPProjected {
        let x = p.x
        let y = p.y - focusY
        let z = p.z
        let x1 = x * cos(yaw) + z * sin(yaw)
        let z1 = -x * sin(yaw) + z * cos(yaw)
        let y2 = y * cos(pitch) - z1 * sin(pitch)
        let z2 = y * sin(pitch) + z1 * cos(pitch)
        let d = max(0.3, dist - z2)
        let k = dist / d
        let sx = x1 * unit * k
        let sy = y2 * unit * k
        let rx = sx * cos(roll) - sy * sin(roll)
        let ry = sx * sin(roll) + sy * cos(roll)
        return IPProjected(pt: CGPoint(x: center.x + rx, y: center.y - ry), z: z2, scale: unit * k)
    }
}

// MARK: - Poses

/// Angles in degrees. "l" is the figure's side at negative x, "r" at positive x.
struct IPPose {
    var bend = 0.0
    var lean = 0.0
    var lift = 0.0
    var spread = 0.0
    var headTilt = 0.0
    var lThigh = 0.0
    var rThigh = 0.0
    var lKnee = 0.0
    var rKnee = 0.0
    var lArm = 0.0
    var rArm = 0.0
    var lOut = 0.0
    var rOut = 0.0
    var lElbow = 0.0
    var rElbow = 0.0
    var lWave = 0.0
    var rWave = 0.0

    static var keys: [WritableKeyPath<IPPose, Double>] {
        [\.bend, \.lean, \.lift, \.spread, \.headTilt, \.lThigh, \.rThigh, \.lKnee, \.rKnee,
         \.lArm, \.rArm, \.lOut, \.rOut, \.lElbow, \.rElbow, \.lWave, \.rWave]
    }

    static func mix(_ a: IPPose, _ b: IPPose, _ t: Double) -> IPPose {
        var r = a
        for k in keys { r[keyPath: k] = a[keyPath: k] + (b[keyPath: k] - a[keyPath: k]) * t }
        return r
    }

    /// The two ends of each move; the animation goes back and forth between them.
    static func pair(_ action: IPAction) -> (IPPose, IPPose) {
        var a = IPPose()
        var b = IPPose()
        switch action {
        case .bendDown:
            a.lArm = 4; a.rArm = 4
            b.bend = 92; b.lThigh = 28; b.rThigh = 28; b.lKnee = 50; b.rKnee = 50; b.headTilt = -48
            b.lArm = 8; b.rArm = 22; b.rElbow = 8
        case .wave:
            a.lOut = 8; a.rOut = 105; a.rWave = 60
            b.lOut = 8; b.rOut = 105; b.rWave = 18
        case .walk:
            a.bend = 3; a.lThigh = 28; a.rThigh = -22; a.lKnee = 6; a.rKnee = 32; a.lArm = -26; a.rArm = 26; a.lElbow = 14; a.rElbow = 20
            b.bend = 3; b.lThigh = -22; b.rThigh = 28; b.lKnee = 32; b.rKnee = 6; b.lArm = 26; b.rArm = -26; b.lElbow = 20; b.rElbow = 14
        case .jump:
            a.bend = 28; a.lThigh = 42; a.rThigh = 42; a.lKnee = 82; a.rKnee = 82; a.lArm = -45; a.rArm = -45
            b.lThigh = 8; b.rThigh = 14; b.lKnee = 24; b.rKnee = 30; b.lOut = 150; b.rOut = 150; b.lift = 0.38; b.headTilt = -8
        case .stretch:
            a.lArm = 3; a.rArm = 3
            b.lOut = 168; b.rOut = 168; b.bend = -8; b.headTilt = -14
        case .crouch:
            a.lArm = 3; a.rArm = 3
            b.bend = 38; b.lThigh = 96; b.rThigh = 96; b.lKnee = 125; b.rKnee = 125; b.lArm = 58; b.rArm = 58; b.lElbow = 22; b.rElbow = 22; b.headTilt = -30
        case .dance:
            a.lean = 10; a.lOut = 142; a.rOut = 38; a.lWave = 12; a.rWave = -20; a.lThigh = 18; a.lKnee = 16; a.rKnee = 4; a.rThigh = -6; a.headTilt = 6
            b.lean = -10; b.rOut = 142; b.lOut = 38; b.rWave = 12; b.lWave = -20; b.rThigh = 18; b.rKnee = 16; b.lKnee = 4; b.lThigh = -6; b.headTilt = -6
        case .reach:
            a.lArm = 4; a.rArm = 4
            b.rArm = 150; b.lArm = 12; b.bend = -6; b.headTilt = -20; b.lift = 0.03
        case .sideBend:
            a.lOut = 172; a.rOut = 172
            b.lean = 28; b.lOut = 208; b.rOut = 152; b.headTilt = 0
        case .hero:
            a.lOut = 8; a.rOut = 8
            b.lOut = 36; b.rOut = 36; b.lWave = -32; b.rWave = -32; b.spread = 11; b.bend = -6; b.headTilt = -8
        }
        return (a, b)
    }
}

// MARK: - The figure

struct IPRig {
    var j: [String: V3]
    var forward: V3
    var up: V3
    var torsoDir: V3
    var torsoFwd: V3
    var right: V3

    static func build(_ p: IPPose, who: IPWho, settings st: IPSettings) -> IPRig {
        let k = who.scale * st.height
        func rad(_ d: Double) -> Double { d * Double.pi / 180 }
        let thigh = 0.46 * k
        let shin = 0.46 * k
        let torso = 0.56 * k
        let upper = 0.30 * k
        let fore = 0.28 * k
        let hipHalf = 0.095 * k
        let shHalf = 0.19 * k * st.shoulders
        let hip = V3(0, 1.0 * k, 0)
        var j: [String: V3] = ["hip": hip]

        let legs: [(String, Double, Double, Double)] = [("L", -1.0, p.lThigh, p.lKnee), ("R", 1.0, p.rThigh, p.rKnee)]
        for leg in legs {
            let s = leg.1
            let a = rad(leg.2)
            let b = rad(p.spread)
            let c = a - rad(leg.3)
            let hj = V3(hip.x + s * hipHalf, hip.y, hip.z)
            let kn = hj + V3(s * sin(b), -cos(a) * cos(b), sin(a) * cos(b)) * thigh
            let an = kn + V3(s * sin(b), -cos(c) * cos(b), sin(c) * cos(b)) * shin
            j["hj" + leg.0] = hj
            j["kn" + leg.0] = kn
            j["an" + leg.0] = an
            j["to" + leg.0] = an + V3(0, 0, 0.13 * k * st.footLength)
        }

        let bend = rad(p.bend)
        let lean = rad(p.lean)
        let td = V3(sin(lean), cos(bend) * cos(lean), sin(bend)).normalized
        let chest = hip + td * torso
        j["chest"] = chest
        let line = V3(cos(lean), -sin(lean), 0)
        j["shL"] = chest - line * shHalf
        j["shR"] = chest + line * shHalf

        let hb = bend + rad(p.headTilt)
        let hd = V3(0.3 * sin(lean), cos(hb), sin(hb)).normalized
        j["neck"] = chest + hd * (0.07 * k)
        j["head"] = chest + hd * (0.20 * k)
        let turn = rad(st.headTurn)
        let fwd0 = V3(0, -sin(hb), cos(hb))
        let right0 = V3(1, 0, 0)
        let forward = fwd0 * cos(turn) + right0 * sin(turn)
        let rightVec = right0 * cos(turn) - fwd0 * sin(turn)
        let torsoFwd = V3(0, -sin(bend), cos(bend))

        let arms: [(String, Double, Double, Double, Double, Double)] = [
            ("L", -1.0, p.lArm, p.lOut, p.lElbow, p.lWave),
            ("R", 1.0, p.rArm, p.rOut, p.rElbow, p.rWave)
        ]
        for arm in arms {
            let s = arm.1
            let sh = j["sh" + arm.0] ?? chest
            let a1 = rad(arm.2)
            let b1 = rad(arm.3)
            let el = sh + V3(s * sin(b1), -cos(a1) * cos(b1), sin(a1) * cos(b1)) * upper
            let a2 = rad(arm.2 + arm.4)
            let b2 = rad(arm.3 + arm.5)
            let ha = el + V3(s * sin(b2), -cos(a2) * cos(b2), sin(a2) * cos(b2)) * fore
            j["el" + arm.0] = el
            j["ha" + arm.0] = ha
        }

        // Stand on the ground: feet at ground height, centred between the feet.
        let anL = j["anL"] ?? hip
        let anR = j["anR"] ?? hip
        let dy = 0.05 * k - min(anL.y, anR.y) + p.lift
        let cx = (anL.x + anR.x) / 2
        let cz = (anL.z + anR.z) / 2
        for key in Array(j.keys) {
            if let v = j[key] { j[key] = v + V3(-cx, dy, -cz) }
        }
        return IPRig(j: j, forward: forward, up: hd, torsoDir: td, torsoFwd: torsoFwd, right: rightVec)
    }
}

// MARK: - A frame to draw

struct IPFrame {
    var s: IPSettings
    var mode: IPMode
    var phase: Double
    var yawOffset: Double
    var product: NSImage? = nil
    var productLines: NSImage? = nil
    var productFill: NSImage? = nil
    var selected: IPBodyPart? = nil

    /// A frame of a loop with `count` frames (for the scene thumbnails and the GIF).
    static func loop(_ s: IPSettings, mode: IPMode, index: Int, count: Int,
                     product: NSImage? = nil, lines: NSImage? = nil, fill: NSImage? = nil) -> IPFrame {
        let u = Double(index) / Double(max(1, count))
        return IPFrame(s: s, mode: mode, phase: 0.5 - 0.5 * cos(2 * Double.pi * u),
                       yawOffset: s.spin ? 360 * u : 0, product: product, productLines: lines, productFill: fill)
    }

    static func scene(_ scene: IPScene, time t: Double) -> IPFrame {
        let phase = 0.5 - 0.5 * cos(2 * Double.pi * t / 2.6)
        let off = scene.settings.spin ? 360 * (t / 6.0).truncatingRemainder(dividingBy: 1) : 0
        return IPFrame(s: scene.settings, mode: .person, phase: phase, yawOffset: off)
    }
}

// MARK: - Drawing

enum IPDrawer {
    private struct IPItem {
        enum Kind {
            case limb(CGPoint, CGPoint, CGFloat)
            case disc(CGPoint, CGFloat)
            case poly([CGPoint])
            case dot(CGPoint, CGFloat)
            case stroke([CGPoint], CGFloat)
        }
        var z: Double
        var kind: Kind
        var fill: Color
        var ink: Color
        var outline: CGFloat
        var part: IPBodyPart? = nil
    }

    static func draw(_ ctx: inout GraphicsContext, size: CGSize, frame f: IPFrame) {
        let s = f.s
        let line = s.style == .lineArt
        let horizon = size.height * CGFloat(min(1.1, max(-0.1, 0.52 - s.pitch / 90 * 0.5)))
        background(&ctx, size: size, kind: s.background, line: line, horizon: horizon)
        if f.mode == .person {
            drawPerson(&ctx, size: size, f: f, line: line)
        } else {
            drawProduct(&ctx, size: size, f: f, line: line)
        }
    }

    private static func camera(_ f: IPFrame, size: CGSize, fit: Double, focus: Double) -> IPCamera {
        let s = f.s
        let dist: Double
        switch s.lens {
        case ..<30: dist = 2.6
        case ..<45: dist = 3.6
        case ..<70: dist = 5.0
        default: dist = 8.5
        }
        let unit = Double(min(size.width, size.height)) * 0.80 / fit * s.shot.zoom
        return IPCamera(yaw: (s.yaw + f.yawOffset) * Double.pi / 180, pitch: s.pitch * Double.pi / 180,
                        roll: s.roll * Double.pi / 180, dist: dist, unit: unit,
                        center: CGPoint(x: size.width / 2, y: size.height * 0.52), focusY: focus)
    }

    private static func paint(_ ctx: inout GraphicsContext, _ shapes: [IPItem], selected: IPBodyPart? = nil) {
        let sorted = shapes.sorted(by: { $0.z < $1.z })
        if let sel = selected {
            let halo = Butter.coral.opacity(0.8)
            for sh in sorted where sh.part == sel || (sel == .stomach && sh.part == .torso) {
                switch sh.kind {
                case .limb(let a, let b, let w):
                    var p = Path()
                    p.move(to: a)
                    p.addLine(to: b)
                    ctx.stroke(p, with: .color(halo), style: StrokeStyle(lineWidth: w + 2 * sh.outline + 12, lineCap: .round, lineJoin: .round))
                case .disc(let c, let r):
                    let rr = r + sh.outline + 6
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr)), with: .color(halo))
                case .poly(let pts):
                    var p = Path()
                    p.addLines(pts)
                    p.closeSubpath()
                    ctx.stroke(p, with: .color(halo), style: StrokeStyle(lineWidth: 12, lineJoin: .round))
                default:
                    break
                }
            }
        }
        for sh in sorted {
            switch sh.kind {
            case .limb(let a, let b, let w):
                var p = Path()
                p.move(to: a)
                p.addLine(to: b)
                ctx.stroke(p, with: .color(sh.ink), style: StrokeStyle(lineWidth: w + 2 * sh.outline, lineCap: .round, lineJoin: .round))
                ctx.stroke(p, with: .color(sh.fill), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            case .disc(let c, let r):
                let outer = Path(ellipseIn: CGRect(x: c.x - r - sh.outline, y: c.y - r - sh.outline, width: 2 * (r + sh.outline), height: 2 * (r + sh.outline)))
                let inner = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                ctx.fill(outer, with: .color(sh.ink))
                ctx.fill(inner, with: .color(sh.fill))
            case .poly(let pts):
                var p = Path()
                p.addLines(pts)
                p.closeSubpath()
                ctx.fill(p, with: .color(sh.fill))
                ctx.stroke(p, with: .color(sh.ink), style: StrokeStyle(lineWidth: sh.outline * 1.4, lineJoin: .round))
            case .dot(let c, let r):
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(sh.ink))
            case .stroke(let pts, let w):
                var p = Path()
                p.addLines(pts)
                ctx.stroke(p, with: .color(sh.ink), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private static func hull(_ input: [CGPoint]) -> [CGPoint] {
        let pts = input.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        if pts.count < 3 { return pts }
        func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var lower: [CGPoint] = []
        for p in pts {
            while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }
            lower.append(p)
        }
        var upper: [CGPoint] = []
        for p in pts.reversed() {
            while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }
            upper.append(p)
        }
        lower.removeLast()
        upper.removeLast()
        return lower + upper
    }

    // MARK: person

    private struct IPBuild {
        var items: [IPItem]
        var cam: IPCamera
        var ink: Color
        var k: Double
    }

    private static func segmentDistance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        if len2 < 0.0001 { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    private static func touches(_ it: IPItem, _ p: CGPoint) -> Bool {
        switch it.kind {
        case .limb(let a, let b, let w):
            return segmentDistance(p, a, b) <= w / 2 + it.outline + 4
        case .disc(let c, let r):
            return hypot(p.x - c.x, p.y - c.y) <= r + it.outline + 4
        case .poly(let pts):
            var path = Path()
            path.addLines(pts)
            path.closeSubpath()
            return path.contains(p)
        case .dot(let c, let r):
            return hypot(p.x - c.x, p.y - c.y) <= r + 8
        case .stroke(let pts, _):
            if pts.count < 2 { return false }
            for i in 0..<(pts.count - 1) where segmentDistance(p, pts[i], pts[i + 1]) <= 8 { return true }
            return false
        }
    }

    /// Which body part is under a touch? The nearest drawn part wins.
    static func hit(_ f: IPFrame, size: CGSize, at p: CGPoint) -> IPBodyPart? {
        guard f.mode == .person else { return nil }
        let built = personItems(f, size: size, line: f.s.style == .lineArt)
        for it in built.items.sorted(by: { $0.z > $1.z }) {
            guard let part = it.part, touches(it, p) else { continue }
            if part == .torso, case .limb(let a, let b, _) = it.kind {
                // The lower part of the trunk is the stomach, the upper part the chest and back.
                let dx = b.x - a.x
                let dy = b.y - a.y
                let len2 = max(0.0001, dx * dx + dy * dy)
                let t = ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2
                return t < 0.55 ? .stomach : .torso
            }
            return part
        }
        return nil
    }

    private static func personItems(_ f: IPFrame, size: CGSize, line: Bool) -> IPBuild {
        let s = f.s
        let who = s.who
        let k = who.scale * s.height
        let bw = s.build
        let pose = IPPose.effective(s, phase: f.phase)
        let rig = IPRig.build(pose, who: who, settings: s)
        let cam = camera(f, size: size, fit: 2.15, focus: s.shot.focus * k)
        let pal = IPPalette.all[s.palette % IPPalette.all.count]

        var P: [String: IPProjected] = [:]
        for (name, v) in rig.j { P[name] = cam.project(v) }
        func pr(_ n: String) -> IPProjected { P[n] ?? IPProjected(pt: .zero, z: 0, scale: 1) }

        let ink: Color = line ? Color(wishHex: "#1B1B1B") : Color(wishHex: "#3A2A22")
        let o: CGFloat = line ? 2.6 : 2.0
        func col(_ hex: String) -> Color { line ? Color.white : Color(wishHex: hex) }
        let skin = col(IPColors.skin[s.skin % IPColors.skin.count].hex)
        let hairColor = col(IPColors.hair[s.hairColor % IPColors.hair.count].hex)
        let topColor = col(pal.top)
        let skirtColor = col(pal.skirt)
        let shoeColor = col(pal.shoes)
        let trouserColor = col(pal.skirt)
        let bottom = IPBodyWords.effectiveBottom(s)

        var shapes: [IPItem] = []
        var order = 0.0
        func add(_ z: Double, _ kind: IPItem.Kind, _ fill: Color, _ part: IPBodyPart) {
            order += 0.000001
            shapes.append(IPItem(z: z + order, kind: kind, fill: fill, ink: ink, outline: o, part: part))
        }
        func limb(_ a: String, _ b: String, _ meters: Double, _ fill: Color, _ part: IPBodyPart, bias: Double = 0) {
            let pa = pr(a)
            let pb = pr(b)
            let w = CGFloat(max(2, meters * k * bw * (pa.scale + pb.scale) / 2))
            add((pa.z + pb.z) / 2 + bias, .limb(pa.pt, pb.pt, w), fill, part)
        }

        // Legs: the person's right leg is at negative x ("L" keys)
        let thighWide = bottom == .trousers || bottom == .shorts
        for side in ["L", "R"] {
            let part: IPBodyPart = side == "L" ? .legRight : .legLeft
            limb("hj" + side, "kn" + side, thighWide ? 0.15 : 0.12, thighWide ? trouserColor : skin, part)
            limb("kn" + side, "an" + side, bottom == .trousers ? 0.12 : 0.085, bottom == .trousers ? trouserColor : skin, part)
            limb("an" + side, "to" + side, 0.07, shoeColor, .feet)
        }

        // Skirt
        if bottom == .skirt {
            let hip = rig.j["hip"] ?? V3(0, 1, 0)
            let waist = hip + rig.torsoDir * (0.03 * k)
            let kneeZ = ((rig.j["knL"]?.z ?? 0) + (rig.j["knR"]?.z ?? 0)) / 2
            let hem = V3(hip.x, hip.y - 0.32 * k * s.skirtLength, hip.z + (kneeZ - hip.z) * 0.35)
            let rw = 0.12 * k * bw
            let rh = (who == .child ? 0.20 : 0.24) * k * s.skirtFlare * bw
            var pts: [CGPoint] = []
            for i in 0..<10 {
                let a = 2 * Double.pi * Double(i) / 10
                pts.append(cam.project(waist + V3(cos(a) * rw, 0, sin(a) * rw)).pt)
                pts.append(cam.project(hem + V3(cos(a) * rh, 0, sin(a) * rh)).pt)
            }
            add(pr("hip").z + 0.08, .poly(hull(pts)), skirtColor, .outfit)
        }

        // Torso, stomach and neck
        let trunkWidth = (who == .man ? 0.27 : 0.22) * (1 + 0.3 * s.belly)
        limb("hip", "chest", trunkWidth, topColor, .torso)
        limb("neck", "chest", 0.06, skin, .head, bias: -0.01)
        if s.belly > 0.05, let hipV = rig.j["hip"], let chestV = rig.j["chest"] {
            let center = hipV + (chestV - hipV) * 0.32 + rig.torsoFwd * (0.045 * k * s.belly)
            let c = cam.project(center)
            let r = CGFloat(0.115 * k * bw * (1 + 0.55 * s.belly) * c.scale)
            add(c.z + 0.02, .disc(c.pt, r), topColor, .stomach)
        }

        // Arms: sleeves on the upper arm, skin below. The person's right arm is at negative x.
        for side in ["L", "R"] {
            let part: IPBodyPart = side == "L" ? .armRight : .armLeft
            limb("sh" + side, "el" + side, 0.075, topColor, part)
            limb("el" + side, "ha" + side, 0.06, skin, part)
            let hand = pr("ha" + side)
            add(hand.z + 0.001, .disc(hand.pt, CGFloat(max(2, 0.04 * k * s.handSize * hand.scale))), skin, .hands)
        }

        // Head
        let head3 = rig.j["head"] ?? V3(0, 1.6, 0)
        let hp = cam.project(head3)
        let headR = CGFloat(max(4, 0.105 * k * hp.scale))
        add(hp.z, .disc(hp.pt, headR), skin, .head)
        let facing = cam.project(head3 + rig.forward * 0.1).z - hp.z

        // Hair
        var style = s.hairStyle
        if style == .auto { style = who == .woman ? .ponytail : (who == .child ? .pigtails : .short) }
        let len = s.hairLength
        if style != .bald {
            let hairCenter = cam.project(head3 - rig.forward * (0.03 * k) + rig.up * (0.02 * k))
            var capScale: CGFloat = who == .man ? 1.06 : 1.13
            if style == .puff { capScale = 1.5 }
            let capZ = facing >= 0 ? hp.z - 0.03 : hp.z + 0.06
            add(capZ, .disc(hairCenter.pt, headR * capScale), hairColor, .hair)
            switch style {
            case .ponytail, .braid:
                let base = head3 - rig.forward * (0.085 * k) + rig.up * (0.03 * k)
                var points: [V3] = [base]
                let steps = style == .braid ? 4 : 2
                for i in 1...steps {
                    let drop = (style == .braid ? 0.075 : 0.125) * k * len
                    let wiggle = style == .braid ? (i % 2 == 0 ? 0.012 : -0.012) * k : 0.0
                    points.append(points[i - 1] + V3(wiggle, -drop, 0) - rig.forward * (0.012 * k))
                }
                for i in 0..<steps {
                    let a = cam.project(points[i])
                    let b = cam.project(points[i + 1])
                    let w = CGFloat((style == .braid ? 0.05 : 0.055 - 0.015 * Double(i)) * k * a.scale)
                    add((a.z + b.z) / 2, .limb(a.pt, b.pt, w), hairColor, .hair)
                }
            case .pigtails:
                for sgn in [-1.0, 1.0] {
                    let base = head3 + rig.right * (sgn * 0.10 * k) - rig.up * (0.01 * k)
                    let tip = base + rig.right * (sgn * 0.05 * k) + V3(0, -0.12 * k * len, 0)
                    let a = cam.project(base)
                    let b = cam.project(tip)
                    add((a.z + b.z) / 2, .limb(a.pt, b.pt, CGFloat(0.045 * k * a.scale)), hairColor, .hair)
                }
            case .bun:
                let c = cam.project(head3 + rig.up * (0.125 * k) - rig.forward * (0.02 * k))
                add(hp.z + 0.02, .disc(c.pt, headR * 0.5), hairColor, .hair)
            case .bob:
                for sgn in [-1.0, 1.0] {
                    let base = head3 + rig.right * (sgn * 0.095 * k) - rig.up * (0.02 * k)
                    let tip = base + V3(0, -0.11 * k * len, 0)
                    let a = cam.project(base)
                    let b = cam.project(tip)
                    add(facing >= 0 ? hp.z - 0.02 : hp.z + 0.05, .limb(a.pt, b.pt, CGFloat(0.06 * k * a.scale)), hairColor, .hair)
                }
            case .long:
                let base = head3 - rig.forward * (0.06 * k) + rig.up * (0.02 * k)
                let tip = base + V3(0, -0.38 * k * len, 0) - rig.forward * (0.02 * k)
                let a = cam.project(base)
                let b = cam.project(tip)
                add((a.z + b.z) / 2, .limb(a.pt, b.pt, CGFloat(0.19 * k * a.scale)), hairColor, .hair)
            default:
                break
            }
        }

        // Face: only the parts that turn toward the camera show.
        let eyeBig: Double = s.expression == .surprised ? 1.5 : 1.0
        let eyeScale = CGFloat(max(1.6, 0.013 * k * eyeBig * hp.scale))
        for sgn in [-1.0, 1.0] {
            let e = cam.project(head3 + rig.forward * (0.095 * k) + rig.right * (sgn * 0.04 * k) + rig.up * (0.012 * k))
            if e.z > hp.z + 0.004 { add(hp.z + 0.5, .dot(e.pt, eyeScale), ink, .face) }
        }
        var endsY = -0.042
        var midY = -0.056
        switch s.expression {
        case .smile: break
        case .neutral: endsY = -0.05; midY = -0.05
        case .sad: endsY = -0.058; midY = -0.044
        case .surprised: endsY = -0.05; midY = -0.05
        }
        let m0 = cam.project(head3 + rig.forward * (0.093 * k) + rig.right * (-0.032 * k) + rig.up * (endsY * k))
        let m1 = cam.project(head3 + rig.forward * (0.096 * k) + rig.up * (midY * k))
        let m2 = cam.project(head3 + rig.forward * (0.093 * k) + rig.right * (0.032 * k) + rig.up * (endsY * k))
        if m1.z > hp.z + 0.004 {
            if s.expression == .surprised {
                add(hp.z + 0.5, .dot(m1.pt, CGFloat(max(2, 0.017 * k * hp.scale))), ink, .face)
            } else {
                add(hp.z + 0.5, .stroke([m0.pt, m1.pt, m2.pt], 1.8), ink, .face)
            }
        }
        return IPBuild(items: shapes, cam: cam, ink: ink, k: k)
    }

    private static func drawPerson(_ ctx: inout GraphicsContext, size: CGSize, f: IPFrame, line: Bool) {
        let built = personItems(f, size: size, line: line)
        let cam = built.cam

        // Ground: a soft shadow and a turntable ring.
        var ring: [CGPoint] = []
        for i in 0..<48 {
            let a = 2 * Double.pi * Double(i) / 48
            ring.append(cam.project(V3(cos(a) * 0.55 * built.k, 0, sin(a) * 0.55 * built.k)).pt)
        }
        var ringPath = Path()
        ringPath.addLines(ring)
        ringPath.closeSubpath()
        ctx.fill(ringPath, with: .color(Color.black.opacity(line ? 0.04 : 0.10)))
        ctx.stroke(ringPath, with: .color(built.ink.opacity(0.35)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))

        paint(&ctx, built.items, selected: f.selected)
    }

    // MARK: product

    static func productSize(_ image: NSImage?) -> (w: Double, h: Double) {
        guard let image, image.size.width > 1, image.size.height > 1 else { return (0.8, 0.5) }
        let a = Double(image.size.width / image.size.height)
        return a >= 1 ? (1.2, 1.2 / a) : (1.2 * a, 1.2)
    }

    private static func box(_ mn: V3, _ mx: V3) -> [[V3]] {
        let c = [V3(mn.x, mn.y, mn.z), V3(mx.x, mn.y, mn.z), V3(mx.x, mx.y, mn.z), V3(mn.x, mx.y, mn.z),
                 V3(mn.x, mn.y, mx.z), V3(mx.x, mn.y, mx.z), V3(mx.x, mx.y, mx.z), V3(mn.x, mx.y, mx.z)]
        return [[c[0], c[1], c[2], c[3]], [c[4], c[5], c[6], c[7]], [c[0], c[1], c[5], c[4]],
                [c[3], c[2], c[6], c[7]], [c[0], c[3], c[7], c[4]], [c[1], c[2], c[6], c[5]]]
    }

    private static func drawProduct(_ ctx: inout GraphicsContext, size: CGSize, f: IPFrame, line: Bool) {
        let s = f.s
        let size3 = productSize(f.product)
        let cam = camera(f, size: size, fit: 1.3, focus: s.shot.focus * 0.55 + size3.h * 0.25)
        let ink: Color = line ? Color(wishHex: "#1B1B1B") : Color(wishHex: "#3A2A22")
        let pal = IPPalette.all[s.palette % IPPalette.all.count]

        // Turntable ring and shadow
        var ring: [CGPoint] = []
        for i in 0..<48 {
            let a = 2 * Double.pi * Double(i) / 48
            ring.append(cam.project(V3(cos(a) * 0.8, 0, sin(a) * 0.8)).pt)
        }
        var ringPath = Path()
        ringPath.addLines(ring)
        ringPath.closeSubpath()
        ctx.fill(ringPath, with: .color(Color.black.opacity(line ? 0.04 : 0.10)))
        ctx.stroke(ringPath, with: .color(ink.opacity(0.35)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))

        guard let original = f.product else {
            drawSampleBox(&ctx, cam: cam, ink: ink, line: line, base: pal.top)
            return
        }

        // The picture is a flat card that turns; a few copies behind it give it some body.
        let w = size3.w
        let h = size3.h
        let imgW = max(1, original.size.width)
        let imgH = max(1, original.size.height)
        let offsets: [Double] = [-0.10, -0.05, 0, 0.05, 0.10]
        let layers = offsets.sorted { cam.project(V3(0, h / 2, $0)).z < cam.project(V3(0, h / 2, $1)).z }
        for (index, dz) in layers.enumerated() {
            let tl = cam.project(V3(-w / 2, h, dz)).pt
            let tr = cam.project(V3(w / 2, h, dz)).pt
            let bl = cam.project(V3(-w / 2, 0, dz)).pt
            let t = CGAffineTransform(a: (tr.x - tl.x) / imgW, b: (tr.y - tl.y) / imgW,
                                      c: (bl.x - tl.x) / imgH, d: (bl.y - tl.y) / imgH, tx: tl.x, ty: tl.y)
            let det = t.a * t.d - t.b * t.c
            let nearest = index == layers.count - 1
            let farthest = index == 0
            var layer = ctx
            layer.concatenate(t)
            let rect = CGRect(x: 0, y: 0, width: imgW, height: imgH)
            if line, f.productLines != nil {
                if farthest, let fill = f.productFill {
                    layer.opacity = 0.92
                    layer.draw(layer.resolve(Image(nsImage: fill)), in: rect)
                }
                if let lines = f.productLines {
                    layer.opacity = nearest ? (det < 0 ? 0.6 : 1.0) : 0.22
                    layer.draw(layer.resolve(Image(nsImage: lines)), in: rect)
                }
            } else {
                layer.opacity = nearest ? (det < 0 ? 0.6 : 1.0) : 0.35
                layer.draw(layer.resolve(Image(nsImage: original)), in: rect)
            }
        }
    }

    private static func drawSampleBox(_ ctx: inout GraphicsContext, cam: IPCamera, ink: Color, line: Bool, base: String) {
        // A sample gift box so there is something to play with before a product is uploaded.
        struct Face { var z: Double; var pts: [CGPoint]; var color: Color; var shade: Double }
        var faces: [Face] = []
        let shades: [Double] = [0.72, 1.0, 0.82, 1.0, 0.9, 0.76]
        let parts: [(V3, V3, String)] = [
            (V3(-0.42, 0, -0.30), V3(0.42, 0.34, 0.30), base),
            (V3(-0.45, 0.34, -0.33), V3(0.45, 0.46, 0.33), "#F2C230")
        ]
        for (partIndex, part) in parts.enumerated() {
            for (i, face) in box(part.0, part.1).enumerated() {
                let proj = face.map { cam.project($0) }
                let z = proj.map { $0.z }.reduce(0, +) / 4 + Double(partIndex) * 0.0001
                faces.append(Face(z: z, pts: proj.map { $0.pt }, color: line ? Color.white : Color(wishHex: part.2), shade: shades[i]))
            }
        }
        for face in faces.sorted(by: { $0.z < $1.z }) {
            var p = Path()
            p.addLines(face.pts)
            p.closeSubpath()
            ctx.fill(p, with: .color(face.color))
            if !line { ctx.fill(p, with: .color(Color.black.opacity((1 - face.shade) * 0.35))) }
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
        }
    }

    // MARK: backgrounds

    private static func background(_ ctx: inout GraphicsContext, size: CGSize, kind: IPBackground, line: Bool, horizon h: CGFloat) {
        let W = size.width
        let H = size.height
        let full = CGRect(origin: .zero, size: size)
        let softInk = Color(wishHex: "#8A8279")

        func grad(_ top: String, _ bottom: String) -> GraphicsContext.Shading {
            .linearGradient(Gradient(colors: [Color(wishHex: top), Color(wishHex: bottom)]),
                            startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: H))
        }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ hh: CGFloat) -> Path { Path(CGRect(x: x, y: y, width: w, height: hh)) }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ hh: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x, y: y, width: w, height: hh)) }

        var layers: [(Path, GraphicsContext.Shading)] = []
        let sky = grad("#BFE6FF", "#EAF8FF")
        func solid(_ hex: String) -> GraphicsContext.Shading { .color(Color(wishHex: hex)) }

        switch kind {
        case .plain:
            layers.append((Path(full), solid("#FFF4E1")))
        case .studio:
            layers.append((Path(full), grad("#E4E2DF", "#BDBAB6")))
            layers.append((oval(W * 0.1, h - H * 0.05, W * 0.8, H * 0.2), solid("#F3F1EE")))
        case .park:
            layers.append((Path(full), sky))
            layers.append((oval(W * 0.72, H * 0.08, H * 0.14, H * 0.14), solid("#FFD35A")))
            layers.append((oval(-W * 0.1, h - H * 0.08, W * 0.7, H * 0.18), solid("#9BD58C")))
            layers.append((rect(0, h, W, H - h), solid("#7CC47A")))
            layers.append((rect(W * 0.12, h - H * 0.22, W * 0.03, H * 0.22), solid("#8B5A2B")))
            layers.append((oval(W * 0.04, h - H * 0.42, W * 0.2, H * 0.26), solid("#4FA66A")))
        case .beach:
            layers.append((Path(full), sky))
            layers.append((oval(W * 0.7, H * 0.07, H * 0.14, H * 0.14), solid("#FFD35A")))
            layers.append((rect(0, h - H * 0.1, W, H * 0.1), solid("#4FB6D9")))
            layers.append((rect(0, h, W, H - h), solid("#F3D9A0")))
        case .street:
            layers.append((Path(full), sky))
            let colors = ["#E7B9A5", "#A9C4D9", "#EAD9A0", "#C9B5D9", "#B7D6B0"]
            for i in 0..<5 {
                let bw = W * 0.2
                let bh = H * (0.28 + 0.07 * CGFloat((i * 3) % 4))
                layers.append((rect(CGFloat(i) * bw, h - bh, bw, bh), solid(colors[i])))
                for r in 0..<3 {
                    layers.append((rect(CGFloat(i) * bw + bw * 0.2, h - bh + CGFloat(r) * bh * 0.28 + bh * 0.1, bw * 0.22, bh * 0.14), solid("#FFF6D6")))
                    layers.append((rect(CGFloat(i) * bw + bw * 0.58, h - bh + CGFloat(r) * bh * 0.28 + bh * 0.1, bw * 0.22, bh * 0.14), solid("#FFF6D6")))
                }
            }
            layers.append((rect(0, h, W, H - h), solid("#9AA0A6")))
        case .room:
            layers.append((rect(0, 0, W, h), solid("#F3E1CF")))
            layers.append((rect(0, h, W, H - h), solid("#C9A27E")))
            layers.append((rect(W * 0.1, H * 0.12, W * 0.26, H * 0.3), solid("#CFE9FF")))
            layers.append((rect(W * 0.7, H * 0.1, W * 0.22, h - H * 0.1), solid("#8B5A2B")))
            let books = ["#D9604C", "#4C8BD9", "#E0B83E", "#5BAA6B"]
            for i in 0..<4 {
                layers.append((rect(W * 0.72 + CGFloat(i) * W * 0.045, H * 0.14, W * 0.035, H * 0.1), solid(books[i])))
                layers.append((rect(W * 0.72 + CGFloat(i) * W * 0.045, H * 0.28, W * 0.035, H * 0.1), solid(books[(i + 2) % 4])))
            }
        case .sunrise:
            layers.append((Path(full), grad("#FF9E7A", "#FFE2A8")))
            layers.append((oval(W * 0.5 - H * 0.2, h - H * 0.2, H * 0.4, H * 0.4), solid("#FFE08A")))
            layers.append((rect(0, h, W, H - h), solid("#6BA36B")))
        case .city:
            layers.append((Path(full), grad("#3A2A6B", "#E5648A")))
            layers.append((oval(W * 0.68, H * 0.1, H * 0.16, H * 0.16), solid("#FFE9A8")))
            for i in 0..<8 {
                let bw = W / 8
                let bh = H * (0.18 + 0.06 * CGFloat((i * 5) % 5))
                layers.append((rect(CGFloat(i) * bw, h - bh, bw * 0.9, bh), solid("#2B2145")))
                layers.append((rect(CGFloat(i) * bw + bw * 0.2, h - bh + bh * 0.2, bw * 0.15, bh * 0.1), solid("#FFD35A")))
            }
            layers.append((rect(0, h, W, H - h), solid("#241A3C")))
        }

        for layer in layers {
            if line {
                ctx.fill(layer.0, with: .color(Color.white))
                ctx.stroke(layer.0, with: .color(softInk.opacity(0.45)), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
            } else {
                ctx.fill(layer.0, with: layer.1)
            }
        }
    }
}

// MARK: - Canvas views

struct IPCanvas: View {
    let frame: IPFrame
    var body: some View {
        Canvas { context, size in
            IPDrawer.draw(&context, size: size, frame: frame)
        }
    }
}

/// A small animated picture of one scene (the ten ready scenes).
struct IPSceneThumb: View {
    let scene: IPScene
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            IPCanvas(frame: IPFrame.scene(scene, time: t))
        }
    }
}

// MARK: - Product line art

enum IPProductArt {
    struct Art {
        var lines: NSImage
        var fill: NSImage
    }

    /// Everything that does not depend on the detail slider, kept so dragging the slider is quick.
    private struct Prepared {
        var id: ObjectIdentifier
        var keep: NSImage      // held so the id cannot be reused by another picture
        var w: Int
        var h: Int
        var alpha: [UInt8]
        var thin: [Float]      // edge strength, one pixel wide ridges only
        var mag: [Float]       // edge strength everywhere (used to pick the threshold)
        var hasSeeThrough: Bool
    }
    private static var cache: Prepared?

    /// Black lines on a see-through background, plus a white silhouette to sit under them.
    /// The lines are traced like an illustrator would: flat, even strokes, every ridge and pattern kept,
    /// no shading and no speckle.
    static func make(from image: NSImage, detail: Double) -> Art? {
        let id = ObjectIdentifier(image)
        if cache == nil || cache?.id != id {
            cache = prepare(image, id: id)
        }
        guard let p = cache else { return nil }
        let w = p.w, h = p.h, n = w * h

        // Threshold from the strength list: keep the strongest few percent as sure lines
        let share = (6.0 + Swift.min(1.0, Swift.max(0.0, detail)) * 10.0) / 100.0
        var top: Float = 0
        for v in p.mag where v > top { top = v }
        if top <= 0 { return nil }
        let bins = 2048
        var hist = [Int](repeating: 0, count: bins)
        for v in p.mag { hist[min(bins - 1, Int(v / top * Float(bins - 1)))] += 1 }
        var acc = 0
        var cut = bins - 1
        let want = Int(Double(n) * share)
        while cut > 0 && acc < want { acc += hist[cut]; cut -= 1 }
        let hi = Float(cut) / Float(bins - 1) * top
        let lo = hi * 0.3

        // Lines that join a sure line are kept; short stray bits are dropped
        var keep = [Bool](repeating: false, count: n)
        var seen = [Bool](repeating: false, count: n)
        var stack: [Int32] = []
        var members: [Int32] = []
        for start in 0..<n where !seen[start] && p.thin[start] >= lo {
            stack.removeAll(keepingCapacity: true)
            members.removeAll(keepingCapacity: true)
            stack.append(Int32(start)); seen[start] = true
            var strong = false
            while let cur = stack.popLast() {
                let c = Int(cur)
                members.append(cur)
                if p.thin[c] >= hi { strong = true }
                let cx = c % w, cy = c / w
                for dy in -1...1 {
                    let ny = cy + dy
                    if ny < 0 || ny >= h { continue }
                    for dx in -1...1 {
                        let nx = cx + dx
                        if nx < 0 || nx >= w || (dx == 0 && dy == 0) { continue }
                        let q = ny * w + nx
                        if !seen[q] && p.thin[q] >= lo { seen[q] = true; stack.append(Int32(q)) }
                    }
                }
            }
            if strong && members.count >= 18 {
                for m in members { keep[Int(m)] = true }
            }
        }

        // The outline of the product from its see-through edge
        if p.hasSeeThrough {
            for y in 0..<h {
                for x in 0..<w {
                    let i = y * w + x
                    let inside = p.alpha[i] > 127
                    if x + 1 < w && (p.alpha[i + 1] > 127) != inside { keep[i] = true; keep[i + 1] = true }
                    if y + 1 < h && (p.alpha[i + w] > 127) != inside { keep[i] = true; keep[i + w] = true }
                }
            }
        }

        // Make the strokes two pixels wide so they stay clean when the picture is shown smaller
        var lineBytes = [UInt8](repeating: 0, count: n * 4)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                var on = keep[i]
                if !on && x > 0 && keep[i - 1] { on = true }
                if !on && y > 0 && keep[i - w] { on = true }
                if !on && x > 0 && y > 0 && keep[i - w - 1] { on = true }
                if on { lineBytes[i * 4 + 3] = 255 }
            }
        }
        var fillBytes = [UInt8](repeating: 0, count: n * 4)
        for i in 0..<n {
            let a = p.alpha[i]
            fillBytes[i * 4] = a; fillBytes[i * 4 + 1] = a; fillBytes[i * 4 + 2] = a; fillBytes[i * 4 + 3] = a
        }
        guard let linesCG = makeImage(&lineBytes, w, h), let fillCG = makeImage(&fillBytes, w, h) else { return nil }
        let pointSize = NSSize(width: image.size.width, height: image.size.height)
        return Art(lines: NSImage(cgImage: linesCG, size: pointSize), fill: NSImage(cgImage: fillCG, size: pointSize))
    }

    private static func makeImage(_ bytes: inout [UInt8], _ w: Int, _ h: Int) -> CGImage? {
        let space = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        return bytes.withUnsafeMutableBytes { buf -> CGImage? in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space, bitmapInfo: info) else { return nil }
            return ctx.makeImage()
        }
    }

    /// Smooths one plane with a short kernel, one direction then the other. Edges repeat.
    private static func smooth(_ a: [Float], _ w: Int, _ h: Int, _ kernel: [Float]) -> [Float] {
        let r = kernel.count / 2
        var tmp = [Float](repeating: 0, count: a.count)
        for y in 0..<h {
            let row = y * w
            for x in 0..<w {
                var s: Float = 0
                for k in -r...r {
                    let xx = min(w - 1, max(0, x + k))
                    s += a[row + xx] * kernel[k + r]
                }
                tmp[row + x] = s
            }
        }
        var out = [Float](repeating: 0, count: a.count)
        for y in 0..<h {
            for x in 0..<w {
                var s: Float = 0
                for k in -r...r {
                    let yy = min(h - 1, max(0, y + k))
                    s += tmp[yy * w + x] * kernel[k + r]
                }
                out[y * w + x] = s
            }
        }
        return out
    }

    private static func prepare(_ image: NSImage, id: ObjectIdentifier) -> Prepared? {
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let longest = Double(max(source.width, source.height))
        guard longest > 4 else { return nil }
        let target = longest < 900 ? 1000.0 : min(longest, 1400.0)
        let k = target / longest
        let w = max(8, Int((Double(source.width) * k).rounded()))
        let h = max(8, Int((Double(source.height) * k).rounded()))
        let n = w * h

        var raw = [UInt8](repeating: 0, count: n * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        let drawn: Bool = raw.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space, bitmapInfo: info) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }

        // Colour planes on white, and the see-through map
        var planes = [[Float]](repeating: [Float](repeating: 255, count: n), count: 3)
        var alpha = [UInt8](repeating: 0, count: n)
        var seeThrough = false
        for i in 0..<n {
            let a = raw[i * 4 + 3]
            alpha[i] = a
            if a < 250 { seeThrough = true }
            let gap = 255 - Float(a)
            for c in 0..<3 { planes[c][i] = min(255, Float(raw[i * 4 + c]) + gap) }
        }

        // Even out lighting: divide by the brightness of the surroundings so dim ridges show as clearly as bright ones
        let block = 12
        let gw = (w + block - 1) / block, gh = (h + block - 1) / block
        let wide: [Float] = [Float](repeating: 0.2, count: 5)
        let soft: [Float] = [0.25, 0.5, 0.25]
        var smoothed: [[Float]] = []
        for c in 0..<3 {
            var grid = [Float](repeating: 0, count: gw * gh)
            var count = [Float](repeating: 0, count: gw * gh)
            for y in 0..<h {
                for x in 0..<w {
                    let g = (y / block) * gw + (x / block)
                    grid[g] += planes[c][y * w + x]; count[g] += 1
                }
            }
            for g in 0..<(gw * gh) { grid[g] /= max(1, count[g]) }
            for _ in 0..<3 { grid = smooth(grid, gw, gh, wide) }
            var plane = planes[c]
            for y in 0..<h {
                let fy = min(Float(gh - 1), max(0, (Float(y) + 0.5) / Float(block) - 0.5))
                let y0 = Int(fy), y1 = min(gh - 1, y0 + 1), ty = fy - Float(y0)
                for x in 0..<w {
                    let fx = min(Float(gw - 1), max(0, (Float(x) + 0.5) / Float(block) - 0.5))
                    let x0 = Int(fx), x1 = min(gw - 1, x0 + 1), tx = fx - Float(x0)
                    let top = grid[y0 * gw + x0] * (1 - tx) + grid[y0 * gw + x1] * tx
                    let bottom = grid[y1 * gw + x0] * (1 - tx) + grid[y1 * gw + x1] * tx
                    let local = top * (1 - ty) + bottom * ty
                    plane[y * w + x] = plane[y * w + x] / (local * 0.5 + 40) * 100
                }
            }
            var s = smooth(plane, w, h, soft)
            s = smooth(s, w, h, soft)
            smoothed.append(s)
        }
        planes = []

        // Edge strength and direction (Sobel on each colour, added together)
        var mag = [Float](repeating: 0, count: n)
        var dir = [UInt8](repeating: 0, count: n)
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                var m2: Float = 0, sx: Float = 0, sy: Float = 0
                let i = y * w + x
                for c in 0..<3 {
                    let p = smoothed[c]
                    let gx = (p[i - w + 1] + 2 * p[i + 1] + p[i + w + 1]) - (p[i - w - 1] + 2 * p[i - 1] + p[i + w - 1])
                    let gy = (p[i + w - 1] + 2 * p[i + w] + p[i + w + 1]) - (p[i - w - 1] + 2 * p[i - w] + p[i - w + 1])
                    m2 += gx * gx + gy * gy
                    sx += gx; sy += gy
                }
                mag[i] = m2.squareRoot()
                let angle = atan2(Double(sy), Double(sx))
                let q = Int((angle / (Double.pi / 4)).rounded())
                dir[i] = UInt8(((q % 4) + 4) % 4)
            }
        }

        // Keep only the crest of each edge, one pixel wide
        var thin = [Float](repeating: 0, count: n)
        let ox = [1, 1, 0, -1], oy = [0, 1, 1, 1]
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x
                let m = mag[i]
                if m <= 0 { continue }
                let q = Int(dir[i])
                let a = (y + oy[q]) * w + (x + ox[q])
                let b = (y - oy[q]) * w + (x - ox[q])
                if m >= mag[a] && m >= mag[b] { thin[i] = m }
            }
        }
        return Prepared(id: id, keep: image, w: w, h: h, alpha: alpha, thin: thin, mag: mag, hasSeeThrough: seeThrough)
    }
}



// MARK: - GIF

enum IPGif {
    /// Renders one loop of the scene as pictures. Call on the main actor.
    @MainActor
    static func render(_ s: IPSettings, mode: IPMode, product: NSImage?, lines: NSImage?, fill: NSImage?,
                       side: CGFloat = 480, progress: ((Double) -> Void)? = nil) async -> [CGImage] {
        let count = s.spin ? 60 : 40
        var out: [CGImage] = []
        for i in 0..<count {
            let frame = IPFrame.loop(s, mode: mode, index: i, count: count, product: product, lines: lines, fill: fill)
            let view = IPCanvas(frame: frame).frame(width: side, height: side)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            if let image = renderer.cgImage { out.append(image) }
            progress?(Double(i + 1) / Double(count))
            await Task.yield()
        }
        return out
    }

    static func write(_ frames: [CGImage], to url: URL, delay: Double = 0.06) -> Bool {
        guard !frames.isEmpty,
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.count, nil) else { return false }
        let fileProps = [kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFLoopCount as String: 0]] as CFDictionary
        CGImageDestinationSetProperties(dest, fileProps)
        let frameProps = [kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFDelayTime as String: delay]] as CFDictionary
        for image in frames { CGImageDestinationAddImage(dest, image, frameProps) }
        return CGImageDestinationFinalize(dest)
    }

    /// Asks where to save, renders the loop and writes the GIF. Returns a short message.
    @MainActor
    static func save(_ s: IPSettings, mode: IPMode, product: NSImage?, lines: NSImage?, fill: NSImage?, name: String) async -> String {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.gif]
        panel.nameFieldStringValue = name + ".gif"
        panel.title = "Save the GIF"
        guard panel.runModal() == .OK, let url = panel.url else { return "Save cancelled." }
        let frames = await render(s, mode: mode, product: product, lines: lines, fill: fill)
        return write(frames, to: url) ? "Saved the GIF: \(url.lastPathComponent)." : "The GIF could not be saved."
    }
}
