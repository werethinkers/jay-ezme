// Prompt Builder: Smart edit. Off by default. When it is on, KeyDo finds the parts of a prompt that are usually changed
// (person or picture, camera angle, situation, background, lighting, style, mood, colours, clothing, time and weather,
// quality), lights them up in a colour per kind, and lets you change them one by one with a click. All on this Mac, free.
import SwiftUI
import AppKit

struct SmartKind: Identifiable {
    let id: String
    let name: String
    let icon: String
    let hex: String
    let hint: String
    let options: [String]
    let patterns: [String]
    var color: Color { Color(wishHex: hex) }
}

struct SmartHit: Identifiable, Equatable {
    var id: Int { range.location }
    let kind: String
    let range: NSRange
    let text: String
}

enum SmartPromptKinds {
    private static let people = "man|woman|girl|boy|child|kid|baby|toddler|person|people|couple|family|friends|lady|gentleman|student|teacher|doctor|chef|farmer|soldier|athlete|dancer|singer|model|bride|groom|grandmother|grandfather|mother|father|cat|dog|puppy|kitten|horse|lion|tiger|elephant|bird|dragon|robot|astronaut|warrior|king|queen|car|motorcycle|house|building|product|bottle|phone|watch|cake|flower|bouquet|mountain|tree|castle"
    private static let adjectives = "young|old|elderly|beautiful|handsome|tall|small|little|cute|happy|smiling|bearded|stylish|professional|indian|african|asian|european|american|middle-aged|athletic|friendly|confident|lovely|charming|brave|tiny|giant|big|fluffy|golden"
    private static let verbs = "walking|running|standing|sitting|smiling|laughing|dancing|jumping|looking|holding|eating|drinking|reading|working|playing|flying|riding|cooking|singing|talking|waiting|posing|celebrating|praying|driving|swimming|climbing|hugging|waving|crying|sleeping|thinking|shopping|painting|writing"
    private static let colours = "red|blue|green|yellow|orange|purple|pink|golden|gold|silver|black and white|monochrome|teal|turquoise|crimson|maroon|beige|white|black|gray|grey|brown|navy|violet|magenta|cream|ivory|emerald|saffron"

