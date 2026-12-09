// EzMeWishImagePromptModel.swift
// "Image Prompt Writer" in WishStudio: the choices, the ten ready scenes, the prompt words and the state.
// A person plays with a line-art figure (or an uploaded product); every move rewrites the prompt.
// Drawing is in EzMeWishImagePromptArt.swift, the screen is in EzMeWishImagePromptView.swift.
import SwiftUI
import AppKit

// MARK: - Choices

enum IPMode: String, CaseIterable, Identifiable {
    case person, product
    var id: String { rawValue }
    var title: String { self == .person ? "Person" : "Product" }
}

enum IPWho: String, CaseIterable, Identifiable {
    case woman, man, child
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var noun: String {
        switch self {
        case .woman: return "a woman"
        case .man: return "a man"
        case .child: return "a young child"
        }
    }
    var pronoun: String {
        switch self {
        case .woman: return "she"
        case .man: return "he"
        case .child: return "the child"
        }
    }
    var scale: Double { self == .child ? 0.68 : 1.0 }
}

enum IPAction: String, CaseIterable, Identifiable {
    case bendDown, wave, walk, jump, stretch, crouch, dance, reach, sideBend, hero
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bendDown: return "Bend down"
        case .wave: return "Wave"
        case .walk: return "Walk"
        case .jump: return "Jump"
        case .stretch: return "Stretch"
        case .crouch: return "Crouch"
        case .dance: return "Dance"
        case .reach: return "Reach up"
        case .sideBend: return "Side bend"
        case .hero: return "Hero pose"
        }
    }
    var emoji: String {
        switch self {
        case .bendDown: return "\u{1F647}"
        case .wave: return "\u{1F44B}"
        case .walk: return "\u{1F6B6}"
        case .jump: return "\u{1F938}"
        case .stretch: return "\u{1F646}"
        case .crouch: return "\u{1F9CE}"
        case .dance: return "\u{1F483}"
        case .reach: return "\u{1F4DA}"
        case .sideBend: return "\u{1F9D8}"
        case .hero: return "\u{1F9B8}"
        }
    }
    /// What the person is doing, written to follow "a woman".
    var phrase: String {
        switch self {
        case .bendDown: return "bending down to pick up a flower"
        case .wave: return "waving hello with a big smile"
        case .walk: return "walking forward with a relaxed stride"
        case .jump: return "jumping into the air with joy"
        case .stretch: return "stretching both arms high above the head"
        case .crouch: return "crouching down to tie a shoelace"
        case .dance: return "dancing with arms swinging"
        case .reach: return "reaching up to take a book from a shelf"
        case .sideBend: return "doing a side-bend yoga stretch with arms overhead"
        case .hero: return "standing in a confident superhero pose with hands on hips"
        }
    }
    /// The motion of the GIF loop.
    var motion: String {
        switch self {
        case .bendDown: return "slowly bends down and rises back up"
        case .wave: return "waves a hand from side to side"
        case .walk: return "keeps walking in place with a steady rhythm"
        case .jump: return "crouches, springs up and lands again"
        case .stretch: return "slowly lifts the arms up and lowers them"
        case .crouch: return "crouches down and stands back up"
        case .dance: return "sways from side to side, arms swinging"
        case .reach: return "reaches up and comes back down"
        case .sideBend: return "bends to the side and returns to centre"
        case .hero: return "settles into the pose and relaxes again"
        }
    }
}

enum IPShot: String, CaseIterable, Identifiable {
    case closeUp, medium, full, wide
    var id: String { rawValue }
    var title: String {
        switch self {
        case .closeUp: return "Close-up"
        case .medium: return "Medium"
        case .full: return "Full body"
        case .wide: return "Wide"
        }
    }
    var phrase: String {
        switch self {
        case .closeUp: return "close-up shot"
        case .medium: return "medium shot from the waist up"
        case .full: return "full-body shot"
        case .wide: return "wide establishing shot"
        }
    }
    var zoom: Double {
        switch self {
        case .closeUp: return 2.6
        case .medium: return 1.6
        case .full: return 1.0
        case .wide: return 0.6
        }
    }
    /// Height in metres the camera looks at.
    var focus: Double {
        switch self {
        case .closeUp: return 1.45
        case .medium: return 1.2
        case .full: return 0.9
        case .wide: return 0.9
        }
    }
}

