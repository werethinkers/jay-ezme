// Wish Studio, simple: what a layer is, the canvas where layers are dragged into place, and the small panel that
// makes a layer fixed or dynamic.
import SwiftUI
import AppKit

enum WishLayerKind {
    case variable, collection, shortcuts, function, text, image, logo

    @MainActor static func of(_ slot: TemplateSlot, app: WishApp) -> WishLayerKind {
        if slot.kind == .logo { return .logo }
        if WishShortcutLayer.subcategory(of: slot) != nil { return .shortcuts }
        if slot.kind == .image { return .image }
        let content = slot.content ?? ""
        if content.hasPrefix("{=") { return .function }
        if content.contains("{{") { return (app.field(slot.key)?.choices ?? []).isEmpty ? .variable : .collection }
        return .text
    }

    var symbol: String {
        switch self {
        case .variable: return "curlybraces"
        case .collection: return "list.bullet"
        case .shortcuts: return "text.quote"
        case .function: return "function"
        case .text: return "textformat"
        case .image: return "photo"
        case .logo: return "flag"
        }
    }

    /// One colour per kind of changing element, so they are told apart at a glance on the canvas and in the list. Fixed text and logos have none.
    var tint: Color? {
        switch self {
        case .variable: return Color(wishHex: "#E8832A")
        case .collection: return Color(wishHex: "#9B6BFF")
        case .shortcuts: return Color(wishHex: "#14B8A6")
        case .function: return Color(wishHex: "#3B9BFF")
        case .image: return Color(wishHex: "#F0529C")
        case .text, .logo: return nil
        }
    }

    var kindName: String {
        switch self {
        case .variable: return "Fill-in"
        case .collection: return "Choice"
        case .shortcuts: return "Shortcut"
        case .function: return "Live data"
        case .image: return "Picture"
        case .text: return "Text"
        case .logo: return "Logo"
        }
    }

    func isDynamic(_ slot: TemplateSlot) -> Bool {
        switch self {
        case .variable, .collection, .shortcuts, .function: return true
        case .image: return (slot.content ?? "").isEmpty
        case .text, .logo: return false
        }
    }
}

// MARK: - Canvas

/// The soft dotted floor the card sits on.
struct WishDotGrid: View {
    var body: some View {
        ZStack {
            WZ.bg
            Canvas { context, size in
                let step: CGFloat = 20
                var y: CGFloat = 10
                while y < size.height {
                    var x: CGFloat = 10
                    while x < size.width {
                        context.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)), with: .color(WZ.muted.opacity(0.2)))
                        x += step
                    }
                    y += step
                }
            }
        }
    }
}

struct WishCanvas: View {
    var template: ImageTemplate?
    var preview: NSImage?
    @Binding var selected: String?
    var onMove: (String, Double, Double) -> Void
    var onEnd: () -> Void
    /// Resize from a handle: id, centre x, centre y, width, height (all as fractions of the card).
    var onResize: (String, Double, Double, Double, Double) -> Void = { _, _, _, _, _ in }
    /// Colour and icon of a changing layer (nil for fixed ones).
    var tintFor: (TemplateSlot) -> (Color, String, String)? = { _ in nil }
    /// When the studio shows its own zoom menu it passes the level here (0 means fit the whole card) and hides the small zoom bar.
    var externalZoom: Binding<CGFloat>? = nil
    var showsZoomBar = true
    /// 1 = fitted (page width for a tall page, the whole card otherwise). Bigger zooms in; the canvas scrolls.
    @State private var ownZoom: CGFloat = 1
    private var zoom: CGFloat {
        get { externalZoom?.wrappedValue ?? ownZoom }
        nonmutating set { if let externalZoom { externalZoom.wrappedValue = newValue } else { ownZoom = newValue } }
    }
    @State private var origin: [String: CGPoint] = [:]
    /// Where a box being dragged is right now. Only this small view redraws while dragging; the studio is told once, on release.
    @State private var live: [String: CGPoint] = [:]
    @State private var sizeStart: [String: [Double]] = [:]
    private static let corners: [(Double, Double)] = [(-1, -1), (0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0)]