    static let all: [SmartKind] = [
        SmartKind(id: "subject", name: "Person or subject", icon: "person.crop.circle", hex: "#E8832A",
                  hint: "Who or what the picture is about. Pick another, or attach your own picture.",
                  options: ["a young woman", "a young man", "an elderly man", "an elderly woman", "a child", "a happy family", "a couple", "a cat", "a dog", "a robot", "a product bottle"],
                  patterns: ["\\b(?:(?:a|an|the|one|two|three|\\d+) )?(?:(?:\(adjectives)|\\w+-haired) ){0,2}(?:\(people))s?\\b"]),
        SmartKind(id: "camera", name: "Camera angle", icon: "camera", hex: "#3B9BFF",
                  hint: "How the picture is taken: distance, angle and lens.",
                  options: ["close-up shot", "wide shot", "low angle shot", "high angle shot", "bird's-eye view", "eye-level shot", "over-the-shoulder shot", "side profile", "35mm lens", "85mm portrait lens", "shallow depth of field"],
                  patterns: ["\\b(?:extreme close-?up|close-?up|macro shot|wide(?:-angle)? shot|wide angle|medium shot|full[- ]body shot|long shot|aerial view|bird'?s[- ]eye view|drone shot|low[- ]angle(?: shot)?|high[- ]angle(?: shot)?|eye[- ]level(?: shot)?|dutch angle|over[- ]the[- ]shoulder(?: shot)?|side profile|front view|back view|top[- ]down(?: view)?|from (?:above|below|behind|the side)|point of view|pov|selfie|\\d{2,3} ?mm(?: lens)?|f/\\d(?:\\.\\d)?|fisheye|telephoto|portrait shot|shallow depth of field|bokeh)\\b"]),
        SmartKind(id: "situation", name: "Action or situation", icon: "figure.walk", hex: "#2FA866",
                  hint: "What is happening in the picture.",
                  options: ["walking", "smiling at the camera", "laughing", "dancing", "reading a book", "celebrating", "running", "sitting quietly", "looking away", "waving"],
                  patterns: ["\\b(?:\(verbs))\\b(?:\\s+(?!in\\b|at\\b|on\\b|inside\\b|outside\\b|near\\b|against\\b|and\\b|with\\b)[\\w'-]+){0,3}"]),
        SmartKind(id: "background", name: "Background or place", icon: "mountain.2", hex: "#14B8A6",
                  hint: "Where it happens, and what is behind.",
                  options: ["in a sunlit garden", "on a busy city street", "on a beach", "in a cozy living room", "in a modern studio", "against a plain white background", "in a forest", "in front of a palace", "in a snowy mountain village", "in a temple courtyard"],
                  patterns: ["\\b(?:against|in front of|with) (?:a |an |the )?[\\w' -]{2,30}(?:background|backdrop)\\b", "\\b(?:a |an |the )?[\\w'-]+(?: [\\w'-]+){0,2} (?:background|backdrop)\\b", "\\b(?:in|at|on|inside|outside|near|beside|under|beneath|in front of|behind) (?:a |an |the )(?!style\\b|mood\\b|way\\b)[\\w' -]{3,35}"]),
        SmartKind(id: "light", name: "Lighting", icon: "sun.max", hex: "#E8B923",
                  hint: "The kind of light on the scene.",
                  options: ["soft natural light", "golden hour light", "dramatic cinematic lighting", "studio lighting", "rim light", "neon lights", "candlelight", "backlit", "volumetric light", "high-key lighting"],
                  patterns: ["\\b(?:soft|natural|studio|rim|dramatic|cinematic|harsh|warm|cold|diffused|ambient|volumetric|neon|hard|low-key|high-key|low key|high key)[ -]light(?:ing|s)?\\b", "\\b(?:backlit|backlight(?:ing)?|candlelight|sunlight|moonlight|lamplight|firelight)\\b"]),
        SmartKind(id: "time", name: "Time and weather", icon: "cloud.sun", hex: "#5BA7E6",
                  hint: "Time of day, season or weather.",
                  options: ["at sunrise", "at golden hour", "at sunset", "at night", "on a rainy day", "on a foggy morning", "on a snowy evening", "in summer", "in autumn", "on a bright sunny day"],
                  patterns: ["\\b(?:at |during |on a |on an )?(?:sunrise|sunset|golden hour|blue hour|midnight|nighttime|night|noon|dawn|dusk|twilight|morning|evening|afternoon|rainy|snowy|foggy|misty|stormy|cloudy|sunny|overcast|winter|summer|autumn|spring|monsoon)(?: (?:day|morning|evening|night|afternoon|sky))?\\b"]),
        SmartKind(id: "style", name: "Style", icon: "paintpalette", hex: "#9B6BFF",
                  hint: "How it looks: photo, painting, anime, 3D and more.",
                  options: ["photorealistic", "cinematic", "anime style", "watercolor painting", "oil painting", "3D render", "pixel art", "pencil sketch", "vintage film photo", "minimalist illustration", "digital art"],
                  patterns: ["\\bin the style of [\\w' -]{2,30}", "\\b(?:photorealistic|hyper-?realistic|realistic|cinematic|anime|manga|watercolou?r(?: painting)?|oil painting|pencil sketch|sketch|3d render|pixel art|cartoon|illustration|digital art|concept art|vector art|minimalist|vintage|retro|cyberpunk|steampunk|surreal|impressionist|film noir|polaroid|documentary)\\b", "\\b[\\w-]+ style\\b"]),
        SmartKind(id: "mood", name: "Mood", icon: "face.smiling", hex: "#F0529C",
                  hint: "The feeling of the picture.",
                  options: ["joyful", "calm and peaceful", "mysterious", "romantic", "dramatic", "cozy", "nostalgic", "dreamy", "festive", "elegant", "energetic"],
                  patterns: ["\\b(?:happy|joyful|cheerful|sad|melancholic|moody|calm|peaceful|serene|tense|dramatic|mysterious|romantic|cozy|eerie|energetic|festive|nostalgic|dreamy|epic|playful|elegant|luxurious|majestic|warm|gentle)\\b(?: mood| feeling| atmosphere)?"]),
        SmartKind(id: "colour", name: "Colours", icon: "drop", hex: "#E5484D",
                  hint: "The main colours or palette.",
                  options: ["warm golden tones", "soft pastel colors", "vibrant colors", "black and white", "deep blue and gold", "earthy tones", "red and gold", "muted colors", "teal and orange"],
                  patterns: ["\\b[\\w-]+(?: and [\\w-]+)? (?:color|colour) (?:palette|scheme|theme)\\b", "\\b(?:(?:deep|dark|light|bright|pastel|vivid|soft|warm|cool) )?(?:\(colours))(?: and (?:\(colours)))? (?:tones?|palette|colou?rs?)\\b", "\\b(?:(?:deep|dark|light|bright|pastel|vivid|soft) )?(?:\(colours))\\b"]),
        SmartKind(id: "outfit", name: "Clothing", icon: "tshirt", hex: "#B07A4A",
                  hint: "What the person wears.",
                  options: ["wearing a red saree", "wearing a black suit", "wearing a white shirt and jeans", "wearing a traditional kurta", "wearing a summer dress", "wearing a leather jacket", "wearing a hoodie", "wearing a wedding outfit"],
                  patterns: ["\\b(?:wearing|dressed in|clad in)\\s+(?:a |an |the )?[\\w' -]{3,40}"]),
        SmartKind(id: "quality", name: "Quality and format", icon: "sparkles", hex: "#7C8AA5",
                  hint: "Detail, resolution and picture shape.",
                  options: ["4k", "ultra detailed", "sharp focus", "high resolution", "masterpiece", "--ar 16:9", "--ar 1:1", "--ar 9:16", "vertical 9:16", "square 1:1"],
                  patterns: ["(?:--ar|--aspect) \\d+:\\d+", "\\b(?:4k|8k|uhd|hd|ultra[- ]detailed|highly detailed|high[- ]resolution|sharp focus|masterpiece|best quality|\\d+:\\d+|square|vertical|horizontal)\\b"])
    ]