enum IPStyle: String, CaseIterable, Identifiable {
    case lineArt, flat, watercolor, clay, anime, photo
    var id: String { rawValue }
    var title: String {
        switch self {
        case .lineArt: return "Line art"
        case .flat: return "Flat colour"
        case .watercolor: return "Watercolor"
        case .clay: return "3D clay"
        case .anime: return "Anime"
        case .photo: return "Photoreal"
        }
    }
    var lead: String {
        switch self {
        case .lineArt: return "Clean black line-art illustration of"
        case .flat: return "Bright flat-colour vector illustration of"
        case .watercolor: return "Soft watercolor illustration of"
        case .clay: return "Cute 3D clay render of"
        case .anime: return "Anime-style illustration of"
        case .photo: return "Photorealistic photograph of"
        }
    }
    var productLead: String {
        switch self {
        case .lineArt: return "Clean black line drawing of"
        case .flat: return "Bright flat-colour vector illustration of"
        case .watercolor: return "Soft watercolor illustration of"
        case .clay: return "Cute 3D clay render of"
        case .anime: return "Anime-style illustration of"
        case .photo: return "Premium studio product photograph of"
        }
    }
}

enum IPLight: String, CaseIterable, Identifiable {
    case soft, golden, dramatic, neon, studio
    var id: String { rawValue }
    var title: String {
        switch self {
        case .soft: return "Soft day"
        case .golden: return "Golden hour"
        case .dramatic: return "Dramatic"
        case .neon: return "Neon"
        case .studio: return "Studio"
        }
    }
    var phrase: String {
        switch self {
        case .soft: return "soft diffused daylight"
        case .golden: return "warm golden-hour light"
        case .dramatic: return "dramatic high-contrast lighting"
        case .neon: return "glowing neon rim light"
        case .studio: return "clean three-point studio lighting"
        }
    }
}

enum IPMood: String, CaseIterable, Identifiable {
    case joyful, calm, epic, cozy, playful
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var phrase: String {
        switch self {
        case .joyful: return "joyful and cheerful mood"
        case .calm: return "calm and peaceful mood"
        case .epic: return "epic and heroic mood"
        case .cozy: return "cozy and warm mood"
        case .playful: return "playful and whimsical mood"
        }
    }
}

enum IPBackground: String, CaseIterable, Identifiable {
    case plain, studio, park, beach, street, room, sunrise, city
    var id: String { rawValue }
    var title: String {
        switch self {
        case .plain: return "Plain"
        case .studio: return "Studio"
        case .park: return "Park"
        case .beach: return "Beach"
        case .street: return "Street"
        case .room: return "Room"
        case .sunrise: return "Sunrise"
        case .city: return "City dusk"
        }
    }
    var phrase: String {
        switch self {
        case .plain: return "on a clean plain cream background"
        case .studio: return "in a seamless grey photo studio"
        case .park: return "in a sunny green park with a tree"
        case .beach: return "on a sunny beach beside the blue sea"
        case .street: return "on a lively city street with colourful buildings"
        case .room: return "in a cozy room with a window and a bookshelf"
        case .sunrise: return "at sunrise under a glowing orange sky"
        case .city: return "against a city skyline at dusk"
        }
    }
}

enum IPDetail: String, CaseIterable, Identifiable {
    case brief, detailed, pro
    var id: String { rawValue }
    var title: String {
        switch self {
        case .brief: return "Brief"
        case .detailed: return "Detailed"
        case .pro: return "Pro"
        }
    }
}

struct IPPalette: Identifiable {
    let id: Int
    let name: String
    let top: String
    let skirt: String
    let shoes: String

