// New app, step by step: 1 pick or upload a background (a logo spot is already on it), 2 add the boxes (variables,
// collections, functions, pictures, text) by hand, by voice or by a sentence, and let AI tidy the positions,
// 3 name the app, choose its command word and say which boxes are mandatory.
import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Kinds of app

enum WizardKind: String, CaseIterable, Identifiable {
    case blank, invoice, birthday, card, invitation, quotation
    var id: String { rawValue }

    var title: String {
        switch self {
        case .invoice: return "Invoice"
        case .birthday: return "Birthday wish"
        case .card: return "Visiting card"
        case .invitation: return "Invitation"
        case .quotation: return "Quotation"
        case .blank: return "Blank"
        }
    }

    var symbol: String {
        switch self {
        case .invoice: return "doc.text.fill"
        case .birthday: return "birthday.cake.fill"
        case .card: return "person.crop.rectangle.fill"
        case .invitation: return "envelope.open.fill"
        case .quotation: return "indianrupeesign.square.fill"
        case .blank: return "doc"
        }
    }

    var detail: String {
        switch self {
        case .invoice: return "A4. Logo top left."
        case .birthday: return "Square. Logo on top."
        case .card: return "Wide card. Logo left."
        case .invitation: return "Tall card. Logo on top."
        case .quotation: return "A4. Logo top right."
        case .blank: return "A4. Logo top left."
        }
    }

    var size: (Int, Int) {
        switch self {
        case .invoice, .quotation, .blank: return (1654, 2339)
        case .birthday: return (1080, 1080)
        case .card: return (1050, 600)
        case .invitation: return (1240, 1754)
        }
    }

    var background: String {
        switch self {
        case .invoice, .quotation, .blank: return "#FFFFFF"
        case .birthday: return "#FFF1E6"
        case .card: return "#F8EFE1"
        case .invitation: return "#FBF3E4"
        }
    }

    /// The default logo spot: centre x, centre y and width as a fraction of the page.
    var logoSpot: (cx: Double, cy: Double, w: Double) {
        switch self {
        case .invoice, .blank: return (0.14, 0.07, 0.14)
        case .quotation: return (0.86, 0.07, 0.14)
        case .birthday: return (0.5, 0.1, 0.16)
        case .invitation: return (0.5, 0.09, 0.16)
        case .card: return (0.14, 0.2, 0.16)
        }
    }

    /// Boxes people usually want on this kind of page.
    var suggested: [(String, DesignDataType)] {
        switch self {
        case .invoice: return [("customer", .text), ("date", .date), ("amount", .currency), ("phone", .phone)]
        case .birthday: return [("name", .text), ("date", .date)]
        case .card: return [("name", .text), ("phone", .phone), ("email", .email)]
        case .invitation: return [("guest", .text), ("date", .date), ("time", .time)]
        case .quotation: return [("client", .text), ("date", .date), ("amount", .currency)]
        case .blank: return []
        }
    }
}

enum WizardElementKind: String, CaseIterable, Identifiable {
    case variable, collection, function, picture, text
    var id: String { rawValue }
    var title: String {
        switch self {
        case .variable: return "Variable"
        case .collection: return "Collection"
        case .function: return "Function"
        case .picture: return "Picture"
        case .text: return "Text"
        }
    }
    var symbol: String {
        switch self {
        case .variable: return "curlybraces"
        case .collection: return "books.vertical"
        case .function: return "function"
        case .picture: return "photo"
        case .text: return "textformat"
        }
    }
}

struct WizardElement: Identifiable, Equatable {
    var id = UUID().uuidString
    var kind: WizardElementKind
    var name: String
    var type: DesignDataType = .text
    var required = false
    var category = ""
    var sub = ""
    var field = "name"
    var defaultValue = ""
    /// Fixed: the ready value or media is printed on the page and the form never asks for it.
    var fixed = false
    /// Fonts and colours chosen by AI or the person. Empty keeps the page defaults.
    var style = WizardStyle()
    var formula = ""
    var text = ""
    var cx = 0.5, cy = 0.5, w = 0.7, h = 0.07

    @MainActor var isMediaCollection: Bool { kind == .collection && !sub.isEmpty && MediaFinder.isMediaCollection(sub) }
    /// The key apps and the form know this box by.
    var fieldKey: String { kind == .collection && !sub.isEmpty ? TemplateFill.normal(sub) : TemplateFill.normal(name) }
    var needsChoice: Bool { (kind == .collection && sub.isEmpty) || (kind == .function && formula.isEmpty) }
}

// MARK: - Turning elements into boxes

@MainActor enum WizardBuilder {
    static func slot(for e: WizardElement) -> TemplateSlot {
        var slot: TemplateSlot
        if e.fixed, e.kind != .function, e.kind != .text, !e.defaultValue.isEmpty {
            let media = e.kind == .picture || e.isMediaCollection
            slot = TemplateSlot(key: e.kind == .collection && !e.sub.isEmpty ? e.sub : e.name, kind: media ? .image : .text)
            if media { slot.content = e.defaultValue; slot.sample = "" }
            else if e.kind == .variable { slot.content = e.defaultValue; slot.sample = e.defaultValue }
            else { slot.content = "{{shortcut:\(e.defaultValue)}}"; slot.sample = e.defaultValue }
            slot.cx = e.cx; slot.cy = e.cy; slot.w = e.w; slot.h = e.h
            e.style.apply(to: &slot)
            return slot
        }
        switch e.kind {
        case .variable:
            slot = TemplateSlot(key: e.name, kind: .text)
            slot.content = "{{\(e.name)}}"
            slot.sample = e.defaultValue.isEmpty ? e.type.example : e.defaultValue
        case .collection:
            if e.isMediaCollection {
                slot = TemplateSlot(key: e.sub, kind: .image)
                slot.sample = ""
            } else {
                slot = TemplateSlot(key: e.name, kind: .text)
                var token = DesignElementTokens.refine("{{wish:\(e.sub)}}")
                if token.hasPrefix("{{@"), e.field != "name" { token = "{{@\(e.sub)/$\(TemplateFill.normal(e.sub))/\(e.field)}}" }
                slot.content = e.sub.isEmpty ? nil : token
                slot.sample = e.defaultValue.isEmpty ? (e.sub.isEmpty ? "Choose a collection" : e.sub) : e.defaultValue
            }
        case .function:
            slot = TemplateSlot(key: e.name, kind: .text)
            slot.content = e.formula.isEmpty ? nil : e.formula
            slot.sample = e.formula.isEmpty ? "Function" : "Live value"
        case .picture:
            slot = TemplateSlot(key: e.name, kind: .image)
            slot.sample = ""
        case .text:
            slot = TemplateSlot(key: e.name, kind: .text)
            slot.content = e.text.isEmpty ? nil : e.text
            slot.sample = e.text.isEmpty ? "Your text" : e.text
        }
        slot.cx = e.cx; slot.cy = e.cy; slot.w = e.w; slot.h = e.h
        e.style.apply(to: &slot)
        return slot
    }