    private static let compiled: [(index: Int, regex: NSRegularExpression)] = {
        var list = [(index: Int, regex: NSRegularExpression)]()
        for (index, kind) in all.enumerated() {
            for pattern in kind.patterns {
                if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) { list.append((index, regex)) }
            }
        }
        return list
    }()

    /// Every changeable part of the prompt. Overlaps go to the longer match, so "wearing a red saree" stays one clothing part.
    static func hits(in text: String) -> [SmartHit] {
        let ns = text as NSString
        guard ns.length > 0, ns.length < 6000 else { return [] }
        var found = [(kind: Int, range: NSRange)]()
        for entry in compiled {
            for match in entry.regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) {
                var range = match.range
                while range.length > 0, let scalar = Unicode.Scalar(ns.character(at: range.location + range.length - 1)), " ,.;:!?".unicodeScalars.contains(scalar) { range.length -= 1 }
                if range.length >= 3 { found.append((entry.index, range)) }
            }
        }
        found.sort { ($0.range.length, -$0.range.location) > ($1.range.length, -$1.range.location) }
        var taken = [(kind: Int, range: NSRange)]()
        for item in found where !taken.contains(where: { NSIntersectionRange($0.range, item.range).length > 0 }) { taken.append(item) }
        return taken.sorted { $0.range.location < $1.range.location }
            .map { SmartHit(kind: all[$0.kind].id, range: $0.range, text: ns.substring(with: $0.range)) }
    }
}

// MARK: - Toggle (in the prompt box toolbar)

struct PromptSmartToggle: View {
    @AppStorage("keydoPromptSmartEdit") private var on = false
    var body: some View {
        Button { withAnimation(.easeInOut(duration: 0.15)) { on.toggle() } } label: {
            Label("Smart edit", systemImage: "wand.and.stars").font(ZervaFonts.text(12, .semibold)).lineLimit(1).fixedSize()
                .foregroundStyle(on ? Color(red: 0.1, green: 0.08, blue: 0.07) : Butter.coral)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(on ? Butter.coral : Butter.honey.opacity(0.55), in: Capsule())
        }
        .buttonStyle(.kdPress)
        .help(on ? "Smart edit is on: press to turn it off" : "Smart edit: find the parts of your prompt you can change (person, camera angle, background, light, style) and change them one by one")
    }
}

// MARK: - Panel