    private func handlePosition(_ slot: TemplateSlot, _ dir: (Double, Double), _ w: CGFloat, _ h: CGFloat) -> CGPoint {
        let radians = slot.angle * Double.pi / 180
        let halfW = Double(max(46, w * slot.w)) / 2 * dir.0, halfH = Double(max(28, h * slot.h)) / 2 * dir.1
        return CGPoint(x: Double(w * slot.cx) + halfW * cos(radians) - halfH * sin(radians),
                       y: Double(h * slot.cy) + halfW * sin(radians) + halfH * cos(radians))
    }

    /// The outlined, tinted box of one layer on the canvas (kept apart so the compiler can check the canvas quickly).
    private func slotBox(_ slot: TemplateSlot, _ boxW: CGFloat, _ boxH: CGFloat, _ h: CGFloat, _ dragging: Bool, _ tint: (Color, String, String)?) -> some View {
        let isSelected: Bool = slot.id == selected
        let edge: Color = isSelected ? WishSimpleTheme.accent : (tint?.0 ?? Color.clear)
        let wash: Color = dragging ? Color.white.opacity(0.22) : (isSelected ? Color.white.opacity(0.12) : (tint?.0.opacity(0.16) ?? Color.clear))
        return RoundedRectangle(cornerRadius: 5)
            .strokeBorder(edge, style: StrokeStyle(lineWidth: isSelected ? 1.6 : 1.3, dash: isSelected ? [4, 3] : []))
            .background(RoundedRectangle(cornerRadius: 5).fill(wash))
            .overlay(alignment: .topLeading) { slotBadge(tint) }
            .overlay { slotDragText(slot, h, dragging) }
            .frame(width: boxW, height: boxH)
    }

    @ViewBuilder private func slotBadge(_ tint: (Color, String, String)?) -> some View {
        if let tint {
            Image(systemName: tint.1).font(.system(size: 9, weight: .bold)).foregroundStyle(Color.white)
                .padding(3).background(Circle().fill(tint.0)).offset(x: -4, y: -9).allowsHitTesting(false)
        }
    }

    @ViewBuilder private func slotDragText(_ slot: TemplateSlot, _ h: CGFloat, _ dragging: Bool) -> some View {
        if dragging && slot.kind == .text {
            Text(slot.sample).font(.custom(slot.fontName, size: max(9, h * slot.fontSize * 0.9))).foregroundStyle(Color(wishHex: slot.colorHex))
                .multilineTextAlignment(.center).minimumScaleFactor(0.3).lineLimit(4).padding(2).allowsHitTesting(false)
        }
    }

