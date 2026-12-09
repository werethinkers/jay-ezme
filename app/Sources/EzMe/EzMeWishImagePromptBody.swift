// EzMeWishImagePromptBody.swift
// Image Prompt Writer: the body parts you can touch on the line art, the options for each part,
// and the words each change adds to the prompt.
// Sides are named as a person facing you: the person's right side is on your left (negative x).
import SwiftUI

// MARK: - Parts you can touch

enum IPBodyPart: String, CaseIterable, Identifiable {
    case head, face, hair, torso, stomach, armRight, armLeft, hands, legRight, legLeft, feet, outfit, body
    var id: String { rawValue }

    var title: String {
        switch self {
        case .head: return "Head"
        case .face: return "Face"
        case .hair: return "Hair"
        case .torso: return "Chest and back"
        case .stomach: return "Stomach"
        case .armRight: return "Right arm"
        case .armLeft: return "Left arm"
        case .hands: return "Hands"
        case .legRight: return "Right leg"
        case .legLeft: return "Left leg"
        case .feet: return "Feet"
        case .outfit: return "Outfit"
        case .body: return "Whole body"
        }
    }

    var emoji: String {
        switch self {
        case .head: return "\u{1F5E3}"
        case .face: return "\u{1F642}"
        case .hair: return "\u{1F487}"
        case .torso: return "\u{1F9CD}"
        case .stomach: return "\u{1F930}"
        case .armRight, .armLeft: return "\u{1F4AA}"
        case .hands: return "\u{270B}"
        case .legRight, .legLeft: return "\u{1F9B5}"
        case .feet: return "\u{1F45F}"
        case .outfit: return "\u{1F457}"
        case .body: return "\u{1F9D1}"
        }
    }

    /// The pose angles this part owns (an override of one of these replaces the action's own value).
    var poseKeys: [String] {
        switch self {
        case .head: return ["headTilt"]
        case .torso: return ["bend", "lean"]
        case .stomach: return ["bend", "lean"]
        case .armRight: return ["lArm", "lOut", "lElbow", "lWave"]
        case .armLeft: return ["rArm", "rOut", "rElbow", "rWave"]
        case .legRight: return ["lThigh", "lKnee", "spread"]
        case .legLeft: return ["rThigh", "rKnee", "spread"]
        case .body: return ["lift"]
        default: return []
        }
    }
}

// MARK: - Options

enum IPHair: String, CaseIterable, Identifiable {
    case auto, ponytail, bun, pigtails, short, bob, long, puff, braid, bald
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: return "Default"
        case .ponytail: return "Ponytail"
        case .bun: return "Bun"
        case .pigtails: return "Pigtails"
        case .short: return "Short"
        case .bob: return "Bob"
        case .long: return "Long loose"
        case .puff: return "Curly puff"
        case .braid: return "Braid"
        case .bald: return "Bald"
        }
    }
    var phrase: String {
        switch self {
        case .auto: return ""
        case .ponytail: return "tied in a ponytail"
        case .bun: return "in a high bun"
        case .pigtails: return "in pigtails"
        case .short: return "cut short"
        case .bob: return "in a chin-length bob"
        case .long: return "worn long and loose"
        case .puff: return "in a big curly puff"
        case .braid: return "in a long braid"
        case .bald: return ""
        }
    }
}

enum IPExpression: String, CaseIterable, Identifiable {
    case smile, neutral, sad, surprised
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var phrase: String {
        switch self {
        case .smile: return ""
        case .neutral: return "with a calm neutral expression"
        case .sad: return "with a sad expression"
        case .surprised: return "with a surprised open mouth"
        }
    }
}

enum IPBottom: String, CaseIterable, Identifiable {
    case auto, skirt, trousers, shorts
    var id: String { rawValue }
    var title: String { self == .auto ? "Default" : rawValue.capitalized }
}

enum IPColors {
    static let hair: [(name: String, hex: String)] = [
        ("black", "#2B1B14"), ("dark brown", "#5B3425"), ("auburn", "#A5522A"),
        ("blonde", "#D9B25B"), ("red", "#C23B3B"), ("grey", "#9A9A9A")
    ]
    static let skin: [(name: String, hex: String)] = [
        ("very fair", "#FBD9C3"), ("fair", "#F4C7A8"), ("tan", "#DDA67A"),
        ("brown", "#B97A4F"), ("dark brown", "#8A5434"), ("deep brown", "#5B3721")
    ]
}