    /// The starting values and the hidden type and mandatory marks the app needs.
    static func variables(for elements: [WizardElement]) -> [String: String] {
        var vars: [String: String] = [:]
        for e in elements {
            if e.fixed, e.kind != .function, e.kind != .text, !e.defaultValue.isEmpty { continue }
            switch e.kind {
            case .variable:
                vars[e.name] = e.defaultValue
                DesignDataType.set(e.type, for: e.name, in: &vars)
            case .collection, .picture:
                if !e.defaultValue.isEmpty { vars[e.fieldKey] = e.defaultValue }
            default: break
            }
            if e.required, e.kind != .function, e.kind != .text { vars[DesignDataType.requiredKey(e.kind == .variable ? e.name : e.fieldKey)] = "1" }
        }
        return vars
    }

    /// Lays the boxes top to bottom under the logo with even gaps, shrinking them to fit the page.
    static func tidy(_ elements: inout [WizardElement], aspect: Double, logoBottom: Double) {
        guard !elements.isEmpty else { return }
        let top = max(0.16, logoBottom + 0.04), bottom = 0.95, gap = 0.018
        func height(_ e: WizardElement) -> Double {
            if e.kind == .picture || e.isMediaCollection { return min(0.24, 0.34 * aspect) }
            if e.kind == .variable && e.type == .long { return 0.14 }
            return 0.07
        }
        let natural = elements.map(height).reduce(0, +) + gap * Double(elements.count - 1)
        let scale = min(1, (bottom - top) / max(0.01, natural))
        var y = top
        for index in elements.indices {
            let h = height(elements[index]) * scale
            let picture = elements[index].kind == .picture || elements[index].isMediaCollection
            elements[index].w = picture ? min(0.4, h / max(0.05, aspect)) : 0.76
            elements[index].h = h
            elements[index].cx = 0.5
            elements[index].cy = y + h / 2
            y += h + gap * scale
        }
    }
}

// MARK: - Saying what you need

enum WizardSpec {
    private static let numbers: [String: Int] = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10]

    private static func elementKind(_ word: String) -> WizardElementKind? {
        switch word.lowercased() {
        case "variable", "variables": return .variable
        case "collection", "collections": return .collection
        case "function", "functions", "formula", "formulas": return .function
        case "picture", "pictures", "photo", "photos", "image", "images", "media": return .picture
        case "text", "texts", "label", "labels": return .text
        default: return nil
        }
    }

    /// "I need two variables string and date, two collections, one picture and a countdown function".
    @MainActor static func parse(_ raw: String, existing: [WizardElement]) -> [WizardElement] {
        let text = raw.lowercased().replacingOccurrences(of: ",", with: " , ")
        let pattern = "\\b(\\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten)\\s+(?:more\\s+)?(variables?|collections?|functions?|formulas?|pictures?|photos?|images?|media|texts?|labels?)\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var made: [WizardElement] = []
        var taken = Set(existing.map { TemplateFill.normal($0.name) })
        func unique(_ base: String) -> String {
            var name = base.isEmpty ? "box" : base
            var n = 1
            while taken.contains(TemplateFill.normal(name)) { n += 1; name = base + String(n) }
            taken.insert(TemplateFill.normal(name))
            return name
        }
        DesignFormulaSpeech.variables = existing.filter { $0.kind == .variable }.map { $0.name }
        for (i, match) in matches.enumerated() {
            let countWord = ns.substring(with: match.range(at: 1))
            let count = Int(countWord) ?? numbers[countWord] ?? 1
            guard let kind = elementKind(ns.substring(with: match.range(at: 2))) else { continue }
            let segStart = match.range.location + match.range.length
            let segEnd = i + 1 < matches.count ? matches[i + 1].range.location : ns.length
            let segment = ns.substring(with: NSRange(location: segStart, length: max(0, segEnd - segStart)))
            let pieces = segment.replacingOccurrences(of: " and ", with: " , ").replacingOccurrences(of: " or ", with: " , ")
                .replacingOccurrences(of: "&", with: ",").components(separatedBy: ",")
                .map { $0.replacingOccurrences(of: "\\b(like|called|named|such as|where|of type|type|as|for|with|that|is|are|i|need|want|the|also|then|please)\\b", with: " ", options: .regularExpression)
                    .split(separator: " ").joined(separator: " ") }
                .filter { !$0.isEmpty }
            for n in 0..<min(count, 12) {
                let piece = n < pieces.count ? pieces[n] : ""
                var e = WizardElement(kind: kind, name: "")
                switch kind {
                case .variable:
                    var type: DesignDataType = .text
                    var name = ""
                    if let whole = DesignDataType.spoken(piece) { type = whole; name = piece == "string" || whole == .text ? "text" : whole.rawValue }
                    else {
                        let words = piece.split(separator: " ").map(String.init)
                        if let last = words.last, let t = DesignDataType.spoken(last) { type = t; name = words.dropLast().joined(separator: "_") }
                        else if let first = words.first, let t = DesignDataType.spoken(first) { type = t; name = words.dropFirst().joined(separator: "_") }
                        else { name = words.joined(separator: "_") }
                        if name.isEmpty { name = type == .text ? "text" : type.rawValue }
                    }
                    if type == .long && name == "long" { name = "notes" }
                    e.type = type
                    e.name = unique(name.isEmpty ? "text" : name)
                    DesignFormulaSpeech.variables.append(e.name)
                case .collection:
                    e.name = unique(piece.isEmpty ? "collection" : piece.replacingOccurrences(of: " ", with: "_"))
                    if !piece.isEmpty, let hit = findSub(piece) { e.category = hit.category; e.sub = hit.sub; e.name = unique(hit.sub) }
                case .function:
                    e.name = unique("function")
                    if !piece.isEmpty { e.formula = DesignFormulaSpeech.token(piece) }
                case .picture:
                    e.name = unique(piece.isEmpty ? "photo" : piece.replacingOccurrences(of: " ", with: "_"))
                case .text:
                    e.name = unique("label")
                    e.text = piece.isEmpty ? "" : piece.prefix(1).uppercased() + piece.dropFirst()
                }
                made.append(e)
            }
        }
        return made
    }

    /// Finds a collection the person named, even in the plural or in part ("birthday wish").
    @MainActor static func findSub(_ said: String) -> (category: String, sub: String)? {
        let wanted = TemplateFill.normal(said)
        guard !wanted.isEmpty else { return nil }
        var best: (String, String, Int)?
        for group in AppDesignContext.shared.collectionTree {
            for name in group.names {
                let have = TemplateFill.normal(name)
                var score = 0
                if have == wanted || have + "s" == wanted || have == wanted + "s" { score = 100 }
                else if have.contains(wanted) || wanted.contains(have) { score = 60 }
                if score > (best?.2 ?? 0) { best = (group.category, name, score) }
            }
        }
        return best.map { ($0.0, $0.1) }
    }
}