    var body: some View {
        ZStack {
            WishDotGrid()
            if let template, let preview {
                GeometryReader { geo in
                    let aspect = CGFloat(template.pixelWidth) / CGFloat(max(1, template.pixelHeight))
                    let fitBoth = max(50, min(geo.size.width - 32, (geo.size.height - 32) * aspect))
                    let base = aspect < 0.9 ? max(50, geo.size.width - 32) : fitBoth
                    let shown: CGFloat = zoom <= 0 ? fitBoth / base : zoom
                    let w = base * shown, h = w / aspect
                    ScrollView([.horizontal, .vertical]) {
                    ZStack {
                    ZStack(alignment: .topLeading) {
                        Image(nsImage: preview).resizable().interpolation(.high).frame(width: w, height: h)
                            .overlay(Rectangle().stroke(WZ.goldLine, lineWidth: 1)).shadow(color: .black.opacity(0.16), radius: 16, y: 6)
                            .onTapGesture { selected = nil }
                        ForEach(template.slots) { slot in
                            let boxW = max(46, w * slot.w), boxH = max(28, h * slot.h)
                            let dragging = live[slot.id] != nil
                            let spot = live[slot.id] ?? CGPoint(x: slot.cx, y: slot.cy)
                            let tint = tintFor(slot)
                            slotBox(slot, boxW, boxH, h, dragging, tint)
                                .contentShape(Rectangle())
                                .rotationEffect(.degrees(slot.angle))
                                .position(x: w * spot.x, y: h * spot.y)
                                .gesture(
                                    DragGesture(minimumDistance: 1, coordinateSpace: .named("wishCanvas"))
                                        .onChanged { value in
                                            if selected != slot.id { selected = slot.id }
                                            let start = origin[slot.id] ?? CGPoint(x: slot.cx, y: slot.cy)
                                            origin[slot.id] = start
                                            live[slot.id] = CGPoint(x: min(0.98, max(0.02, start.x + value.translation.width / w)),
                                                                    y: min(0.98, max(0.02, start.y + value.translation.height / h)))
                                        }
                                        .onEnded { _ in
                                            if let end = live[slot.id] { onMove(slot.id, Double(end.x), Double(end.y)) }
                                            origin[slot.id] = nil; live[slot.id] = nil; onEnd()
                                        }
                                )
                                .onTapGesture { selected = slot.id }
                        }
                        if let picked = template.slots.first(where: { $0.id == selected }) {
                            let chosen = { () -> TemplateSlot in var copy = picked; if let spot = live[picked.id] { copy.cx = Double(spot.x); copy.cy = Double(spot.y) }; return copy }()
                            ForEach(0..<Self.corners.count, id: \.self) { number in
                                let dir = Self.corners[number]
                                Circle().fill(Butter.surface).overlay(Circle().strokeBorder(WishSimpleTheme.accent, lineWidth: 2)).frame(width: 12, height: 12)
                                    .contentShape(Rectangle().inset(by: -6))
                                    .position(handlePosition(chosen, dir, w, h))
                                    .gesture(
                                        DragGesture(minimumDistance: 0, coordinateSpace: .named("wishCanvas"))
                                            .onChanged { value in
                                                let start = sizeStart[chosen.id] ?? [chosen.cx, chosen.cy, max(46 / Double(w), chosen.w), max(28 / Double(h), chosen.h)]
                                                sizeStart[chosen.id] = start
                                                let radians = chosen.angle * Double.pi / 180
                                                let cosA = cos(radians), sinA = sin(radians)
                                                let dx = Double(value.translation.width), dy = Double(value.translation.height)
                                                let localX = dx * cosA + dy * sinA, localY = -dx * sinA + dy * cosA
                                                let startW = start[2] * Double(w), startH = start[3] * Double(h)
                                                let newW = max(0.06 * Double(w), startW + dir.0 * localX)
                                                let newH = max(0.04 * Double(h), startH + dir.1 * localY)
                                                let shiftX = dir.0 * (newW - startW) / 2, shiftY = dir.1 * (newH - startH) / 2
                                                onResize(chosen.id, start[0] + (shiftX * cosA - shiftY * sinA) / Double(w), start[1] + (shiftX * sinA + shiftY * cosA) / Double(h), newW / Double(w), newH / Double(h))
                                            }
                                            .onEnded { _ in sizeStart[chosen.id] = nil; onEnd() }
                                    )
                            }
                        }
                    }
                    .coordinateSpace(name: "wishCanvas")
                    .frame(width: w, height: h)
                    }
                    .frame(width: max(geo.size.width, w + 32), height: max(geo.size.height, h + 32))
                    }
                    .overlay(alignment: .topTrailing) { if showsZoomBar { zoomBar(fitScale: fitBoth / base) } }
                }
            } else {
                Text("Choose a background in step 1.").font(ZervaFonts.text(13)).foregroundStyle(WishSimpleTheme.muted)
            }
        }
        .frame(minHeight: 420, maxHeight: .infinity)
    }

    /// Zoom icons over the canvas: out, the level (click for fit), in, and fit the whole page.
    private func zoomBar(fitScale: CGFloat) -> some View {
        HStack(spacing: 2) {
            zoomButton("minus.magnifyingglass", "Zoom out") { zoom = max(0.4, (zoom - 0.25).rounded(toNearest: 0.05)) }
            Text("\(Int((zoom * 100).rounded()))%").font(ZervaFonts.text(11, .semibold)).frame(minWidth: 40)
            zoomButton("plus.magnifyingglass", "Zoom in") { zoom = min(4, zoom + 0.25) }
            zoomButton("arrow.up.left.and.arrow.down.right", "Fit the whole page") { zoom = fitScale }
            zoomButton("textformat.size", "Readable size: page width") { zoom = 1 }
        }
        .padding(4).background(Capsule().fill(WZ.panel.opacity(0.92))).overlay(Capsule().strokeBorder(WZ.goldLine, lineWidth: 1))
        .foregroundStyle(WZ.text).padding(10)
    }