    static let all: [IPPalette] = [
        IPPalette(id: 0, name: "candy pink", top: "#EC6AA8", skirt: "#F59AC3", shoes: "#C8324F"),
        IPPalette(id: 1, name: "ocean blue", top: "#3B8FD6", skirt: "#7DB9EC", shoes: "#1F4E8C"),
        IPPalette(id: 2, name: "sunny yellow", top: "#F2B72C", skirt: "#F8D56B", shoes: "#B5651D"),
        IPPalette(id: 3, name: "fresh mint", top: "#3FA66A", skirt: "#8ED4A8", shoes: "#2B6E49"),
        IPPalette(id: 4, name: "sunset orange", top: "#F2742E", skirt: "#F8A66B", shoes: "#8C3A14"),
        IPPalette(id: 5, name: "soft lavender", top: "#8B6FD0", skirt: "#BBA8E8", shoes: "#4B3A8C")
    ]
}

// MARK: - Settings

struct IPSettings: Equatable {
    var who: IPWho = .woman
    var action: IPAction = .bendDown
    /// 0 = facing the camera, 90 = facing screen-right, 180 = back, 270 = facing screen-left.
    var yaw: Double = 90
    /// Camera height angle: negative looks up from below, positive looks down from above.
    var pitch: Double = 0
    /// Dutch tilt of the camera, degrees.
    var roll: Double = 0
    var lens: Int = 50
    var shot: IPShot = .full
    var style: IPStyle = .lineArt
    var palette: Int = 0
    var background: IPBackground = .park
    var light: IPLight = .soft
    var mood: IPMood = .joyful
    var spin = false
    var extra = ""
    // Touch-a-part options. Defaults leave the picture exactly as the action draws it.
    var poseOverride: [String: Double] = [:]
    var headTurn = 0.0
    var expression: IPExpression = .smile
    var hairStyle: IPHair = .auto
    var hairLength = 1.0
    var hairColor = 1
    var skin = 1
    var belly = 0.0
    var build = 1.0
    var height = 1.0
    var shoulders = 1.0
    var bottom: IPBottom = .auto
    var skirtFlare = 1.0
    var skirtLength = 1.0
    var handSize = 1.0
    var footLength = 1.0
}

/// One finished idea: pick it and the line art, the controls and the prompt all match.
struct IPScene: Identifiable {
    let id: String
    let title: String
    let blurb: String
    var settings: IPSettings

    static func make(_ id: String, _ title: String, _ blurb: String, _ edit: (inout IPSettings) -> Void) -> IPScene {
        var s = IPSettings()
        edit(&s)
        return IPScene(id: id, title: title, blurb: blurb, settings: s)
    }

    static let all: [IPScene] = [
        make("bend", "Pick a flower", "Side view, park, gentle bend") { s in
            s.who = .woman; s.action = .bendDown; s.yaw = 90; s.background = .park; s.style = .flat; s.palette = 0; s.mood = .joyful
        },
        make("wave", "Friendly hello", "Front view, a wave to the camera") { s in
            s.who = .woman; s.action = .wave; s.yaw = 0; s.shot = .medium; s.background = .sunrise; s.style = .flat; s.palette = 2; s.light = .golden
        },
        make("walk", "Morning walk", "Side profile walking along a street") { s in
            s.who = .man; s.action = .walk; s.yaw = 90; s.background = .street; s.style = .flat; s.palette = 1; s.mood = .calm
        },
        make("jump", "Jump for joy", "Low angle, a leap on the beach") { s in
            s.who = .child; s.action = .jump; s.yaw = 20; s.pitch = -22; s.background = .beach; s.style = .flat; s.palette = 4; s.mood = .playful
        },
        make("stretch", "Sunrise stretch", "Three-quarter view, arms to the sky") { s in
            s.who = .woman; s.action = .stretch; s.yaw = 45; s.background = .sunrise; s.style = .watercolor; s.palette = 4; s.light = .golden; s.mood = .calm
        },
        make("crouch", "Tie the shoelace", "Side view, a quick crouch") { s in
            s.who = .man; s.action = .crouch; s.yaw = 90; s.shot = .medium; s.background = .street; s.style = .lineArt; s.mood = .cozy
        },
        make("dance", "Dance turntable", "A full 360-degree spin while dancing") { s in
            s.who = .woman; s.action = .dance; s.yaw = 0; s.spin = true; s.background = .studio; s.style = .flat; s.palette = 5; s.light = .neon; s.mood = .playful
        },
        make("reach", "Book on the top shelf", "Three-quarter back, low angle") { s in
            s.who = .woman; s.action = .reach; s.yaw = 135; s.pitch = -12; s.background = .room; s.style = .clay; s.palette = 3; s.mood = .cozy
        },
        make("yoga", "Side-bend yoga", "High angle from above, calm studio") { s in
            s.who = .woman; s.action = .sideBend; s.yaw = 0; s.pitch = 30; s.background = .studio; s.style = .lineArt; s.light = .studio; s.mood = .calm
        },
        make("hero", "Hero at dusk", "Worm's-eye hero shot over the city") { s in
            s.who = .man; s.action = .hero; s.yaw = 0; s.pitch = -30; s.roll = -8; s.lens = 24; s.background = .city; s.style = .flat; s.palette = 5; s.light = .dramatic; s.mood = .epic
        }
    ]
}

