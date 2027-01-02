import PhotosUI
import SwiftUI
import Vision

/// A poster, drawn by the same files as on the Mac.
struct Poster: Equatable {
    var design = "huge"
    var title = "Summer Sale"
    var line = "This week only"
    var foot = ""
    var theme = "sale"
    var tone = 0
    var seed = 0
    var ground = ""
    var main = ""
    var photo = ""

    static let designs: [Card.Choice] = [Card.Choice(id: "huge", title: "Huge"), Card.Choice(id: "pull", title: "All letters"), Card.Choice(id: "water", title: "Horizon"), Card.Choice(id: "paper", title: "Pattern"), Card.Choice(id: "round", title: "Round"), Card.Choice(id: "paint", title: "Painted")]
    static let grounds = ["FFFFFF", "F2C14E", "FC774D", "E4351F", "F3B8C4", "D7E8D0", "BFE0EC", "1C54D1", "0F5B43", "2D2A4A", "16181B"]
    static let themes: [(String, [String])] = [
        ("sale", ["sale", "discount", "offer", "deal", "shop"]), ("summer", ["summer", "beach", "pool", "sun", "ice"]), ("winter", ["winter", "snow", "christmas", "ski"]), ("spring", ["spring", "flower", "flowers", "garden", "easter"]), ("autumn", ["autumn", "fall", "harvest"]),
        ("coffee", ["coffee", "cafe", "tea", "bakery"]), ("music", ["music", "concert", "dj", "festival", "band", "dance"]), ("fitness", ["gym", "fitness", "yoga", "run", "training"]), ("food", ["food", "pizza", "dinner", "lunch", "breakfast", "restaurant", "burger", "bread"]),
        ("party", ["party", "birthday", "celebration", "wedding", "anniversary"]), ("learn", ["class", "course", "workshop", "school", "book", "books"]), ("sport", ["football", "basketball", "soccer", "match", "tournament"]), ("travel", ["travel", "trip", "tour", "holiday"]),
    ]
    static func theme(for words: String) -> String { let parts = Set(words.lowercased().split { !$0.isLetter }.map(String.init)); return themes.first { !parts.isDisjoint(with: $0.1) }?.0 ?? "any" }

    var values: [String: Any] {
        ["kind": "poster", "design": design, "title": title, "line": line, "foot": foot, "theme": theme, "size": "post", "tone": tone, "seed": seed, "photo": photo, "brand": "", "logo": "", "ground": ground.isEmpty ? "" : "#" + ground, "main": main.isEmpty ? "" : "#" + main]
    }