    private func zoomButton(_ symbol: String, _ tip: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 28, height: 26).contentShape(Rectangle()) }
            .buttonStyle(.kdPress).help(tip)
    }
}

private extension CGFloat {
    func rounded(toNearest step: CGFloat) -> CGFloat { (self / step).rounded() * step }
}

// MARK: - One layer

struct WishLayerProperties: View {
    @ObservedObject var model: WishStudioModel
    var slotID: String
    @Binding var template: ImageTemplate
    var onRemoved: () -> Void
    /// The studio's side panel shows the look (style) and the words (content) on two tabs; elsewhere everything is shown.
    enum Part { case all, content, style }
    var part: Part = .all
    @State private var nameDraft = ""
    @State private var size = 0.06
    @State private var optionsDraft = ""
    @State private var message = ""
    @State private var mustFill = false

    private var index: Int? { template.slots.firstIndex { $0.id == slotID } }
    private var slot: TemplateSlot? { index.map { template.slots[$0] } }
    private var kind: WishLayerKind { slot.map { WishLayerKind.of($0, app: model.app) } ?? .text }

    private let inks = ["#26221F", "#FFFFFF", "#A9402D", "#C2415D", "#E9B949", "#3A654E", "#1B2A5C", "#7B52B8"]

    var body: some View {
        if let slot {
            VStack(alignment: .leading, spacing: 12) {
                if part != .style {
                    HStack {
                        Text("Layer").font(ZervaFonts.text(13, .semibold))
                        Spacer()
                        Button("Remove") { remove() }.buttonStyle(.kdPress).foregroundStyle(WishSimpleTheme.accent).font(ZervaFonts.text(12))
                    }
                }
                if kind != .function && kind != .logo && kind != .shortcuts { modeSwitch(slot) }
                if part != .style {
                Text(explanation(slot)).font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted)
                labelled("Name") {
                    TextField("name", text: $nameDraft).textFieldStyle(.kdField).onSubmit { rename() }
                }
                valueEditor(slot)
                if (kind == .variable || kind == .collection || kind == .shortcuts || (kind == .image && kind.isDynamic(slot))) {
                    Toggle("Required: a card cannot be made without it", isOn: Binding(get: { mustFill }, set: { value in
                        mustFill = value
                        WishLayerOps.setRequired(value, key: slot.key, model: model)
                    })).toggleStyle(.checkbox).font(ZervaFonts.text(12))
                }
                }
                if part != .content && slot.kind == .text {
                    labelled("Text size") {
                        KDSlider(value: $size, in: 0.02...0.16, onEditingChanged: { editing in
                            if !editing, let i = index { template.slots[i].fontSize = size }
                        })
                    }
                    labelled("Box width: \(Int((slot.w * 100).rounded()))% of the card") {
                        KDSlider(value: Binding(get: { slot.w }, set: { if let i = index { template.slots[i].w = min(1, max(0.1, $0)) } }), in: 0.1...1)
                    }
                    labelled("Box height: \(Int((slot.h * 100).rounded()))% of the card") {
                        KDSlider(value: Binding(get: { slot.h }, set: { if let i = index { template.slots[i].h = min(1, max(0.04, $0)) } }), in: 0.04...1)
                    }
                    labelled("Font") {
                        Picker("", selection: Binding(get: { slot.fontName }, set: { if let i = index { template.slots[i].fontName = $0 } })) {
                            ForEach((TemplateFonts.all.contains(slot.fontName) ? TemplateFonts.all : [slot.fontName] + TemplateFonts.all), id: \.self) { name in
                                Text(name).font(.custom(name, size: 13)).tag(name)
                            }
                        }.labelsHidden()
                    }
                    labelled("Angle") {
                        HStack(spacing: 6) {
                            KDSlider(value: Binding(get: { slot.angle }, set: { if let i = index { template.slots[i].angle = (($0 / 5).rounded() * 5) } }), in: -180...180)
                            Text("\(Int(slot.angle))\u{00B0}").font(.system(size: 12, design: .monospaced)).frame(width: 44, alignment: .trailing)
                            Button("0\u{00B0}") { if let i = index { template.slots[i].angle = 0 } }.buttonStyle(.kdBordered).controlSize(.small)
                            Button("\u{2212}15") { if let i = index { template.slots[i].angle = max(-180, slot.angle - 15) } }.buttonStyle(.kdBordered).controlSize(.small)
                            Button("+15") { if let i = index { template.slots[i].angle = min(180, slot.angle + 15) } }.buttonStyle(.kdBordered).controlSize(.small)
                        }
                    }
                    labelled("Colour") {
                        HStack(spacing: 6) {
                            ForEach(inks, id: \.self) { hex in
                                Button { if let i = index { template.slots[i].colorHex = hex } } label: {
                                    Circle().fill(Color(wishHex: hex)).frame(width: 20, height: 20)
                                        .overlay(Circle().strokeBorder(hex.caseInsensitiveCompare(slot.colorHex) == .orderedSame ? WishSimpleTheme.accent : Color.black.opacity(0.2), lineWidth: hex.caseInsensitiveCompare(slot.colorHex) == .orderedSame ? 2 : 1))
                                }.buttonStyle(.kdPress)
                            }
                        }
                    }
                    labelled("Alignment") {
                        HStack(spacing: 4) {
                            ForEach(["left", "center", "right"], id: \.self) { side in
                                Button { if let i = index { template.slots[i].align = side } } label: {
                                    Image(systemName: side == "left" ? "text.alignleft" : (side == "center" ? "text.aligncenter" : "text.alignright"))
                                        .font(.system(size: 13, weight: .medium)).foregroundStyle(WZ.text)
                                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                                        .background(RoundedRectangle(cornerRadius: 7).fill(slot.align == side ? WishSimpleTheme.accent.opacity(0.2) : Color.clear))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.kdPress)
                            }
                        }
                        .padding(2).background(RoundedRectangle(cornerRadius: 9).fill(WZ.panel2))
                    }
                    Toggle("Bold", isOn: Binding(get: { slot.bold }, set: { if let i = index { template.slots[i].bold = $0 } })).toggleStyle(.checkbox).font(ZervaFonts.text(12))
                } else if part != .content {
                    labelled("Box width: \(Int((slot.w * 100).rounded()))% of the card") {
                        KDSlider(value: Binding(get: { slot.w }, set: { if let i = index { template.slots[i].w = min(1, max(0.05, $0)) } }), in: 0.05...1)
                    }
                    labelled("Box height: \(Int((slot.h * 100).rounded()))% of the card") {
                        KDSlider(value: Binding(get: { slot.h }, set: { if let i = index { template.slots[i].h = min(1, max(0.03, $0)) } }), in: 0.03...1)
                    }
                    Text("You can also drag the corners on the card.").font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted)
                }
                if !message.isEmpty { Text(message).font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted) }
            }
            .onAppear { load() }
            .onChange(of: slotID) { _, _ in load() }
        }
    }

    private func load() {
        guard let slot else { return }
        nameDraft = slot.key
        size = slot.fontSize > 0 ? slot.fontSize : 0.06
        optionsDraft = (model.app.field(slot.key)?.choices ?? []).joined(separator: ", ")
        mustFill = WishLayerOps.isRequired(key: slot.key, model: model)
        message = ""
    }

    private func explanation(_ slot: TemplateSlot) -> String {
        switch kind {
        case .variable: return "Dynamic: whoever makes a card types this each time."
        case .collection: return "Dynamic: whoever makes a card chooses one of your options."
        case .shortcuts: return "Dynamic: whoever makes a card types or picks a shortcut (like SS1) and its full text fills this box, made smaller to fit."
        case .function: return "Calculated for you each time the card is made."
        case .text: return "Fixed: saved once with the template."
        case .image: return kind.isDynamic(slot) ? "Dynamic: a picture is added each time." : "Fixed: the same picture on every card."
        case .logo: return "Your logo, the same on every card."
        }
    }

    private func labelled<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(ZervaFonts.text(11, .semibold)).foregroundStyle(WishSimpleTheme.muted)
            content()
        }
    }

    private func modeSwitch(_ slot: TemplateSlot) -> some View {
        let isDyn = kind.isDynamic(slot)
        return HStack(spacing: 0) {
            ForEach(["Fixed", "Dynamic"], id: \.self) { title in
                let on = (title == "Dynamic") == isDyn
                Button { if !on { title == "Dynamic" ? makeDynamic() : makeFixed() } } label: {
                    Text(title).font(ZervaFonts.text(12, .semibold)).frame(maxWidth: .infinity).padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 6).fill(on ? WishSimpleTheme.accent : Color.clear))
                        .foregroundStyle(on ? WZ.ink : WishSimpleTheme.ink)
                }.buttonStyle(.kdPress)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8).fill(Butter.surface.opacity(0.08)))
    }

    // MARK: Values

    @ViewBuilder private func valueEditor(_ slot: TemplateSlot) -> some View {
        switch kind {
        case .text:
            labelled("Saved text") {
                TextField("Your text", text: Binding(get: { slot.content ?? slot.sample }, set: { value in
                    if let i = index { template.slots[i].content = value; template.slots[i].sample = value }
                })).textFieldStyle(.kdField)
            }
        case .variable:
            labelled("Example shown while designing") {
                TextField("Emma", text: Binding(get: { slot.sample }, set: { value in
                    if let i = index { template.slots[i].sample = value; setPlaceholder(slot.key, value) }
                })).textFieldStyle(.kdField)
            }
        case .collection:
            labelled("Options, separated by commas") {
                TextField("Option A, Option B", text: $optionsDraft).textFieldStyle(.kdField).onSubmit { applyOptions() }
                Button("Save options") { applyOptions() }.buttonStyle(SimpleQuietMini())
            }
        case .shortcuts:
            labelled("Shortcuts SubCategory") {
                WishShortcutsMenu(onPick: { changeSubcategory($0) }) {
                    Label(WishShortcutLayer.subcategory(of: slot) ?? "Choose", systemImage: "text.quote")
                        .font(ZervaFonts.text(12, .semibold)).padding(.horizontal, 10).padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7).fill(WishSimpleTheme.white))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(WishSimpleTheme.line, lineWidth: 1))
                }
                .fixedSize()
                if let sub = WishShortcutLayer.subcategory(of: slot) {
                    let keys = WishPick.clips(in: sub).prefix(4).map { WishShortcutLayer.typedKey($0) }.joined(separator: ", ")
                    Text("\(WishPick.clips(in: sub).count) shortcuts here\(keys.isEmpty ? "" : ", like " + keys). Any of them works in this box.")
                        .font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted)
                }
            }
        case .function:
            labelled("What it works out") {
                Picker("", selection: Binding(get: { functionChoice(slot) }, set: { setFunction($0) })) {
                    Text("Today's date").tag("date")
                    Text("Time now").tag("time")
                    Text("Good morning, afternoon or evening").tag("greeting")
                    ForEach(askedNames(excluding: slot.key), id: \.self) { name in Text("CAPITALS of \(name)").tag("upper:" + name) }
                }.labelsHidden()
            }
        case .image:
            if !kind.isDynamic(slot) {
                Button { uploadPicture() } label: { Label("Choose the picture", systemImage: "photo") }.buttonStyle(SimpleQuietMini())
            }
        case .logo:
            Button { uploadLogo() } label: { Label("Upload your logo", systemImage: "flag") }.buttonStyle(SimpleQuietMini())
        }
    }

    private func askedNames(excluding key: String) -> [String] {
        template.slots.compactMap { other -> String? in
            guard other.id != slotID, let content = other.content, content.contains("{{") else { return nil }
            return other.key
        }
    }

    private func functionChoice(_ slot: TemplateSlot) -> String {
        let content = (slot.content ?? "").lowercased()
        if content.contains("time") { return "time" }
        if content.contains("greeting") { return "greeting" }
        if content.contains("upper("), let open = content.firstIndex(of: "("), let close = content.firstIndex(of: ")") {
            return "upper:" + String(content[content.index(after: open)..<close])
        }
        return "date"
    }

    private func setFunction(_ choice: String) {
        guard let i = index else { return }
        let formatter = DateFormatter()
        switch choice {
        case "time":
            formatter.timeStyle = .short
            template.slots[i].content = "{=Time}"; template.slots[i].sample = formatter.string(from: Date())
        case "greeting":
            template.slots[i].content = "{=GREETING()}"; template.slots[i].sample = "Good morning"
        default:
            if choice.hasPrefix("upper:") {
                let name = String(choice.dropFirst(6))
                template.slots[i].content = "{=UPPER(\(name))}"
                template.slots[i].sample = (template.slots.first { $0.key == name }?.sample ?? name).uppercased()
            } else {
                formatter.dateStyle = .medium
                template.slots[i].content = "{=Date}"; template.slots[i].sample = formatter.string(from: Date())
            }
        }
    }

    // MARK: Changes

    private func setPlaceholder(_ key: String, _ value: String) {
        var app = model.app
        guard let at = app.fields.firstIndex(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame }) else { return }
        app.fields[at].placeholder = value
        model.store.updateApp(app)
    }

    private func applyOptions() {
        guard let slot, let i = index else { return }
        let options = optionsDraft.split(whereSeparator: { $0 == "," || $0 == "\n" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !options.isEmpty else { message = "Add at least one option."; return }
        var app = model.app
        if let at = app.fields.firstIndex(where: { $0.key.caseInsensitiveCompare(slot.key) == .orderedSame }) { app.fields[at].choices = options }
        else { var field = WishField(key: slot.key, label: slot.key.prefix(1).uppercased() + slot.key.dropFirst()); field.choices = options; app.fields.append(field) }
        model.store.updateApp(app)
        template.slots[i].sample = options[0]
        message = "Options saved."
    }

    private func changeSubcategory(_ name: String) {
        guard let slot, let i = index else { return }
        template.slots[i].content = WishShortcutLayer.token(name, key: slot.key)
        template.slots[i].sample = WishPick.clips(in: name).first?.text ?? slot.sample
        setPlaceholder(slot.key, WishPick.clips(in: name).first.map { WishShortcutLayer.typedKey($0) } ?? "ss1")
        message = "Now using \(name)."
    }

    private func makeFixed() {
        guard slot != nil else { return }
        if kind == .image { uploadPicture(); return }
        var page = template
        WishLayerOps.makeFixed(&page, slotID: slotID, model: model)
        template = page
        load()
    }

    private func makeDynamic() {
        guard slot != nil else { return }
        var page = template
        WishLayerOps.makeDynamic(&page, slotID: slotID, model: model)
        template = page
        load()
    }

    private func rename() {
        var page = template
        if let error = WishLayerOps.rename(&page, slotID: slotID, to: nameDraft, model: model) { message = error; return }
        template = page
        load()
    }

    private func remove() {
        var page = template
        WishLayerOps.remove(&page, slotID: slotID, model: model)
        template = page
        onRemoved()
    }

    private func uploadPicture() {
        guard let i = index, let image = TemplateDialogs.openImage(title: "Choose a picture"), let data = TemplateImages.png(image) else { return }
        let file = "pic-" + String(UUID().uuidString.prefix(8)) + ".png"
        let url = TemplateStore.shared.logoURL(file)
        guard (try? data.write(to: url, options: .atomic)) != nil else { message = "Could not save the picture."; return }
        template.slots[i].content = url.path
    }

    private func uploadLogo() {
        guard let i = index, let image = TemplateDialogs.openImage(title: "Choose your logo"), let data = TemplateImages.png(image) else { return }
        let file = "logo-" + String(UUID().uuidString.prefix(8)) + ".png"
        guard (try? data.write(to: TemplateStore.shared.logoURL(file), options: .atomic)) != nil else { message = "Could not save the logo."; return }
        template.slots[i].logo = "file:" + file
    }
}

private struct SimpleQuietMini: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(ZervaFonts.text(12, .semibold)).foregroundStyle(WishSimpleTheme.ink)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(WishSimpleTheme.white.opacity(configuration.isPressed ? 0.7 : 1)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(WishSimpleTheme.line, lineWidth: 1))
            .kdSquash(configuration.isPressed)
    }
}