// MARK: - The prompt

struct IPPart: Identifiable, Equatable {
    let id: String
    let sep: String
    let text: String
}

enum IPPromptBuilder {
    static func viewPhrase(yaw: Double, spin: Bool, product: Bool) -> String {
        if spin { return "slow 360-degree turntable rotation" }
        let a = (yaw.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let i = Int((a / 45).rounded()) % 8
        let person = ["front view, facing the camera", "three-quarter front view, turned to the right", "side profile, facing right",
                      "three-quarter back view, turned to the right", "back view, facing away", "three-quarter back view, turned to the left",
                      "side profile, facing left", "three-quarter front view, turned to the left"]
        let thing = ["front view", "three-quarter view, turned to the right", "side view, turned to the right",
                     "rear three-quarter view, turned to the right", "back view", "rear three-quarter view, turned to the left",
                     "side view, turned to the left", "three-quarter view, turned to the left"]
        return product ? thing[i] : person[i]
    }

    static func cameraPhrase(pitch: Double) -> String {
        switch pitch {
        case ..<(-25): return "extreme low angle, worm's-eye view looking up"
        case ..<(-8): return "low angle shot looking up"
        case ..<8: return "eye-level camera"
        case ..<25: return "slightly high angle"
        case ..<55: return "high angle shot looking down"
        default: return "top-down bird's-eye view"
        }
    }

    static func lensPhrase(_ mm: Int) -> String {
        switch mm {
        case ..<30: return "24mm wide-angle lens with strong perspective"
        case ..<45: return "35mm lens"
        case ..<70: return "50mm lens with natural perspective"
        default: return "85mm portrait lens with a soft compressed background"
        }
    }

    static func parts(_ s: IPSettings, mode: IPMode, detail: IPDetail, productName: String, material: String) -> [IPPart] {
        var out: [IPPart] = []
        let isProduct = mode == .product
        out.append(IPPart(id: "style", sep: "", text: isProduct ? s.style.productLead : s.style.lead))
        if isProduct {
            let name = productName.trimmingCharacters(in: .whitespacesAndNewlines)
            var subject = "a " + (name.isEmpty ? "product" : name)
            let mat = material.trimmingCharacters(in: .whitespacesAndNewlines)
            if !mat.isEmpty { subject += ", " + mat }
            out.append(IPPart(id: "subject", sep: " ", text: subject))
        } else {
            out.append(IPPart(id: "subject", sep: " ", text: s.who.noun + " " + s.action.phrase))
        }
        out.append(IPPart(id: "view", sep: ", ", text: viewPhrase(yaw: s.yaw, spin: s.spin, product: isProduct)))
        if detail == .brief {
            if s.pitch < -8 || s.pitch >= 8 { out.append(IPPart(id: "camera", sep: ", ", text: cameraPhrase(pitch: s.pitch))) }
            out.append(IPPart(id: "background", sep: ", ", text: s.background.phrase))
        } else {
            if !isProduct {
                let extras: [(String, String)] = [("pose", IPBodyWords.pose(s)), ("expression", IPBodyWords.expression(s)),
                                                  ("hair", IPBodyWords.hair(s)), ("body", IPBodyWords.body(s)),
                                                  ("outfit", IPBodyWords.outfit(s))]
                for item in extras where !item.1.isEmpty { out.append(IPPart(id: item.0, sep: ", ", text: item.1)) }
            }
            out.append(IPPart(id: "camera", sep: ", ", text: cameraPhrase(pitch: s.pitch)))
            if abs(s.roll) > 6 { out.append(IPPart(id: "roll", sep: ", ", text: "dutch angle tilted \(Int(abs(s.roll))) degrees")) }
            out.append(IPPart(id: "shot", sep: ", ", text: s.shot.phrase))
            out.append(IPPart(id: "background", sep: ", ", text: s.background.phrase))
            let extra = s.extra.trimmingCharacters(in: .whitespacesAndNewlines)
            if !extra.isEmpty { out.append(IPPart(id: "extra", sep: ", ", text: extra)) }
            out.append(IPPart(id: "light", sep: ", ", text: s.light.phrase))
            if s.style != .lineArt { out.append(IPPart(id: "palette", sep: ", ", text: IPPalette.all[s.palette % IPPalette.all.count].name + " colour palette")) }
            out.append(IPPart(id: "mood", sep: ", ", text: s.mood.phrase))
            if s.spin {
                out.append(IPPart(id: "motion", sep: ", ", text: "seamless looping animation"))
            } else if !isProduct {
                out.append(IPPart(id: "motion", sep: ", ", text: "looping animation where " + s.who.pronoun + " " + s.action.motion))
            }
        }
        if detail == .pro {
            out.append(IPPart(id: "lens", sep: ", ", text: lensPhrase(s.lens)))
            out.append(IPPart(id: "quality", sep: ", ", text: s.style == .lineArt ? "crisp even line weight, no shading, high resolution" : "highly detailed, crisp edges, 4K quality"))
            out.append(IPPart(id: "negative", sep: "", text: "blurry, deformed hands, extra limbs, distorted proportions, text, watermark, cropped"))
        }
        return out
    }

    static func plain(_ parts: [IPPart]) -> String {
        let body = parts.filter { $0.id != "negative" }.map { $0.sep + $0.text }.joined() + "."
        if let n = parts.first(where: { $0.id == "negative" }) { return body + "\n\nNegative prompt: " + n.text }
        return body
    }

    static func attributed(_ parts: [IPPart], highlight: Set<String>) -> AttributedString {
        var out = AttributedString()
        for p in parts where p.id != "negative" {
            out.append(AttributedString(p.sep))
            var piece = AttributedString(p.text)
            if highlight.contains(p.id) { piece.backgroundColor = Color(wishHex: "#FFE27A") }
            out.append(piece)
        }
        out.append(AttributedString("."))
        if let n = parts.first(where: { $0.id == "negative" }) {
            out.append(AttributedString("\n\nNegative prompt: " + n.text))
        }
        return out
    }
}

// MARK: - State

@MainActor
final class ImagePromptState: ObservableObject {
    @Published var mode: IPMode = .person {
        didSet {
            if mode == .product, abs(s.yaw - 90) < 1 { s.yaw = 30 }
            enhanced = nil
            flash(["subject", "view", "style"])
        }
    }
    @Published var s = IPSettings() {
        didSet { settingsChanged(from: oldValue) }
    }
    @Published var detail: IPDetail = .detailed
    @Published var playing = true
    /// Where the move is when the animation is paused (0 = first pose, 1 = last pose).
    @Published var phase = 0.5
    @Published var highlight: Set<String> = []
    @Published var message = "Pick an action, then turn, tilt and zoom. The prompt follows every move."
    @Published var enhanced: String? = nil
    @Published var busy = false