extension IPPose {
    /// Name and key path of every pose angle, so a slider can replace one of them by name.
    static var table: [(String, WritableKeyPath<IPPose, Double>)] {
        [("bend", \.bend), ("lean", \.lean), ("lift", \.lift), ("spread", \.spread), ("headTilt", \.headTilt),
         ("lThigh", \.lThigh), ("rThigh", \.rThigh), ("lKnee", \.lKnee), ("rKnee", \.rKnee),
         ("lArm", \.lArm), ("rArm", \.rArm), ("lOut", \.lOut), ("rOut", \.rOut),
         ("lElbow", \.lElbow), ("rElbow", \.rElbow), ("lWave", \.lWave), ("rWave", \.rWave)]
    }

    /// The pose at one moment of the move, with any values the person set by hand put on top.
    static func effective(_ s: IPSettings, phase: Double) -> IPPose {
        let ends = pair(s.action)
        var p = mix(ends.0, ends.1, phase)
        for (name, value) in s.poseOverride {
            if let entry = table.first(where: { $0.0 == name }) { p[keyPath: entry.1] = value }
        }
        return p
    }
}

// MARK: - Words for the prompt

enum IPBodyWords {
    private static func armPhrase(out: Double, swing: Double, elbow: Double) -> String {
        var p = ""
        if out >= 130 { p = "raised straight up" }
        else if out >= 80 { p = "stretched out to the side" }
        else if out >= 35 { p = "lifted out to the side" }
        else if swing >= 60 { p = "reaching forward" }
        else if swing <= -35 { p = "swung back" }
        if elbow >= 70 { p = p.isEmpty ? "with the elbow sharply bent" : p + ", elbow bent" }
        return p
    }

    /// Only what the person changed by hand is described; the action's own pose is already in the subject.
    static func pose(_ s: IPSettings) -> String {
        var base = IPPose.pair(s.action).1
        for (name, value) in s.poseOverride {
            if let entry = IPPose.table.first(where: { $0.0 == name }) { base[keyPath: entry.1] = value }
        }
        let touched = Set(s.poseOverride.keys)
        var items: [String] = []

        let rightTouched = !touched.isDisjoint(with: ["lArm", "lOut", "lElbow", "lWave"])
        let leftTouched = !touched.isDisjoint(with: ["rArm", "rOut", "rElbow", "rWave"])
        let rightArm = armPhrase(out: base.lOut, swing: base.lArm, elbow: base.lElbow)
        let leftArm = armPhrase(out: base.rOut, swing: base.rArm, elbow: base.rElbow)
        if rightTouched && leftTouched && rightArm == leftArm && !rightArm.isEmpty {
            items.append("both arms " + rightArm)
        } else {
            if rightTouched && !rightArm.isEmpty { items.append("right arm " + rightArm) }
            if leftTouched && !leftArm.isEmpty { items.append("left arm " + leftArm) }
        }

        let legTouched = !touched.isDisjoint(with: ["lThigh", "rThigh", "lKnee", "rKnee", "spread"])
        if legTouched {
            if base.spread >= 14 { items.append("feet planted wide apart") }
            if base.lKnee >= 70 && base.rKnee >= 70 { items.append("knees deeply bent") }
            else if base.lKnee >= 70 || base.rKnee >= 70 { items.append("one knee deeply bent") }
            if max(base.lThigh, base.rThigh) >= 30 { items.append("one leg stepping forward") }
        }

        if touched.contains("bend") {
            if base.bend >= 70 { items.append("bent deeply forward at the waist") }
            else if base.bend >= 30 { items.append("leaning forward") }
            else if base.bend <= -10 { items.append("chest open, leaning back") }
        }
        if touched.contains("lean") && abs(base.lean) >= 15 { items.append("leaning to one side") }
        if touched.contains("headTilt") {
            if base.headTilt <= -30 { items.append("head lifted up") }
            else if base.headTilt >= 25 { items.append("head bowed") }
        }
        if abs(s.headTurn) >= 25 { items.append("head turned to the side") }
        if touched.contains("lift") && base.lift >= 0.15 { items.append("feet off the ground") }
        return items.isEmpty ? "" : "with " + items.joined(separator: ", ")
    }