// MARK: - Changes to a layer, also used by voice commands

@MainActor enum WishLayerOps {
    static func label(_ key: String) -> String { key.prefix(1).uppercased() + key.dropFirst() }

    static func makeFixed(_ page: inout ImageTemplate, slotID: String, model: WishStudioModel) {
        guard let i = page.slots.firstIndex(where: { $0.id == slotID }), page.slots[i].kind == .text else { return }
        var app = model.app
        let key = page.slots[i].key
        let first = app.field(key)?.choices?.first
        let value = first ?? (page.slots[i].sample.isEmpty ? "Your text" : page.slots[i].sample)
        page.slots[i].content = value
        page.slots[i].sample = value
        app.fields.removeAll { $0.key.caseInsensitiveCompare(key) == .orderedSame }
        model.store.updateApp(app)
        setRequired(false, key: key, model: model)
    }

    static func makeDynamic(_ page: inout ImageTemplate, slotID: String, model: WishStudioModel) {
        guard let i = page.slots.firstIndex(where: { $0.id == slotID }) else { return }
        if page.slots[i].kind == .image { page.slots[i].content = nil; return }
        guard page.slots[i].kind == .text else { return }
        var app = model.app
        let key = page.slots[i].key
        page.slots[i].content = "{{\(key)}}"
        if app.field(key) == nil {
            var field = WishField(key: key, label: label(key))
            field.placeholder = page.slots[i].sample
            app.fields.append(field)
            model.store.updateApp(app)
        }
    }