    @Published var productImage: NSImage? = nil
    @Published var productLines: NSImage? = nil
    @Published var productFill: NSImage? = nil
    @Published var productName = "" { didSet { productTextChanged() } }
    @Published var productMaterial = "" { didSet { productTextChanged() } }
    @Published var lineDetail = 0.5 { didSet { rebuildLines() } }

    @Published var selectedPart: IPBodyPart? = nil

    private var flashToken = 0

    // MARK: touching body parts

    /// Value of a pose angle now: the person's own setting, or what the move gives at this moment.
    func poseValue(_ key: String) -> Double {
        if let v = s.poseOverride[key] { return v }
        let t = playing ? animationPhase(time: Date.timeIntervalSinceReferenceDate) : phase
        let p = IPPose.effective(s, phase: t)
        if let entry = IPPose.table.first(where: { $0.0 == key }) { return p[keyPath: entry.1] }
        return 0
    }

    func poseBinding(_ key: String) -> Binding<Double> {
        Binding(get: { self.poseValue(key) }, set: { value in
            var n = self.s
            n.poseOverride[key] = value
            self.s = n
        })
    }

    var headTurnBinding: Binding<Double> {
        Binding(get: { self.s.headTurn }, set: { self.s.headTurn = $0 })
    }

    func select(_ part: IPBodyPart?) {
        guard let part else { selectedPart = nil; return }
        if playing {
            phase = animationPhase(time: Date.timeIntervalSinceReferenceDate)
            playing = false
        }
        selectedPart = part
        message = "\(part.title) selected. Set how much with the sliders on the left, or touch another part."
    }