    static func prompt(_ wish: String) -> String {
        "Design one poster for: " + wish + "\nAnswer with exactly these lines:\nTITLE: two to four strong words\nLINE: one short line, at most six words\nFOOT: the day, time and place if they were given, else empty\nGROUND: the background, one of " + grounds.joined(separator: ", ") + "\nMAIN: the letters, another one of that list that is easy to read on it"
    }
    /// The answer on this poster. A day that nobody mentioned is left out, and letters are always readable.
    func filled(_ text: String?, wish: String) -> Poster {
        func part(_ name: String) -> String {
            for line in (text ?? "").components(separatedBy: .newlines) { let bare = line.trimmingCharacters(in: CharacterSet(charactersIn: " *#-")); if bare.uppercased().hasPrefix(name + ":") { return String(bare.dropFirst(name.count + 1)).trimmingCharacters(in: CharacterSet(charactersIn: " *\"#\u{201C}\u{201D}")) } }
            return ""
        }
        var made = self
        made.photo = ""; made.seed += 1; made.theme = Poster.theme(for: wish)
        let title = part("TITLE")
        if title.isEmpty || title.count > 60 { made.title = String(wish.prefix(1).uppercased() + wish.dropFirst().prefix(50)); made.line = ""; made.foot = ""; return made }
        made.title = title; made.line = String(part("LINE").prefix(70))
        func words(_ text: String) -> [String] { text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        let foot = part("FOOT"), given = Set(words(wish)), parts = words(foot)
        made.foot = foot.count < 70 && parts.contains { given.contains($0) } && parts.filter { $0.first?.isNumber == true }.allSatisfy { given.contains($0) } ? foot : ""
        let ground = part("GROUND").uppercased(), main = part("MAIN").uppercased()
        if Poster.grounds.contains(ground) { made.ground = ground; made.main = Poster.grounds.contains(main) && Poster.contrast(ground, main) >= 3 ? main : Poster.grounds.max { Poster.contrast(ground, $0) < Poster.contrast(ground, $1) } ?? "16181B" }
        return made
    }
    static func contrast(_ a: String, _ b: String) -> Double {
        func light(_ hex: String) -> Double {
            let value = Int(hex, radix: 16) ?? 0
            func part(_ shift: Int) -> Double { let c = Double((value >> shift) & 255) / 255; return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0)
        }
        let x = light(a), y = light(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}

/// Of a few photos the best one: one clear face first, else the most pleasing picture.
enum BestPhoto {
    static func of(_ items: [PhotosPickerItem]) async -> Data? {
        var all: [Data] = []
        for item in items { if let data = try? await item.loadTransferable(type: Data.self) { all.append(data) } }
        guard all.count > 1 else { return all.first }
        let list = all
        return await Task.detached(priority: .userInitiated) { () -> Data? in list.map { ($0, score($0)) }.max { $0.1 < $1.1 }?.0 }.value
    }
    private static func score(_ data: Data) -> Double {
        let faces = VNDetectFaceCaptureQualityRequest(), handler = VNImageRequestHandler(data: data, options: [:])
        try? handler.perform([faces])
        if let found = faces.results, let big = found.max(by: { $0.boundingBox.width < $1.boundingBox.width }), big.boundingBox.width > 0.06 { return 10 + Double(big.faceCaptureQuality ?? 0.3) * (found.count == 1 ? 1 : 0.55) * (0.6 + 0.4 * min(1, Double(big.boundingBox.width) / 0.3)) }
        if #available(iOS 18.0, *) { let look = VNCalculateImageAestheticsScoresRequest(); try? handler.perform([look]); if let one = look.results?.first { return Double(one.overallScore) - (one.isUtility ? 1 : 0) } }
        return 0
    }
}

struct PosterView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var poster: Poster
    /// Said or typed before: designed as soon as this opens.
    @State var wish = ""
    @StateObject private var page = CardPage()
    @State private var chosen: [PhotosPickerItem] = []
    @State private var ready: ShareImage?
    @State private var busy = ""

    var body: some View {
        KDScreen {
            VStack(spacing: 12) {
                HStack { Text("Poster").font(ZervaFonts.text(28, .bold)).tracking(-0.9); Spacer(); KDChip(title: "Done") { dismiss() } }
                DrawnPreview(page: page, values: poster.values, mark: poster)
                    .aspectRatio(1080 / 1350, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .gesture(DragGesture(minimumDistance: 24).onEnded { move in step(move.translation.width < 0 ? 1 : -1) }).accessibilityLabel("The poster. Swipe for the next design")
                HStack(spacing: 8) {
                    KDTextField(placeholder: "What is it for?", text: $wish)
                    Button(action: design) { HStack(spacing: 6) { Image(systemName: "sparkles"); Text(busy == "ai" ? "Designing" : "AI") }.font(ZervaFonts.text(15, .bold)).foregroundColor(Butter.onCoral).padding(.horizontal, 16).frame(height: 46).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Butter.coral)) }
                        .buttonStyle(KDPressStyle()).disabled(!busy.isEmpty).accessibilityLabel("Design it with AI")
                }
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 7) { ForEach(Poster.designs) { item in KDChip(title: item.title, chosen: poster.design == item.id) { poster.design = item.id } } } }
                KDTextField(placeholder: "Title", text: $poster.title)
                HStack(spacing: 8) { KDTextField(placeholder: "A short line", text: $poster.line); KDTextField(placeholder: "Day and place", text: $poster.foot) }
                HStack(spacing: 8) {
                    PhotosPicker(selection: $chosen, maxSelectionCount: 10, matching: .images) { Label(poster.photo.isEmpty ? "Photo" : "Change", systemImage: "photo").font(ZervaFonts.text(14, .semibold)).foregroundColor(Butter.cocoa).padding(.horizontal, 13).frame(height: 46).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Butter.surface)).overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Butter.honey, lineWidth: 1)) }
                    KDChip(title: "Colours", symbol: "paintpalette") { poster.ground = ""; poster.main = ""; poster.tone = (poster.tone + 1) % 3 }
                    Button(action: share) { Text(busy == "share" ? "Making it" : "Send").frame(maxWidth: .infinity) }.buttonStyle(KDProminentStyle()).disabled(!busy.isEmpty)
                }
            }
            .padding(18)
        }
        .onAppear { if !wish.isEmpty { design() } }
        .onChange(of: chosen) { _, items in
            guard !items.isEmpty else { return }
            Task { @MainActor in
                chosen = []
                if let data = await BestPhoto.of(items), let image = UIImage(data: data), let address = CardPhoto.address(image) { poster.photo = address } else { model.say("That photo could not be opened") }
            }
        }
        .sheet(item: $ready) { item in ShareSheet(items: [item.image]) }
    }
    private func step(_ by: Int) { let all = Poster.designs.map(\.id), now = all.firstIndex(of: poster.design) ?? 0; withAnimation(.easeOut(duration: 0.15)) { poster.design = all[(now + by + all.count) % all.count] } }
    private func design() {
        let asked = wish.trimmingCharacters(in: .whitespacesAndNewlines)
        guard asked.count > 2, busy.isEmpty else { return }
        busy = "ai"
        Task { @MainActor in
            let text = await Writer.write(Poster.prompt(asked), role: "You are a poster designer with great taste. You write short, bold and true words.", most: 180)
            poster = poster.filled(text, wish: asked)
            busy = ""
            if text == nil { model.say("Apple Intelligence is off, so these are your own words") }
        }
    }
    private func share() {
        busy = "share"
        let wanted = poster
        Task { @MainActor in let image = await page.picture(wanted.values, height: 1350); busy = ""; if let image { ready = ShareImage(image: image) } else { model.say("The poster could not be made. Try again") } }
    }
}