    /// Returns a message when the name cannot be used.
    static func rename(_ page: inout ImageTemplate, slotID: String, to name: String, model: WishStudioModel) -> String? {
        guard let i = page.slots.firstIndex(where: { $0.id == slotID }) else { return nil }
        let old = page.slots[i].key
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "-")
        guard !clean.isEmpty, clean != old else { return nil }
        if page.slots.contains(where: { $0.id != slotID && $0.key.caseInsensitiveCompare(clean) == .orderedSame }) { return "Another layer already has that name." }
        var app = model.app
        if let at = app.fields.firstIndex(where: { $0.key.caseInsensitiveCompare(old) == .orderedSame }) {
            app.fields[at].key = clean
            app.fields[at].label = label(clean)
            model.store.updateApp(app)
        }
        let wasRequired = isRequired(key: old, model: model)
        if let content = page.slots[i].content, content.contains("{{\(old)}}") { page.slots[i].content = content.replacingOccurrences(of: "{{\(old)}}", with: "{{\(clean)}}") }
        if let sub = WishShortcutLayer.subcategory(of: page.slots[i]) { page.slots[i].content = WishShortcutLayer.token(sub, key: clean) }
        page.slots[i].key = clean
        if wasRequired { setRequired(false, key: old, model: model); setRequired(true, key: clean, model: model) }
        return nil
    }

    static func remove(_ page: inout ImageTemplate, slotID: String, model: WishStudioModel) {
        guard let slot = page.slots.first(where: { $0.id == slotID }) else { return }
        var app = model.app
        app.fields.removeAll { $0.key.caseInsensitiveCompare(slot.key) == .orderedSame }
        model.store.updateApp(app)
        setRequired(false, key: slot.key, model: model)
        page.slots.removeAll { $0.id == slotID }
    }

    static func isRequired(key: String, model: WishStudioModel) -> Bool {
        guard let id = WishAppLink.designID(model), let design = AppDesignStore.shared.design(id: id) else { return false }
        return DesignDataType.isRequired(key, in: design.variables)
    }

    /// By default nothing is required.
    static func setRequired(_ on: Bool, key: String, model: WishStudioModel) {
        guard let id = WishAppLink.designID(model), var design = AppDesignStore.shared.design(id: id) else { return }
        let name = DesignDataType.requiredKey(key)
        if on { design.variables[name] = "1" } else { design.variables[name] = nil }
        AppDesignStore.shared.save(design)
    }
}