    func tap(at point: CGPoint, size: CGSize) {
        guard mode == .person else { return }
        let t = Date.timeIntervalSinceReferenceDate
        var f = frame(time: t)
        f.selected = nil
        if let part = IPDrawer.hit(f, size: size, at: point) { select(part) } else { selectedPart = nil }
    }

    func resetPart(_ part: IPBodyPart) {
        var n = s
        for key in part.poseKeys { n.poseOverride.removeValue(forKey: key) }
        switch part {
        case .head: n.headTurn = 0
        case .face: n.expression = .smile; n.headTurn = 0
        case .hair: n.hairStyle = .auto; n.hairLength = 1; n.hairColor = 1
        case .torso: n.shoulders = 1
        case .stomach: n.belly = 0
        case .hands: n.handSize = 1
        case .feet: n.footLength = 1
        case .outfit: n.bottom = .auto; n.skirtFlare = 1; n.skirtLength = 1
        case .body: n.height = 1; n.build = 1; n.skin = 1
        default: break
        }
        s = n
        message = "\(part.title) is back to how the action draws it."
    }

    func mirrorArm(from prefix: String) {
        let other = prefix == "l" ? "r" : "l"
        var n = s
        for k in ["Arm", "Out", "Elbow", "Wave"] { n.poseOverride[other + k] = poseValue(prefix + k) }
        s = n
        message = "Copied to the other arm."
    }

    func mirrorLeg(from prefix: String) {
        let other = prefix == "l" ? "r" : "l"
        var n = s
        for k in ["Thigh", "Knee"] { n.poseOverride[other + k] = poseValue(prefix + k) }
        s = n
        message = "Copied to the other leg."
    }

    // MARK: prompt

    var parts: [IPPart] {
        IPPromptBuilder.parts(s, mode: mode, detail: detail, productName: productName, material: productMaterial)
    }

    var promptText: String { enhanced ?? IPPromptBuilder.plain(parts) }

    var promptAttributed: AttributedString {
        if let enhanced { return AttributedString(enhanced) }
        return IPPromptBuilder.attributed(parts, highlight: highlight)
    }

    private func settingsChanged(from old: IPSettings) {
        enhanced = nil
        let before = IPPromptBuilder.parts(old, mode: mode, detail: .pro, productName: productName, material: productMaterial)
        let after = IPPromptBuilder.parts(s, mode: mode, detail: .pro, productName: productName, material: productMaterial)
        var changed = Set<String>()
        for p in after where before.first(where: { $0.id == p.id })?.text != p.text { changed.insert(p.id) }
        for p in before where !after.contains(where: { $0.id == p.id }) { changed.insert(p.id) }
        if !changed.isEmpty { flash(changed) }
    }

    private func productTextChanged() {
        enhanced = nil
        flash(["subject"])
    }

    private func flash(_ ids: Set<String>) {
        highlight = ids
        flashToken += 1
        let token = flashToken
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if self.flashToken == token { self.highlight = [] }
        }
    }

    // MARK: animation