struct PromptSmartEditPanel: View {
    @Binding var text: String
    var attachPicture: () -> Void
    @AppStorage("keydoPromptSmartEdit") private var on = false
    @State private var hits = [SmartHit]()
    @State private var selKind = "subject"
    @State private var selOccurrence = 0
    @State private var custom = ""
    @State private var picked = false

    private var kinds: [SmartKind] { SmartPromptKinds.all }
    private func found(of kind: String) -> [SmartHit] { hits.filter { $0.kind == kind } }
    private var current: SmartKind { kinds.first { $0.id == selKind } ?? kinds[0] }
    private var currentHit: SmartHit? { let list = found(of: selKind); return list.indices.contains(selOccurrence) ? list[selOccurrence] : nil }

    var body: some View {
        if on {
            VStack(alignment: .leading, spacing: 8) {
                tabs
                preview
                detail
            }
            .padding(10)
            .background(Butter.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(current.color.opacity(0.5), lineWidth: 1))
            .onAppear { refresh() }
            .onChange(of: text) { _, _ in refresh() }
        }
    }

    private func refresh() {
        hits = SmartPromptKinds.hits(in: text)
        if !picked, let first = hits.first { selKind = first.kind; selOccurrence = 0 }
        let count = found(of: selKind).count
        if selOccurrence >= count { selOccurrence = max(0, count - 1) }
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(kinds) { kind in
                    let count = found(of: kind.id).count
                    let active = kind.id == selKind
                    Button { picked = true; selKind = kind.id; selOccurrence = 0; custom = "" } label: {
                        HStack(spacing: 5) {
                            Image(systemName: kind.icon).font(.system(size: 13, weight: .semibold))
                            if active { Text(kind.name).font(ZervaFonts.text(12, .semibold)) }
                            if count > 0 { Text("\(count)").font(ZervaFonts.text(10, .bold)).padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(kind.color.opacity(0.35))) }
                        }
                        .foregroundStyle(Butter.cocoa).opacity(count > 0 || active ? 1 : 0.55)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(kind.color.opacity(active ? 0.38 : 0.14)))
                        .overlay(Capsule().strokeBorder(kind.color.opacity(active ? 0.9 : 0.35), lineWidth: active ? 1.5 : 1))
                    }
                    .buttonStyle(.kdPress)
                    .help("\(kind.name): \(count > 0 ? "\(count) found in your prompt. " : "not in your prompt yet. ")\(kind.hint)")
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var preview: some View {
        SmartPromptPreview(text: text, hits: hits, selectedKind: selKind, selectedStart: currentHit?.range.location) { hit in
            picked = true
            selKind = hit.kind
            selOccurrence = found(of: hit.kind).firstIndex(where: { $0.range.location == hit.range.location }) ?? 0
        }
        .frame(height: 86)
        .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        .help("The coloured parts can be changed. Click one to change it.")
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: current.icon).foregroundStyle(current.color)
                Text(current.name).font(ZervaFonts.text(13, .bold)).foregroundStyle(Butter.cocoa)
                Text(current.hint).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                Spacer(minLength: 0)
            }
            let list = found(of: selKind)
            if list.isEmpty {
                Label("Not in your prompt yet. Pick one to add it.", systemImage: "plus.circle").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            } else {
                SmartFlow(spacing: 6) {
                    ForEach(Array(list.enumerated()), id: \.offset) { index, hit in
                        Button { picked = true; selOccurrence = index } label: {
                            Text(hit.text).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                                .padding(.horizontal, 9).padding(.vertical, 4)
                                .background(Capsule().fill(current.color.opacity(index == selOccurrence ? 0.4 : 0.14)))
                                .overlay(Capsule().strokeBorder(current.color.opacity(index == selOccurrence ? 1 : 0.4), lineWidth: index == selOccurrence ? 1.5 : 1))
                        }
                        .buttonStyle(.kdPress).help("Change this part")
                    }
                }
            }
            SmartFlow(spacing: 6) {
                ForEach(current.options, id: \.self) { option in
                    Button { apply(option) } label: {
                        Text(option).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa).lineLimit(1)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Capsule().fill(Butter.surface))
                            .overlay(Capsule().strokeBorder(current.color.opacity(0.55), lineWidth: 1))
                    }
                    .buttonStyle(.kdPress).help(currentHit == nil ? "Add “\(option)” to the prompt" : "Change the selected part to “\(option)”")
                }
                if current.id == "subject" {
                    Button { attachPicture() } label: {
                        Label("My picture", systemImage: "photo.badge.plus").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Capsule().fill(current.color.opacity(0.2)))
                            .overlay(Capsule().strokeBorder(current.color.opacity(0.8), lineWidth: 1))
                    }
                    .buttonStyle(.kdPress).help("Attach your own picture from your Mac to use instead of describing a person")
                }
            }
            HStack(spacing: 6) {
                TextField("Or type your own", text: $custom).textFieldStyle(.plain).font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(current.color.opacity(0.5), lineWidth: 1))
                    .onSubmit { applyCustom() }
                Button { applyCustom() } label: {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 0.1, green: 0.08, blue: 0.07))
                        .frame(width: 30, height: 28).background(Circle().fill(current.color))
                }
                .buttonStyle(.kdPress).disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
                .help(currentHit == nil ? "Add this to the prompt" : "Replace the selected part with this")
            }
        }
    }

    private func applyCustom() {
        let value = custom.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        apply(value)
        custom = ""
    }

    /// Replace the selected part, or add the choice at the end when this kind is not in the prompt yet.
    private func apply(_ value: String) {
        let ns = text as NSString
        if let hit = currentHit, hit.range.location + hit.range.length <= ns.length {
            text = ns.replacingCharacters(in: hit.range, with: value)
        } else {
            let base = text.trimmingCharacters(in: .whitespacesAndNewlines)
            text = base.isEmpty ? value : (base.hasSuffix(",") || base.hasSuffix(".") ? base + " " + value : base + ", " + value)
            picked = true
        }
    }
}