// MARK: - The model

@MainActor final class NewAppWizardModel: ObservableObject {
    @Published var step = 0
    @Published var kind: WizardKind = .blank
    @Published var elements: [WizardElement] = []
    @Published var designID: String?
    @Published var appName = ""
    @Published var command = ""
    @Published var message = ""
    @Published var selection: String?
    @Published var busy = false
    @Published var spokenSpec = ""
    @Published var uploaded = false
    @Published var tick = 0

    private let designs = AppDesignStore.shared
    private let templates = TemplateStore.shared

    var page: ImageTemplate? { designID.flatMap { designs.design(id: $0) }?.pages.first.flatMap { templates.template(id: $0) } }
    var aspect: Double { page.map { Double($0.pixelWidth) / Double(max(1, $0.pixelHeight)) } ?? 1 }
    var logo: TemplateSlot? { page?.slots.first { $0.kind == .logo } }

    // Step 1
    func start(_ kind: WizardKind, background: NSImage? = nil) {
        discardDraft()
        self.kind = kind
        uploaded = background != nil
        let made: AppDesign?
        if let background { made = designs.newFromPicture(background, name: kind.title) }
        else { made = designs.newBlank(name: kind.title, width: kind.size.0, height: kind.size.1, colorHex: kind.background) }
        guard let made else { message = "The page could not be made."; return }
        designID = made.id
        appName = kind == .blank ? "My app" : kind.title
        command = Self.suggestCommand(appName)
        if var page = page {
            var logo = TemplateSlot(key: "logo", kind: .logo)
            logo.logo = "Star"
            let spot = kind.logoSpot
            logo.cx = spot.cx; logo.cy = spot.cy; logo.w = spot.w
            logo.h = spot.w * Double(page.pixelWidth) / Double(max(1, page.pixelHeight))
            page.slots = [logo]
            templates.save(page)
        }
        elements = []
        selection = nil
        message = ""
        commit()
    }

    static func suggestCommand(_ name: String) -> String {
        let letters = name.lowercased().filter { $0.isLetter || $0.isNumber }
        return String(letters.prefix(8))
    }

    func discardDraft() {
        if let id = designID { designs.delete(id) }
        designID = nil
    }

    // Step 2
    func addSuggested() {
        for (name, type) in kind.suggested where !elements.contains(where: { TemplateFill.normal($0.name) == TemplateFill.normal(name) }) {
            elements.append(WizardElement(kind: .variable, name: name, type: type))
        }
        relayout()
    }

    func add(_ kind: WizardElementKind) {
        var e = WizardElement(kind: kind, name: "")
        e.name = uniqueName(kind == .variable ? "variable" : kind == .collection ? "collection" : kind == .function ? "function" : kind == .picture ? "photo" : "label")
        if kind == .function { e.formula = "{=TODAY()}" }
        if kind == .text { e.text = "Your text" }
        elements.append(e)
        selection = e.id
        relayout()
    }

    func uniqueName(_ base: String) -> String {
        var name = base
        var n = 1
        while elements.contains(where: { TemplateFill.normal($0.name) == TemplateFill.normal(name) }) { n += 1; name = base + String(n) }
        return name
    }

    func remove(_ id: String) { elements.removeAll { $0.id == id }; relayout() }

    /// Another box like this one, right after it, with its own name.
    func duplicate(_ id: String) {
        guard let index = elements.firstIndex(where: { $0.id == id }) else { return }
        var copy = elements[index]
        copy.id = UUID().uuidString
        let stem = copy.name.trimmingCharacters(in: CharacterSet.decimalDigits)
        copy.name = uniqueName(stem.isEmpty ? copy.name : stem)
        if copy.kind == .collection { copy.sub = ""; copy.defaultValue = "" }
        elements.insert(copy, at: index + 1)
        selection = copy.id
        relayout()
    }