    static func expression(_ s: IPSettings) -> String { s.expression.phrase }

    static func hair(_ s: IPSettings) -> String {
        if s.hairStyle == .bald { return "a bald head" }
        if s.hairStyle == .auto && s.hairColor == 1 && abs(s.hairLength - 1) < 0.05 { return "" }
        var words: [String] = []
        if s.hairLength >= 1.25 { words.append("long") } else if s.hairLength <= 0.7 { words.append("short") }
        words.append(IPColors.hair[s.hairColor % IPColors.hair.count].name + " hair")
        let style = s.hairStyle.phrase
        if !style.isEmpty { words.append(style) }
        return "with " + words.joined(separator: " ")
    }

    static func body(_ s: IPSettings) -> String {
        var items: [String] = []
        if s.belly >= 0.4 { items.append("a round belly") } else if s.belly <= -0.4 { items.append("a slim waist") }
        if s.build >= 1.2 { items.append("a broad sturdy build") } else if s.build <= 0.9 { items.append("a slender build") }
        if s.height >= 1.08 { items.append("a tall frame") } else if s.height <= 0.92 { items.append("a petite frame") }
        if s.shoulders >= 1.2 { items.append("broad shoulders") } else if s.shoulders <= 0.8 { items.append("narrow shoulders") }
        if s.skin != 1 { items.append(IPColors.skin[s.skin % IPColors.skin.count].name + " skin") }
        return items.isEmpty ? "" : "with " + items.joined(separator: ", ")
    }

    static func outfit(_ s: IPSettings) -> String {
        let effective = effectiveBottom(s)
        var adjectives: [String] = []
        if effective == .skirt {
            if s.skirtFlare >= 1.3 { adjectives.append("wide flared") } else if s.skirtFlare <= 0.75 { adjectives.append("slim fitted") }
            if s.skirtLength <= 0.7 { adjectives.append("short") } else if s.skirtLength >= 1.3 { adjectives.append("long") }
        }
        if s.bottom == .auto && adjectives.isEmpty { return "" }
        let name: String
        switch effective {
        case .trousers: name = "trousers"
        case .shorts: name = "shorts"
        default: name = "skirt"
        }
        let article = adjectives.isEmpty ? (name == "skirt" ? "a " : "") : "a "
        return "wearing " + article + (adjectives + [name]).joined(separator: " ")
    }

    static func effectiveBottom(_ s: IPSettings) -> IPBottom {
        if s.bottom != .auto { return s.bottom }
        return s.who == .man ? .trousers : .skirt
    }
}

// MARK: - The panel on the left