    func animationPhase(time t: Double) -> Double {
        playing ? 0.5 - 0.5 * cos(2 * Double.pi * t / 2.6) : phase
    }

    func frame(time t: Double) -> IPFrame {
        var yawOffset = 0.0
        if s.spin { yawOffset = 360 * (t / 6.0).truncatingRemainder(dividingBy: 1) }
        return IPFrame(s: s, mode: mode, phase: animationPhase(time: t), yawOffset: yawOffset,
                       product: productImage, productLines: productLines, productFill: productFill,
                       selected: mode == .person ? selectedPart : nil)
    }

    // MARK: actions

    func apply(_ scene: IPScene) {
        mode = .person
        selectedPart = nil
        s = scene.settings
        playing = true
        message = "Loaded \u{201C}\(scene.title)\u{201D}. Change anything and the prompt changes with it."
    }

    func surprise() {
        var n = s
        n.yaw = Double(Int.random(in: 0..<8)) * 45
        n.pitch = Double(Int.random(in: -30...45))
        n.roll = Bool.random() ? 0 : Double(Int.random(in: -12...12))
        n.lens = [24, 35, 50, 85].randomElement() ?? 50
        n.shot = IPShot.allCases.randomElement() ?? .full
        n.background = IPBackground.allCases.randomElement() ?? .park
        n.light = IPLight.allCases.randomElement() ?? .soft
        n.mood = IPMood.allCases.randomElement() ?? .joyful
        n.palette = Int.random(in: 0..<IPPalette.all.count)
        if mode == .person { n.action = IPAction.allCases.randomElement() ?? .wave }
        s = n
        message = "Surprise! Keep what you like and nudge the rest."
    }