    /// The kind of value a box name usually holds, so a list of names needs no further setup.
    static func guessType(_ name: String) -> DesignDataType {
        let n = name.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { n.contains($0) } }
        if has(["date", "dob", "birthday", "deadline", "due"]) { return .date }
        if has(["time"]) { return .time }
        if has(["amount", "price", "fee", "total", "salary", "rate", "cost", "balance", "rent", "package"]) { return .currency }
        if has(["phone", "mobile", "whatsapp", "contact no"]) { return .phone }
        if has(["email", "mail"]) { return .email }
        if has(["link", "url", "website"]) { return .link }
        if has(["quantity", "qty", "count", "age", "number"]) { return .whole }
        if has(["address", "details", "notes", "description", "message", "body", "terms", "scope"]) { return .long }
        return .text
    }

    /// "customer, date, amount, phone" becomes four variables with fitting types. Returns how many were added.
    @discardableResult
    func addNames(_ text: String) -> Int {
        let parts = text.replacingOccurrences(of: " and ", with: ",").split(whereSeparator: { ",;\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !parts.isEmpty, parts.allSatisfy({ $0.split(separator: " ").count <= 3 }) else { return 0 }
        var added = 0
        for part in parts {
            let name = part.replacingOccurrences(of: " ", with: "_").lowercased()
            guard !elements.contains(where: { TemplateFill.normal($0.name) == TemplateFill.normal(name) }) else { continue }
            elements.append(WizardElement(kind: .variable, name: name, type: Self.guessType(name)))
            added += 1
        }
        if added > 0 { relayout() }
        return added
    }

    func fromSpoken(_ text: String) {
        let made = WizardSpec.parse(text, existing: elements)
        if made.isEmpty, text.contains(",") || text.lowercased().contains(" and "), addNames(text) > 0 {
            message = "Added your names as variables with matching types. Open one to change its type."
            return
        }
        if made.isEmpty {
            message = "I did not hear what to add. Try \u{201C}two variables string and date, one collection, one picture\u{201D}."
            return
        }
        elements += made
        relayout()
        let needs = made.filter { $0.needsChoice }.count
        message = "Added \(made.count) box\(made.count == 1 ? "" : "es")." + (needs > 0 ? " Choose the \(needs) that still need a collection or function." : "")
    }

    func chooseDefault(for id: String) {
        guard let index = elements.firstIndex(where: { $0.id == id }), elements[index].kind == .collection, !elements[index].sub.isEmpty else { return }
        // The first shortcut or media of the collection becomes the default, so the box is never empty.
        let sub = elements[index].sub
        if elements[index].defaultValue.isEmpty { elements[index].defaultValue = WishPick.clips(in: sub).first?.key ?? "" }
        elements[index].name = elements[index].isMediaCollection ? sub : elements[index].name
    }

    func relayout() {
        var copy = elements
        let logoBottom = logo.map { $0.cy + $0.h / 2 } ?? 0.15
        WizardBuilder.tidy(&copy, aspect: aspect, logoBottom: logoBottom)
        elements = copy
        commit()
    }

    /// Writes the boxes to the page and the variables to the design, so the preview shows every change at once.
    func commit() {
        guard let id = designID, var design = designs.design(id: id), var page = page else { return }
        let keepers = page.slots.filter { $0.kind == .logo }
        page.slots = keepers + elements.map { WizardBuilder.slot(for: $0) }
        templates.save(page)
        design.variables = WizardBuilder.variables(for: elements)
        designs.save(design)
        tick += 1
    }

    func moveLogo(cx: Double, cy: Double) {
        guard var page = page, let index = page.slots.firstIndex(where: { $0.kind == .logo }) else { return }
        page.slots[index].cx = cx; page.slots[index].cy = cy
        templates.save(page)
        relayout()
    }

    func resizeLogo(_ width: Double) {
        guard var page = page, let index = page.slots.firstIndex(where: { $0.kind == .logo }) else { return }
        page.slots[index].w = width
        page.slots[index].h = width * Double(page.pixelWidth) / Double(max(1, page.pixelHeight))
        templates.save(page)
        relayout()
    }

    func setLogo(_ name: String) {
        guard var page = page, let index = page.slots.firstIndex(where: { $0.kind == .logo }) else { return }
        page.slots[index].logo = name
        templates.save(page)
        tick += 1
    }

    func uploadLogo() {
        guard let image = TemplateDialogs.openImage(title: "Choose your logo"), let data = TemplateImages.png(image) else { return }
        let file = "logo-" + String(UUID().uuidString.prefix(8)) + ".png"
        try? data.write(to: templates.logoURL(file), options: .atomic)
        setLogo("file:" + file)
        message = "Your logo is on the page. Click it any time to move it."
    }

    /// Hit test for a click on the preview, in page fractions.
    func slotKey(at point: CGPoint) -> String? {
        guard let page else { return nil }
        for slot in page.slots.reversed() {
            if abs(Double(point.x) - slot.cx) <= slot.w / 2, abs(Double(point.y) - slot.cy) <= slot.h / 2 { return slot.kind == .logo ? "logo" : slot.key }
        }
        return nil
    }

    // AI
    func askAI() {
        let profiles = AIModelProfileStore.load()
        let selectedID = UserDefaults.standard.string(forKey: "ezmeSelectedAIModelProfile") ?? UserDefaults.standard.string(forKey: "ezmeCollectionSelectedProfile") ?? CollectionAIModelProfile.starter.id
        let profile = profiles.first(where: { $0.id == selectedID }) ?? .starter
        let key = KeyStore.load(account: profile.keyAccount) ?? ""
        guard !elements.isEmpty else { message = "Add a few boxes first."; return }
        guard !key.isEmpty else {
            relayout()
            message = "No AI key is set up, so I tidied the boxes in order. Add a key in Setup to let AI place them."
            return
        }
        let logoText = logo.map { "logo: cx \($0.cx), cy \($0.cy), w \($0.w), h \($0.h) (do not move it)" } ?? ""
        let list = elements.map { "{\"key\":\"\($0.fieldKey)\",\"kind\":\"\($0.kind.rawValue)\",\"cx\":\(String(format: "%.3f", $0.cx)),\"cy\":\(String(format: "%.3f", $0.cy)),\"w\":\(String(format: "%.3f", $0.w)),\"h\":\(String(format: "%.3f", $0.h))}" }.joined(separator: ",")
        let details = elements.map { "\($0.fieldKey) (\($0.kind.rawValue)\($0.kind == .variable ? ", " + $0.type.rawValue : "")\($0.kind == .text ? ": " + $0.text : ""))" }.joined(separator: "; ")
        let ground = uploaded ? "a picture the person uploaded (keep text readable on it, so choose strongly contrasting colours)" : "a plain page coloured \(kind.background)"
        let prompt = "You are a graphic designer laying out a \(kind.title.lowercased()) app called \"\(appName)\" on a page whose width divided by height is \(String(format: "%.3f", aspect)). The page is \(ground). Positions are fractions of the page: cx and cy are the centre, w and h the size. \(logoText). Boxes: [\(list)]. What each box holds: \(details). Design it so it looks beautiful and professional, not just tidy: give the main title or name a large confident size, make secondary details smaller and quieter, group related boxes, use whitespace and alignment, keep a margin of at least 0.05, never overlap boxes or the logo, keep pictures roughly square, and pick one small palette of colours with good contrast against the page. For every box also choose a look: font from this list only: \(WizardStyle.palette); size as the text height fraction of page height (0.02 small, 0.035 normal, 0.06 heading, 0.09 hero); color as hex like #1F2A2E; fill as hex or empty for a coloured band behind the text; bold, italic, uppercase as true or false; align as left, center or right. Reply with ONLY a JSON array with one object per box, each with key, cx, cy, w, h, font, size, color, fill, bold, italic, uppercase and align."
        busy = true
        message = "Asking AI to place the boxes\u{2026}"
        Task { [weak self] in
            guard let self else { return }
            do {
                let reply = try await SharedAIClient.generate(profile: profile, key: key, prompt: prompt, maxTokens: 4000)
                self.apply(reply)
            } catch {
                self.busy = false
                self.relayout()
                self.message = "AI could not be reached, so I tidied the boxes in order."
            }
        }
    }

    private func apply(_ reply: String) {
        busy = false
        guard let start = reply.firstIndex(of: "["), let end = reply.lastIndex(of: "]"), start < end,
              let data = String(reply[start...end]).data(using: .utf8),
              let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            relayout(); message = "AI answered in a way I could not use, so I tidied the boxes in order."; return
        }
        var changed = 0
        for item in items {
            guard let key = item["key"] as? String, let index = elements.firstIndex(where: { $0.fieldKey == TemplateFill.normal(key) }) else { continue }
            func number(_ name: String) -> Double? { (item[name] as? Double) ?? (item[name] as? Int).map(Double.init) }
            if let cx = number("cx"), let cy = number("cy"), let w = number("w"), let h = number("h") {
                elements[index].w = min(0.95, max(0.05, w)); elements[index].h = min(0.6, max(0.03, h))
                elements[index].cx = min(1 - elements[index].w / 2, max(elements[index].w / 2, cx))
                elements[index].cy = min(1 - elements[index].h / 2, max(elements[index].h / 2, cy))
                elements[index].style = WizardStyle.from(item)
                changed += 1
            }
        }
        commit()
        message = changed > 0 ? "AI placed and styled \(changed) box\(changed == 1 ? "" : "es"). Not right? Tap Tidy for plain order, or ask again." : "AI gave no positions, so nothing moved."
    }

    // Step 3
    var counts: (variables: Int, collections: Int, functions: Int, pictures: Int, texts: Int) {
        (elements.filter { $0.kind == .variable }.count, elements.filter { $0.kind == .collection }.count, elements.filter { $0.kind == .function }.count,
         elements.filter { $0.kind == .picture }.count, elements.filter { $0.kind == .text }.count)
    }

    var existingTemplates: Int { designs.designs.filter { $0.id != designID }.count }

    func finish() -> AppDesign? {
        guard let id = designID, var design = designs.design(id: id) else { return nil }
        let title = appName.trimmingCharacters(in: .whitespacesAndNewlines)
        design.name = title.isEmpty ? kind.title : title
        design.appTitle = design.name
        let word = command.lowercased().filter { $0.isLetter || $0.isNumber }
        design.command = word.isEmpty ? nil : word
        designs.save(design)
        commit()
        let result = designs.release(id)
        designID = nil
        message = result
        return designs.design(id: id)
    }
}