struct IPBodyPanel: View {
    @ObservedObject var state: ImagePromptState
    let part: IPBodyPart

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(part.emoji) \(part.title)").font(.system(size: 14, weight: .bold)).foregroundStyle(Butter.cocoa)
                Spacer()
                Button("Reset") { state.resetPart(part) }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa)
                Button("Done") { state.selectedPart = nil }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .bold)).foregroundStyle(Butter.cocoa)
            }
            Text("Move the sliders to set how much. The picture and the prompt follow.")
                .font(.caption).foregroundStyle(WishLightTheme.muted)
            content
        }
    }

    private let columns = [GridItem(.adaptive(minimum: 84), spacing: 6)]

    @ViewBuilder private var content: some View {
        switch part {
        case .head:
            slider("Nod up / down", state.poseBinding("headTilt"), -60...45)
            slider("Turn left / right", state.headTurnBinding, -70...70)
        case .face:
            pills(IPExpression.allCases, state.s.expression, { $0.title }) { state.s.expression = $0 }
            slider("Turn left / right", state.headTurnBinding, -70...70)
        case .hair:
            pills(IPHair.allCases, state.s.hairStyle, { $0.title }) { state.s.hairStyle = $0 }
            scale("Length", $state.s.hairLength, 0.3...1.6)
            swatches(IPColors.hair.map { $0.hex }, state.s.hairColor) { state.s.hairColor = $0 }
        case .torso:
            slider("Bend forward / back", state.poseBinding("bend"), -30...100)
            slider("Lean sideways", state.poseBinding("lean"), -35...35)
            scale("Shoulder width", $state.s.shoulders, 0.6...1.5)
        case .stomach:
            percent("Stomach size", $state.s.belly)
            slider("Bend forward / back", state.poseBinding("bend"), -30...100)
            slider("Lean sideways", state.poseBinding("lean"), -35...35)
        case .armRight:
            armControls(prefix: "l")
        case .armLeft:
            armControls(prefix: "r")
        case .hands:
            scale("Hand size", $state.s.handSize, 0.6...1.8)
        case .legRight:
            legControls(prefix: "l")
        case .legLeft:
            legControls(prefix: "r")
        case .feet:
            scale("Foot length", $state.s.footLength, 0.6...1.8)
            swatches(IPPalette.all.map { $0.shoes }, state.s.palette) { state.s.palette = $0 }
        case .outfit:
            pills(IPBottom.allCases, state.s.bottom, { $0.title }) { state.s.bottom = $0 }
            scale("Skirt flare", $state.s.skirtFlare, 0.5...1.8)
            scale("Skirt length", $state.s.skirtLength, 0.4...1.6)
            swatches(IPPalette.all.map { $0.top }, state.s.palette) { state.s.palette = $0 }
        case .body:
            scale("Height", $state.s.height, 0.8...1.2)
            scale("Build", $state.s.build, 0.7...1.5)
            slider("Lift off the ground", state.poseBinding("lift"), 0...0.6, unit: " cm", factor: 100)
            Text("Skin tone").font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa)
            swatches(IPColors.skin.map { $0.hex }, state.s.skin) { state.s.skin = $0 }
        }
    }

    @ViewBuilder private func armControls(prefix: String) -> some View {
        slider("Raise forward / back", state.poseBinding(prefix + "Arm"), -90...170)
        slider("Out to the side", state.poseBinding(prefix + "Out"), 0...210)
        slider("Elbow bend (reach)", state.poseBinding(prefix + "Elbow"), 0...150)
        slider("Forearm swing", state.poseBinding(prefix + "Wave"), -60...80)
        Button("Copy to the other arm") { state.mirrorArm(from: prefix) }
            .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa)
    }

    @ViewBuilder private func legControls(prefix: String) -> some View {
        slider("Swing forward / back", state.poseBinding(prefix + "Thigh"), -45...110)
        slider("Knee bend", state.poseBinding(prefix + "Knee"), 0...140)
        slider("Legs apart", state.poseBinding("spread"), -5...35)
        Button("Copy to the other leg") { state.mirrorLeg(from: prefix) }
            .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa)
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, unit: String = "\u{00B0}", factor: Double = 1) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 118, alignment: .leading)
            Slider(value: value, in: range).tint(Butter.coral)
            Text("\(Int(value.wrappedValue * factor))\(unit)").font(.system(size: 12).monospacedDigit()).foregroundStyle(Butter.cocoa)
                .frame(width: 48, alignment: .trailing)
        }
    }

    private func scale(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 118, alignment: .leading)
            Slider(value: value, in: range).tint(Butter.coral)
            Text("\(Int(value.wrappedValue * 100))%").font(.system(size: 12).monospacedDigit()).foregroundStyle(Butter.cocoa)
                .frame(width: 48, alignment: .trailing)
        }
    }

    private func percent(_ title: String, _ value: Binding<Double>) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 118, alignment: .leading)
            Slider(value: value, in: -1...1).tint(Butter.coral)
            Text(value.wrappedValue > 0.05 ? "+\(Int(value.wrappedValue * 100))%" : "\(Int(value.wrappedValue * 100))%")
                .font(.system(size: 12).monospacedDigit()).foregroundStyle(Butter.cocoa).frame(width: 48, alignment: .trailing)
        }
    }

    private func pills<T: Identifiable & Equatable>(_ items: [T], _ current: T, _ title: @escaping (T) -> String, _ pick: @escaping (T) -> Void) -> some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(items) { item in
                IPPill(title: title(item), on: current == item) { pick(item) }
            }
        }
    }

    private func swatches(_ hexes: [String], _ current: Int, _ pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(hexes.enumerated()), id: \.offset) { index, hex in
                Circle().fill(Color(wishHex: hex)).frame(width: 26, height: 26)
                    .overlay(Circle().strokeBorder(current == index ? Butter.cocoa : WishLightTheme.line, lineWidth: current == index ? 3 : 1))
                    .onTapGesture { pick(index) }
            }
        }
    }
}