// MARK: - Coloured prompt (read only, click a coloured part)

private final class SmartTextView: NSTextView {
    var onTap: ((Int) -> Void)?
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let layout = layoutManager, let container = textContainer else { return }
        let adjusted = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layout.glyphIndex(for: adjusted, in: container)
        let rect = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        guard rect.insetBy(dx: -4, dy: -4).contains(adjusted) else { return }
        onTap?(layout.characterIndexForGlyph(at: glyph))
    }
    override func resetCursorRects() { addCursorRect(visibleRect, cursor: .pointingHand) }
}

struct SmartPromptPreview: NSViewRepresentable {
    var text: String
    var hits: [SmartHit]
    var selectedKind: String
    var selectedStart: Int?
    var onTap: (SmartHit) -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        let view = SmartTextView(frame: .zero)
        view.isEditable = false
        view.isSelectable = false
        view.drawsBackground = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.textContainerInset = NSSize(width: 8, height: 8)
        view.textContainer?.widthTracksTextView = true
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? SmartTextView else { return }
        let hitList = hits
        view.onTap = { index in
            if let hit = hitList.first(where: { NSLocationInRange(index, $0.range) }) { onTap(hit) }
        }
        let ink = NSColor(Butter.cocoa)
        let attributed = NSMutableAttributedString()
        if text.isEmpty {
            attributed.append(NSAttributedString(string: "Paste or type a prompt above. The parts you can change light up here.", attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(Butter.inkMuted)]))
        } else {
            attributed.append(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: ink]))
            let length = (text as NSString).length
            for hit in hitList where hit.range.location + hit.range.length <= length {
                guard let kind = SmartPromptKinds.all.first(where: { $0.id == hit.kind }) else { continue }
                let color = NSColor(kind.color)
                let sameKind = hit.kind == selectedKind
                let chosen = sameKind && hit.range.location == selectedStart
                attributed.addAttributes([.backgroundColor: color.withAlphaComponent(chosen ? 0.62 : (sameKind ? 0.38 : 0.18)),
                                          .font: NSFont.systemFont(ofSize: 14, weight: sameKind ? .semibold : .regular)], range: hit.range)
                if chosen { attributed.addAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue, .underlineColor: color], range: hit.range) }
            }
        }
        if view.attributedString() != attributed { view.textStorage?.setAttributedString(attributed) }
    }
}

// MARK: - Wrapping row

struct SmartFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        return arrange(width: width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (index, origin) in result.origins.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins = [CGPoint](), x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: min(width, widest), height: y + rowHeight), origins)
    }
}