// MARK: - The screen

struct NewAppWizardView: View {
    var onDone: (AppDesign?) -> Void
    @StateObject private var model = NewAppWizardModel()
    @State private var showPrompt = false
    /// Where the logo is while it is being dragged on the live page, in page fractions.
    @State private var logoDrag: CGPoint?
    @State private var dragIsLogo: Bool?
    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(alignment: .top, spacing: 0) {
                Group {
                    switch model.step {
                    case 0: stepOne
                    case 1: stepTwo
                    default: stepThree
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if model.designID != nil { Divider(); preview.frame(width: 330) }
            }
            Divider()
            footer
        }
        .frame(minWidth: 960, minHeight: 680)
        .background(Butter.cream)
        .preferredColorScheme(.light)
        .sheet(isPresented: $showPrompt) { if let id = model.designID { DesignMoreLooksSheet(designID: id) } }
        .onAppear {
            AppDesignContext.shared.db?.restoreMissingCollections()
            if model.designID == nil { model.start(.blank) }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "wand.and.stars").font(.system(size: 20)).foregroundStyle(Butter.coral)
            VStack(alignment: .leading, spacing: 2) {
                Text("New app").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
                Text("Three short steps. You see every change on the page as you make it.").font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa.opacity(0.7))
            }
            Spacer()
            ForEach(0..<3, id: \.self) { index in
                HStack(spacing: 5) {
                    Text("\(index + 1)").font(ZervaFonts.text(11, .bold)).frame(width: 20, height: 20)
                        .background(Circle().fill(index <= model.step ? Butter.coral : Butter.honey.opacity(0.4))).foregroundStyle(.white)
                    Text(["Background", "Boxes", "Name"][index]).font(.system(size: 12, weight: index == model.step ? .bold : .regular)).foregroundStyle(Butter.cocoa)
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    // Step 1
    private var stepOne: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("1. Choose a background").font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa)
                Text("Pick the kind of page. A logo spot is already there. You can also upload your own background, such as your letterhead or a designed birthday card.")
                    .font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa.opacity(0.75))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                    ForEach(WizardKind.allCases) { kind in
                        Button { model.start(kind) } label: {
                            VStack(spacing: 6) {
                                Image(systemName: kind.symbol).font(.system(size: 26)).foregroundStyle(Butter.coral)
                                Text(kind.title).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
                                Text(kind.detail).font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa.opacity(0.65))
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Butter.surface))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(model.kind == kind && model.designID != nil ? Butter.coral : Butter.honey.opacity(0.7), lineWidth: model.kind == kind && model.designID != nil ? 2 : 1))
                        }
                        .buttonStyle(.kdPress)
                    }
                }
                HStack(spacing: 10) {
                    Button { uploadBackground() } label: { Label("Upload my own background", systemImage: "photo.badge.plus") }
                        .buttonStyle(.borderedProminent).tint(Butter.coral)
                    Text(model.uploaded ? "Using your picture for \(model.kind.title.lowercased())." : "Choose a kind first, or upload and then pick what it is for.")
                        .font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa.opacity(0.7))
                }
                if model.designID != nil { logoControls }
                if !model.message.isEmpty { Text(model.message).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa.opacity(0.8)) }
            }
            .padding(20)
        }
    }

    /// Press on the logo and drag it where you want it. The page redraws when you let go.
    private func logoDragGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                func fraction(_ point: CGPoint) -> CGPoint { CGPoint(x: min(0.95, max(0.05, point.x / max(1, size.width))), y: min(0.95, max(0.05, point.y / max(1, size.height)))) }
                if dragIsLogo == nil {
                    let start = CGPoint(x: value.startLocation.x / max(1, size.width), y: value.startLocation.y / max(1, size.height))
                    if let logo = model.logo { dragIsLogo = abs(Double(start.x) - logo.cx) <= logo.w / 2 + 0.04 && abs(Double(start.y) - logo.cy) <= logo.h / 2 + 0.04 } else { dragIsLogo = false }
                }
                if dragIsLogo == true { logoDrag = fraction(value.location) }
            }
            .onEnded { _ in
                if dragIsLogo == true, let spot = logoDrag { model.moveLogo(cx: Double(spot.x), cy: Double(spot.y)) }
                dragIsLogo = nil
                logoDrag = nil
            }
    }

    private func uploadBackground() {
        guard let image = TemplateDialogs.openImage(title: "Choose a background picture") else { return }
        model.start(model.kind, background: image)
    }

    private var logoControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Logo spot").font(ZervaFonts.text(13, .bold)).foregroundStyle(Butter.cocoa)
            Text("Drag the logo on the page to place it anywhere, or choose a spot here. You can move it again later in the designer.").font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa.opacity(0.7))
            let spots: [(String, Double, Double)] = [("Top left", 0.14, 0.07), ("Top centre", 0.5, 0.08), ("Top right", 0.86, 0.07), ("Centre", 0.5, 0.5),
                                                      ("Bottom left", 0.14, 0.93), ("Bottom centre", 0.5, 0.93), ("Bottom right", 0.86, 0.93)]
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(0..<spots.count, id: \.self) { index in
                    Button(spots[index].0) { model.moveLogo(cx: spots[index].1, cy: spots[index].2) }.buttonStyle(.bordered).controlSize(.small)
                }
            }
            HStack(spacing: 10) {
                Text("Size").font(ZervaFonts.text(12))
                Slider(value: Binding(get: { model.logo?.w ?? 0.14 }, set: { model.resizeLogo($0) }), in: 0.06...0.4).frame(width: 180)
                SearchablePick(title: "Logo style", options: TemplateLogos.builtIn.map { $0.name }, symbol: { name in TemplateLogos.builtIn.first { $0.name == name }?.symbol ?? "star" },
                               selection: Binding(get: { model.logo?.logo ?? "Star" }, set: { model.setLogo($0) })).frame(width: 150)
                Button { model.uploadLogo() } label: { Label("Upload logo", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered).controlSize(.small)
            }
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 12).fill(Butter.surface.opacity(0.7)))
    }

    // Step 2
    private var stepTwo: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("2. Add your boxes").font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Say or type what you need, or just list the names").font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.cocoa)
                    HStack {
                        TextField("customer, date, amount, phone   or   two variables, two collections, one picture", text: $model.spokenSpec)
                            .textFieldStyle(.roundedBorder).onSubmit { model.fromSpoken(model.spokenSpec); model.spokenSpec = "" }
                        Button("Add") { model.fromSpoken(model.spokenSpec); model.spokenSpec = "" }.buttonStyle(.borderedProminent).tint(Butter.coral)
                        VoiceDictationButton(onTranscript: { said in model.fromSpoken(said) })
                    }
                }
                HStack(spacing: 8) {
                    ForEach(WizardElementKind.allCases) { kind in
                        Button { model.add(kind) } label: { Label(kind.title, systemImage: kind.symbol).font(ZervaFonts.text(12, .semibold)) }
                            .buttonStyle(.bordered).controlSize(.small).tint(Butter.coral).help("Add one \(kind.title.lowercased()) box. Click again for another.")
                    }
                    if !model.kind.suggested.isEmpty {
                        Button { model.addSuggested() } label: { Label("Add the usual boxes", systemImage: "sparkles") }.buttonStyle(.bordered).controlSize(.small)
                    }
                    Button { model.importReference() } label: { Label("From a reference", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered).controlSize(.small).disabled(model.busy)
                        .help("Upload a picture or PDF of an app or form you like. AI picks the variables and fixed text from it.")
                    Spacer()
                    Button { model.relayout(); model.message = "Tidied in reading order." } label: { Label("Tidy", systemImage: "rectangle.3.group") }.buttonStyle(.bordered).controlSize(.small)
                    Button { model.askAI() } label: { Label(model.busy ? "Asking\u{2026}" : "Ask AI to design it", systemImage: "wand.and.stars") }
                        .buttonStyle(.borderedProminent).tint(Butter.coral).controlSize(.small).disabled(model.busy)
                }
                if !model.message.isEmpty { Text(model.message).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa.opacity(0.8)) }
                if model.elements.isEmpty {
                    Text("Nothing here yet. Say what you need above, add a box, or tap \u{201C}Add the usual boxes\u{201D}.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).padding(.vertical, 20)
                }
                ForEach($model.elements) { $element in
                    ElementEditor(element: $element, selected: model.selection == element.id,
                                  onChange: { model.chooseDefault(for: element.id); model.relayout() },
                                  onSelect: { model.selection = element.id },
                                  onDelete: { model.remove(element.id) },
                                  onDuplicate: { model.duplicate(element.id) })
                }
            }
            .padding(20)
        }
    }

    // Step 3
    private var stepThree: some View {
        let counts = model.counts
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("3. Name it and make it yours").font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("App name").font(ZervaFonts.text(11, .bold)).foregroundStyle(Butter.inkMuted)
                        TextField("Invoice", text: $model.appName).textFieldStyle(.roundedBorder).frame(width: 240)
                            .onChange(of: model.appName) { _, value in if model.command.isEmpty || model.command == NewAppWizardModel.suggestCommand(model.kind.title) { model.command = NewAppWizardModel.suggestCommand(value) } }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Runs when you type  \\").font(ZervaFonts.text(11, .bold)).foregroundStyle(Butter.inkMuted)
                        TextField("inv", text: $model.command).textFieldStyle(.roundedBorder).frame(width: 140)
                    }
                }
                HStack(spacing: 8) {
                    summary("\(counts.variables)", "variables", "curlybraces")
                    summary("\(counts.collections)", "collections", "books.vertical")
                    summary("\(counts.functions)", "functions", "function")
                    summary("\(counts.pictures)", "pictures", "photo")
                    summary("\(model.existingTemplates)", "existing designs to reuse", "square.stack.3d.up")
                }
                Text("Three looks (temp1, temp2, temp3) are made for you, and you can add more in the designer.").font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa.opacity(0.7))
                Text("Mandatory boxes").font(ZervaFonts.text(13, .bold)).foregroundStyle(Butter.cocoa)
                Text("A mandatory box must be filled before the app makes anything. All the others fall back to the last or a ready value.").font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa.opacity(0.7))
                let askable = model.elements.indices.filter { model.elements[$0].kind != .function && model.elements[$0].kind != .text }
                if askable.isEmpty { Text("No boxes to fill, so nothing to mark.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted) }
                ForEach(askable, id: \.self) { index in
                    Toggle(isOn: Binding(get: { model.elements[index].required }, set: { model.elements[index].required = $0; model.commit() })) {
                        HStack(spacing: 6) {
                            Image(systemName: model.elements[index].kind.symbol).foregroundStyle(Butter.coral).frame(width: 18)
                            Text(model.elements[index].kind == .collection && !model.elements[index].sub.isEmpty ? model.elements[index].sub : model.elements[index].name).font(ZervaFonts.text(13))
                            if model.elements[index].kind == .variable { Text(model.elements[index].type.title).font(ZervaFonts.text(10)).foregroundStyle(Butter.inkMuted) }
                        }
                    }
                    .toggleStyle(.checkbox)
                }
                let open = model.elements.filter { $0.needsChoice }
                if !open.isEmpty {
                    Text("Still to choose: " + open.map { $0.name }.joined(separator: ", ") + ". Go back and pick a collection or function for them, or they stay empty.")
                        .font(ZervaFonts.text(12)).foregroundStyle(Color(red: 0.74, green: 0.18, blue: 0.1))
                }
            }
            .padding(20)
        }
    }

    private func summary(_ number: String, _ label: String, _ symbol: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).foregroundStyle(Butter.coral)
            Text(number).font(KeyDoType.title).foregroundStyle(Butter.cocoa)
            Text(label).font(ZervaFonts.text(10)).foregroundStyle(Butter.cocoa.opacity(0.7)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(8).background(RoundedRectangle(cornerRadius: 10).fill(Butter.surface))
    }

    // Preview
    private var preview: some View {
        VStack(spacing: 8) {
            Text("Live page").font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.cocoa)
            if let page = model.page, let base = TemplateStore.shared.basePicture(for: page),
               let image = TemplateRenderer.render(page, base: base, texts: nil, images: [:], useSamples: true, maxSide: 640) {
                Image(nsImage: image).resizable().scaledToFit()
                    .overlay(GeometryReader { proxy in
                        ZStack {
                            Color.clear.contentShape(Rectangle())
                                .simultaneousGesture(logoDragGesture(in: proxy.size))
                                .onTapGesture { point in
                                    let spot = CGPoint(x: point.x / max(1, proxy.size.width), y: point.y / max(1, proxy.size.height))
                                    if let key = model.slotKey(at: spot) {
                                        if key == "logo" { model.step = 0 } else if let hit = model.elements.first(where: { $0.fieldKey == TemplateFill.normal(key) || TemplateFill.normal($0.name) == TemplateFill.normal(key) }) { model.step = 1; model.selection = hit.id }
                                    }
                                }
                            if let logo = model.logo {
                                RoundedRectangle(cornerRadius: 3).stroke(Butter.coral, style: StrokeStyle(lineWidth: logoDrag == nil ? 1.5 : 2.5, dash: [4, 3]))
                                    .background(RoundedRectangle(cornerRadius: 3).fill(Butter.coral.opacity(logoDrag == nil ? 0 : 0.12)))
                                    .frame(width: logo.w * proxy.size.width, height: logo.h * proxy.size.height)
                                    .position(x: CGFloat(logoDrag.map { Double($0.x) } ?? logo.cx) * proxy.size.width, y: CGFloat(logoDrag.map { Double($0.y) } ?? logo.cy) * proxy.size.height).allowsHitTesting(false)
                            }
                        }
                    })
                    .id(model.tick)
                    .shadow(color: .black.opacity(0.12), radius: 6)
                Text("Drag the logo to place it. Click it to change it, or a box to edit it.").font(ZervaFonts.text(10)).foregroundStyle(Butter.cocoa.opacity(0.6))
                Button { showPrompt = true } label: { Label("Make a prompt for ChatGPT or Gemini", systemImage: "sparkles.rectangle.stack") }
                    .buttonStyle(.borderedProminent).tint(Butter.coral).controlSize(.small)
                    .help("A ready prompt with this page's picture, without the sample words, to get 2 to 5 more looks")
            }
            Spacer()
        }
        .padding(12)
    }

    private var footer: some View {
        HStack {
            Button("Cancel") { model.discardDraft(); onDone(nil) }.buttonStyle(.bordered)
            Spacer()
            if model.step > 0 { Button("Back") { model.step -= 1 }.buttonStyle(.bordered) }
            if model.step < 2 {
                Button("Next") { model.step += 1 }.buttonStyle(.borderedProminent).tint(Butter.coral).disabled(model.designID == nil)
                    .help(model.designID == nil ? "Choose a background first" : "")
            } else {
                Button("Create the app") { onDone(model.finish()) }.buttonStyle(.borderedProminent).tint(Butter.coral).disabled(model.designID == nil)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }
}

/// One box of step 2, with what it needs: a type, a collection and subcategory with a default shortcut, or a function.
struct ElementEditor: View {
    @Binding var element: WizardElement
    var selected: Bool
    var onChange: () -> Void
    var onSelect: () -> Void
    var onDelete: () -> Void
    var onDuplicate: () -> Void = {}
    private var context: AppDesignContext { AppDesignContext.shared }

    @ViewBuilder private func fixedToggle(label: String) -> some View {
        if !element.defaultValue.isEmpty {
            Toggle(label, isOn: Binding(get: { element.fixed }, set: { element.fixed = $0; if $0 { element.required = false }; onChange() }))
                .toggleStyle(.checkbox).font(ZervaFonts.text(11))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: element.kind.symbol).foregroundStyle(Butter.coral).frame(width: 20)
                Text(element.kind.title).font(ZervaFonts.text(11, .bold)).foregroundStyle(Butter.cocoa.opacity(0.7)).frame(width: 66, alignment: .leading)
                if element.kind != .collection || element.sub.isEmpty {
                    TextField("Name", text: $element.name).textFieldStyle(.roundedBorder).frame(maxWidth: 180)
                        .onSubmit { element.name = element.name.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "_"); onChange() }
                }
                if !selected { Text(summary).font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted).lineLimit(1).truncationMode(.tail) }
                Spacer(minLength: 4)
                Button(action: onDuplicate) { Image(systemName: "plus.square.on.square") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Add another like this one")
                Button { onSelect() } label: { Image(systemName: selected ? "chevron.up" : "chevron.down") }.buttonStyle(.kdPress).foregroundStyle(Butter.coral).help(selected ? "Fold up" : "Open the details")
                Button(action: onDelete) { Image(systemName: "xmark.circle") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Remove this box")
            }
            .contentShape(Rectangle())
            if selected { details }
        }
        .padding(selected ? 10 : 7)
        .background(RoundedRectangle(cornerRadius: 11).fill(Butter.surface))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(selected ? Butter.coral : Butter.honey.opacity(0.7), lineWidth: selected ? 2 : 1))
        .onTapGesture { onSelect() }
    }

    /// What the folded row says about the box.
    private var summary: String {
        switch element.kind {
        case .variable: return element.type.title + (element.defaultValue.isEmpty ? "" : " · " + element.defaultValue)
        case .collection: return element.sub.isEmpty ? "choose a collection" : element.category + " › " + element.sub
        case .function: return element.formula.isEmpty ? "choose a function" : element.formula
        case .picture: return element.defaultValue.isEmpty ? "asked each time" : "fixed picture"
        case .text: return element.text
        }
    }

    @ViewBuilder private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch element.kind {
            case .variable:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Takes").font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted)
                    SearchablePick(title: "Data type", options: DesignDataType.allCases.map { $0.title }, symbol: { title in DesignDataType.allCases.first { $0.title == title }?.symbol ?? "textformat" },
                                   selection: Binding(get: { element.type.title }, set: { title in if let t = DesignDataType.allCases.first(where: { $0.title == title }) { element.type = t; onChange() } }))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    TextField("Ready value, like " + element.type.example, text: $element.defaultValue).textFieldStyle(.roundedBorder)
                        .onSubmit { let check = element.type.check(element.defaultValue); if check.ok { element.defaultValue = check.clean }; onChange() }
                }
                if !element.defaultValue.isEmpty { DesignTypeNote(type: element.type, text: element.defaultValue) }
                fixedToggle(label: "Make this fixed text (printed as is, never asked)")
            case .collection:
                let tree = context.collectionTree
                VStack(alignment: .leading, spacing: 6) {
                    SearchablePick(title: "Category", options: [CollectionCounts.all] + tree.map { $0.category }, symbol: { $0 == CollectionCounts.all ? "magnifyingglass" : "folder" },
                                   detail: { $0 == CollectionCounts.all ? nil : CollectionCounts.note(forCategory: $0, in: tree) },
                                   selection: Binding(get: { element.category }, set: { value in element.category = value; element.sub = ""; element.defaultValue = ""; onChange() })).frame(maxWidth: .infinity, alignment: .leading)
                    SearchablePick(title: "Which subcategory?", options: element.category == CollectionCounts.all ? CollectionCounts.everyName(tree) : (tree.first(where: { $0.category == element.category })?.names ?? []),
                                   symbol: { MediaFinder.isMediaCollection($0) ? "photo.on.rectangle" : "list.bullet.rectangle" },
                                   detail: { CollectionCounts.note(forSub: $0) },
                                   selection: Binding(get: { element.sub }, set: { value in
                                       if element.category == CollectionCounts.all, let real = CollectionCounts.category(of: value, in: tree) { element.category = real }
                                       element.sub = value; element.defaultValue = ""; onChange()
                                   })).frame(maxWidth: .infinity, alignment: .leading)
                }
                if !element.sub.isEmpty {
                    let keys = WishPick.clips(in: element.sub).map { $0.key }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(element.isMediaCollection ? "Default media" : "Default shortcut").font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted)
                        SearchablePick(title: keys.isEmpty ? "None yet" : "First one", options: keys, symbol: { _ in element.isMediaCollection ? "photo" : "text.quote" },
                                       selection: Binding(get: { element.defaultValue }, set: { element.defaultValue = $0; onChange() })).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Text("The default is filled in when nothing is chosen. Expanded text or media from this subcategory is used as is.").font(ZervaFonts.text(10)).foregroundStyle(Butter.inkMuted)
                    fixedToggle(label: element.isMediaCollection ? "Make the default media fixed (always this one)" : "Make the default shortcut fixed text (always this one)")
                } else {
                    Text("Pick the subcategory this box draws from.").font(ZervaFonts.text(10)).foregroundStyle(Color(red: 0.74, green: 0.18, blue: 0.1))
                }
            case .function:
                HStack(spacing: 8) {
                    TextField("Say or type it: days to event date, today plus 7", text: Binding(get: { element.formula }, set: { element.formula = $0 }))
                        .textFieldStyle(.roundedBorder).onSubmit { element.formula = DesignFormulaSpeech.token(element.formula.replacingOccurrences(of: "{=", with: "").replacingOccurrences(of: "}", with: "")); onChange() }
                    Menu {
                        DesignFunctionMenu { item in element.formula = item.token; onChange() }
                    } label: { Image(systemName: "chevron.down.circle") }.menuStyle(.borderlessButton).fixedSize()
                }
            case .picture:
                Text("Filled with a shortcut name, a collection picture or an image the person adds.").font(ZervaFonts.text(10)).foregroundStyle(Butter.inkMuted)
                HStack(spacing: 8) {
                    Button(element.defaultValue.isEmpty ? "Choose a fixed picture\u{2026}" : "Change fixed picture") {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.image]
                        if panel.runModal() == .OK, let url = panel.url { element.defaultValue = url.path; element.fixed = true; onChange() }
                    }
                    if !element.defaultValue.isEmpty {
                        Text(URL(fileURLWithPath: element.defaultValue).lastPathComponent).font(ZervaFonts.text(10)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                        Button("Ask each time instead") { element.defaultValue = ""; element.fixed = false; onChange() }.buttonStyle(.kdPress).font(ZervaFonts.text(10)).foregroundStyle(Butter.coral)
                    }
                }
            case .text:
                TextField("Words on the page", text: $element.text).textFieldStyle(.roundedBorder).onSubmit { onChange() }
            }
        }
    }
}