    func copyPrompt() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(promptText, forType: .string)
        message = "Prompt copied."
    }

    func copyPrompt(for scene: IPScene) {
        let text = IPPromptBuilder.plain(IPPromptBuilder.parts(scene.settings, mode: .person, detail: .detailed, productName: "", material: ""))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        message = "Prompt for \u{201C}\(scene.title)\u{201D} copied."
    }

    func scenePrompt(_ scene: IPScene) -> String {
        IPPromptBuilder.plain(IPPromptBuilder.parts(scene.settings, mode: .person, detail: .detailed, productName: "", material: ""))
    }

    // MARK: product

    func loadProduct(_ url: URL) {
        guard let image = NSImage(contentsOf: url) else {
            message = "That file could not be opened as a picture. Try a PNG."
            return
        }
        productImage = image
        let raw = url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        if productName.isEmpty { productName = raw }
        mode = .product
        rebuildLines()
        message = productLines == nil ? "Could not draw the line art for this picture." : "Line art ready. Turn it, tilt it and watch the prompt change."
    }

    func clearProduct() {
        productImage = nil; productLines = nil; productFill = nil
        message = "Showing the sample gift box. Upload a product PNG to use your own."
    }

    private func rebuildLines() {
        guard let image = productImage else { return }
        if let art = IPProductArt.make(from: image, detail: lineDetail) {
            productLines = art.lines
            productFill = art.fill
        }
    }

    // MARK: AI

    func enhanceWithAI() async {
        let base = IPPromptBuilder.plain(parts)
        busy = true
        defer { busy = false }
        let profiles = AIModelProfileStore.load()
        let selectedID = UserDefaults.standard.string(forKey: "ezmeSelectedAIModelProfile") ?? UserDefaults.standard.string(forKey: "ezmeCollectionSelectedProfile") ?? CollectionAIModelProfile.starter.id
        let profile = profiles.first(where: { $0.id == selectedID }) ?? .starter
        let key = KeyStore.load(account: profile.keyAccount) ?? ""
        guard !key.isEmpty else {
            message = "Add an API key in API configuration to enhance with AI. The prompt above already works as it is."
            return
        }
        let instruction = "Rewrite this image-generation prompt so it is richer and more vivid, keeping the same subject, action, viewing angle, camera, background, lighting and style. Add useful visual detail, but keep it under 110 words and in one paragraph. Reply with the new prompt only.\n\nPrompt:\n" + base
        if let reply = try? await SharedAIClient.generate(profile: profile, key: key, prompt: instruction, maxTokens: 400) {
            let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { message = "The AI sent nothing back. Try again." } else { enhanced = text; message = "Enhanced by AI. Move anything and it goes back to the live prompt." }
        } else {
            message = "The AI could not enhance this prompt. Try again."
        }
    }

    // MARK: voice or typed commands

    func handle(_ raw: String) {
        let t = raw.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { t.contains($0) } }
        var done: [String] = []
        var n = s
        let actions: [(IPAction, [String])] = [
            (.sideBend, ["side bend", "yoga"]), (.bendDown, ["bend"]), (.wave, ["wave", "hello"]), (.walk, ["walk"]),
            (.jump, ["jump", "leap"]), (.stretch, ["stretch"]), (.crouch, ["crouch", "squat", "shoe"]),
            (.dance, ["dance"]), (.reach, ["reach"]), (.hero, ["hero", "superhero"])
        ]
        if mode == .person, let hit = actions.first(where: { has($0.1) }) { n.action = hit.0; done.append(hit.0.title) }
        if has(["360", "spin", "rotate", "turntable"]) { n.spin = true; done.append("360 spin") }
        if has(["stop spin", "no spin", "stop turning"]) { n.spin = false; done.append("spin off") }
        if has(["front"]) { n.yaw = 0; n.spin = false; done.append("front view") }
        if has(["three quarter", "three-quarter", "3/4", "turn a bit", "turn slightly"]) { n.yaw = 45; n.spin = false; done.append("three-quarter view") }
        if has(["side"]) && !has(["side bend"]) { n.yaw = 90; n.spin = false; done.append("side view") }
        if has(["back view", "from behind", "behind"]) { n.yaw = 180; n.spin = false; done.append("back view") }
        if has(["low angle", "from below", "worm"]) { n.pitch = -28; done.append("low angle") }
        if has(["high angle", "from above"]) { n.pitch = 30; done.append("high angle") }
        if has(["top down", "top-down", "bird"]) { n.pitch = 70; done.append("top-down") }
        if has(["eye level", "eye-level"]) { n.pitch = 0; done.append("eye level") }
        if has(["dutch", "tilt"]) { n.roll = 12; done.append("dutch tilt") }
        if has(["close"]) { n.shot = .closeUp; done.append("close-up") }
        if has(["medium"]) { n.shot = .medium; done.append("medium shot") }
        if has(["full"]) { n.shot = .full; done.append("full body") }
        if has(["wide shot", "wide"]) { n.shot = .wide; done.append("wide shot") }
        if has(["line art", "outline", "sketch"]) { n.style = .lineArt; done.append("line art") }
        if has(["flat", "colour", "color"]) { n.style = .flat; done.append("flat colour") }
        if has(["watercolor", "watercolour"]) { n.style = .watercolor; done.append("watercolor") }
        if has(["clay", "3d"]) { n.style = .clay; done.append("3D clay") }
        if has(["anime"]) { n.style = .anime; done.append("anime") }
        if has(["photo"]) { n.style = .photo; done.append("photoreal") }
        for bg in IPBackground.allCases where t.contains(bg.rawValue) { n.background = bg; done.append(bg.title.lowercased()) }
        if mode == .person {
            if has(["woman", "girl", "lady"]) { n.who = .woman; done.append("woman") }
            if has(["man", "boy"]) && !has(["woman"]) { n.who = .man; done.append("man") }
            if has(["child", "kid"]) { n.who = .child; done.append("child") }
        }
        if has(["surprise", "random", "shuffle"]) { surprise(); return }
        if has(["copy"]) { copyPrompt(); return }
        if done.isEmpty {
            message = "Try words like \u{201C}side view\u{201D}, \u{201C}low angle\u{201D}, \u{201C}360 spin\u{201D}, \u{201C}close-up\u{201D} or \u{201C}wave\u{201D}."
        } else {
            s = n
            message = "Done: " + done.joined(separator: ", ") + "."
        }
    }

    var hints: [String] {
        ["side view", "low angle", "360 spin", "close-up", "wave", "bend down", "top down", "watercolor", "beach", "copy"]
    }
}
