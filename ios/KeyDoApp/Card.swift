import Contacts
import ContactsUI
import PhotosUI
import SwiftUI
import Vision
import WebKit

/// One card. The drawings are the Mac app's own (Resources/Cards), so a card looks the same on both.
struct Card: Equatable {
    var occasion = "birthday"
    var design = "bloom"
    var name = ""
    var message = ""
    var from = UserDefaults.standard.string(forKey: "keydo.name") ?? ""
    var tone = 0
    var seed = 0
    var photo = ""
    var cut = ""
    var face: [Double] = []

    struct Choice: Identifiable, Hashable { let id: String; let title: String }
    static let occasions: [Choice] = [
        Choice(id: "birthday", title: "Birthday"), Choice(id: "thanks", title: "Thank you"), Choice(id: "congrats", title: "Congratulations"), Choice(id: "certificate", title: "Certificate"),
        Choice(id: "anniversary", title: "Anniversary"), Choice(id: "wedding", title: "Wedding"), Choice(id: "baby", title: "New baby"), Choice(id: "graduation", title: "Graduation"),
        Choice(id: "getwell", title: "Get well"), Choice(id: "newhome", title: "New home"), Choice(id: "work", title: "Work anniversary"), Choice(id: "welcome", title: "Welcome"),
        Choice(id: "farewell", title: "Farewell"), Choice(id: "love", title: "Just because"), Choice(id: "newyear", title: "New Year"),
    ]
    static let designs: [Choice] = [
        Choice(id: "bloom", title: "Flowers"), Choice(id: "sticker", title: "Sticker"), Choice(id: "cover", title: "Cover star"), Choice(id: "booth", title: "Photo booth"), Choice(id: "marker", title: "Marker"),
        Choice(id: "calendar", title: "Red day"), Choice(id: "big", title: "Too big"), Choice(id: "draft", title: "Fourth try"), Choice(id: "pretzel", title: "Not cake"),
        Choice(id: "found", title: "Found you"), Choice(id: "report", title: "Report"), Choice(id: "ring", title: "Good ring"),
    ]
    static let certificates: [Choice] = [Choice(id: "certseal", title: "Gold seal"), Choice(id: "certposter", title: "Big smile"), Choice(id: "certribbon", title: "Ribbon")]
    static let withPhoto: Set<String> = ["bloom", "booth", "cover", "sticker", "marker"]

    var isCertificate: Bool { occasion == "certificate" }
    var choices: [Choice] { isCertificate ? Card.certificates : Card.designs }
    /// A birthday design never ends up on a certificate.
    var drawn: String { choices.contains { $0.id == design } ? design : choices[0].id }
    var height: CGFloat { isCertificate ? 764 : 1350 }
    var title: String { Card.occasions.first { $0.id == occasion }?.title ?? "Card" }

    var values: [String: Any] {
        let look = drawn, day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date()), cutOut = look == "sticker" && !cut.isEmpty
        var all: [String: Any] = ["design": look, "occasion": occasion, "name": name, "message": message, "from": from, "size": isCertificate ? "wide" : "post", "tone": tone, "seed": seed, "lang": "en",
                                  "photo": !Card.withPhoto.contains(look) ? "" : cutOut ? cut : photo, "cut": cutOut, "date": String(format: "%04d-%02d-%02d", day.year ?? 2027, day.month ?? 1, day.day ?? 1)]
        if face.count == 4 { all["face"] = face }
        return all
    }
}

/// The page that draws the cards. It loads once, without a network, and only ever shows the files inside the app.
@MainActor final class CardPage: NSObject, ObservableObject, WKNavigationDelegate {
    let web: WKWebView
    private var ready = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    override init() {
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .nonPersistent()
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 360, height: 450), configuration: setup)
        super.init()
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.isUserInteractionEnabled = false
        web.navigationDelegate = self
        if let folder = Bundle.main.url(forResource: "Cards", withExtension: nil) { web.loadFileURL(folder.appendingPathComponent("cards.html"), allowingReadAccessTo: folder) }
    }
    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { Task { @MainActor in self.open() } }
    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { Task { @MainActor in self.open() } }
    private func open() { ready = true; let all = waiting; waiting = []; all.forEach { $0.resume() } }

    @discardableResult func draw(_ card: Card) async -> Bool { await draw(card.values) }
    @discardableResult func draw(_ values: [String: Any]) async -> Bool {
        if !ready { await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in waiting.append(next) } }
        let result = try? await web.callAsyncJavaScript("return await KeyDoCard.set(card)", arguments: ["card": values], contentWorld: .page)
        return (result as? Bool) ?? false
    }
    /// The finished picture, 1080 points wide.
    func picture(_ card: Card) async -> UIImage? { await picture(card.values, height: card.height) }
    func picture(_ values: [String: Any], height: CGFloat) async -> UIImage? {
        let before = web.frame
        web.frame = CGRect(x: 0, y: 0, width: 360, height: 360 * height / 1080)
        defer { web.frame = before }
        guard await draw(values) else { return nil }
        try? await Task.sleep(nanoseconds: 180_000_000)
        let setup = WKSnapshotConfiguration()
        setup.rect = web.bounds
        setup.snapshotWidth = NSNumber(value: 1080 / Double(UIScreen.main.scale))
        return try? await web.takeSnapshot(configuration: setup)
    }
}

/// Any drawing of the card files. `mark` tells SwiftUI when it changed.
struct DrawnPreview<Mark: Equatable>: UIViewRepresentable {
    let page: CardPage
    let values: [String: Any]
    let mark: Mark
    func makeUIView(context: Context) -> WKWebView { page.web }
    func updateUIView(_ view: WKWebView, context: Context) { let next = values; Task { @MainActor in await page.draw(next) } }
}

private struct CardPreview: UIViewRepresentable {
    let page: CardPage
    let card: Card
    func makeUIView(context: Context) -> WKWebView { page.web }
    func updateUIView(_ view: WKWebView, context: Context) { let next = card; Task { @MainActor in await page.draw(next) } }
}

/// Everything about a person's photo happens on this phone.
enum CardPhoto {
    static func address(_ image: UIImage, png: Bool = false) -> String? {
        let scale = min(1, 1200 / max(image.size.width, image.size.height, 1)), size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        if png { return small.pngData().map { "data:image/png;base64," + $0.base64EncodedString() } }
        return small.jpegData(compressionQuality: 0.86).map { "data:image/jpeg;base64," + $0.base64EncodedString() }
    }
    /// The photo, where its largest face is, and the person without the background.
    static func read(_ data: Data) async -> (photo: String, face: [Double], cut: String)? {
        await Task.detached(priority: .userInitiated) { () -> (photo: String, face: [Double], cut: String)? in
            guard let picture = UIImage(data: data), let photo = address(picture), let comma = photo.firstIndex(of: ","), let plain = Data(base64Encoded: String(photo[photo.index(after: comma)...])), let image = UIImage(data: plain)?.cgImage else { return nil }
            let faces = VNDetectFaceRectanglesRequest(), mask = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: image, options: [:])
            try? handler.perform([faces])
            var face: [Double] = [], cut = ""
            if let box = faces.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width })?.boundingBox { face = [Double(box.minX), Double(1 - box.maxY), Double(box.width), Double(box.height)] }
            try? handler.perform([mask])
            if let found = mask.results?.first, !found.allInstances.isEmpty, let buffer = try? found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: true) {
                let made = CIImage(cvPixelBuffer: buffer)
                if made.extent.width > 80, let drawn = CIContext().createCGImage(made, from: made.extent) { cut = address(UIImage(cgImage: drawn), png: true) ?? "" }
            }
            return (photo, face, cut)
        }.value
    }
}

/// Choosing a person needs no permission: iOS only hands over the one that was tapped.
struct PersonPicker: UIViewControllerRepresentable {
    var done: (CNContact) -> Void
    func makeCoordinator() -> Holder { Holder(done) }
    func makeUIViewController(context: Context) -> CNContactPickerViewController { let made = CNContactPickerViewController(); made.delegate = context.coordinator; return made }
    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}
    final class Holder: NSObject, CNContactPickerDelegate {
        let done: (CNContact) -> Void
        init(_ done: @escaping (CNContact) -> Void) { self.done = done }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) { done(contact) }
    }
}

struct CardView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var card: Card
    @StateObject private var page = CardPage()
    @State private var chosen: [PhotosPickerItem] = []
    @State private var writing = false
    @State private var people = false
    @State private var ready: ShareImage?
    @State private var busy = false

    var body: some View {
        KDScreen {
            VStack(spacing: 14) {
                HStack {
                    Text(card.title).font(ZervaFonts.text(26, .bold))
                    Spacer()
                    KDChip(title: "Done") { dismiss() }
                }
                CardPreview(page: page, card: card)
                    .aspectRatio(1080 / card.height, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .gesture(DragGesture(minimumDistance: 24).onEnded { move in step(move.translation.width < 0 ? 1 : -1) })
                    .accessibilityLabel("The card. Swipe for the next design")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) { ForEach(card.choices) { item in KDChip(title: item.title, chosen: card.drawn == item.id) { card.design = item.id } } }
                }
                HStack(spacing: 8) {
                    KDTextField(placeholder: "Name", text: $card.name)
                    Button { people = true } label: { Image(systemName: "person.crop.circle").font(.system(size: 20, weight: .semibold)).foregroundColor(Butter.cocoa).frame(width: 46, height: 46).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Butter.surface)) }
                        .buttonStyle(KDPressStyle()).accessibilityLabel("Choose from Contacts")
                    PhotosPicker(selection: $chosen, maxSelectionCount: 10, matching: .images) {
                        Image(systemName: card.photo.isEmpty ? "photo.badge.plus" : "photo.fill").font(.system(size: 19, weight: .semibold)).foregroundColor(Butter.cocoa).frame(width: 46, height: 46).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Butter.surface))
                    }
                    .accessibilityLabel("Choose a photo, or a few and KeyDo takes the best")
                }
                HStack(spacing: 8) {
                    KDTextField(placeholder: card.isCertificate ? "What for" : "Your words, or leave it empty", text: $card.message)
                    if !card.isCertificate {
                        Button(action: write) { HStack(spacing: 6) { Image(systemName: writing ? "ellipsis" : "sparkles"); Text("AI") }.font(ZervaFonts.text(15, .bold)).foregroundColor(Butter.onCoral).padding(.horizontal, 15).frame(height: 46).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Butter.coral)) }
                            .buttonStyle(KDPressStyle()).disabled(writing).accessibilityLabel("AI writes the words")
                    }
                }
                HStack(spacing: 8) {
                    KDTextField(placeholder: "From", text: $card.from)
                    KDChip(title: "Colours", symbol: "paintpalette") { card.tone = (card.tone + 1) % 3 }
                    KDChip(title: "Another", symbol: "arrow.triangle.2.circlepath") { card.seed += 1 }
                }
                Button { share() } label: { Text(busy ? "Making it" : "Send").frame(maxWidth: .infinity) }.buttonStyle(KDProminentStyle()).disabled(busy)
            }
            .padding(18)
        }
        .onChange(of: chosen) { _, items in
            guard !items.isEmpty else { return }
            Task { @MainActor in chosen = []; if let data = await BestPhoto.of(items) { await use(data) } else { model.say("That photo could not be opened") } }
        }
        .onChange(of: card.from) { _, name in UserDefaults.standard.set(name, forKey: "keydo.name") }
        .sheet(isPresented: $people) {
            PersonPicker { person in
                card.name = person.givenName.isEmpty ? person.organizationName : person.givenName
                if person.isKeyAvailable(CNContactImageDataKey), let data = person.imageData { Task { @MainActor in await use(data) } }
            }
            .ignoresSafeArea()
        }
        .sheet(item: $ready) { item in ShareSheet(items: [item.image]) }
    }

    private func write() {
        writing = true
        let now = card
        Task { @MainActor in
            let text = await Writer.write("Occasion: " + now.title + ". For: " + (now.name.isEmpty ? "a friend" : now.name) + "." + (now.message.isEmpty ? "" : " What matters: " + now.message + ".") + " One or two short, warm, natural sentences, at most 22 words. No name, no greeting.", role: "You write the words inside greeting cards people keep.", most: 90)
            writing = false
            if let text, !text.isEmpty, text.count < 220 { card.message = text } else { model.say("Turn on Apple Intelligence, and I write it") }
        }
    }
    private func step(_ by: Int) {
        let all = card.choices.map(\.id), now = all.firstIndex(of: card.drawn) ?? 0
        withAnimation(.easeOut(duration: 0.15)) { card.design = all[(now + by + all.count) % all.count] }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    @MainActor private func use(_ data: Data) async {
        guard let made = await CardPhoto.read(data) else { model.say("That photo could not be opened"); return }
        card.photo = made.photo; card.face = made.face; card.cut = made.cut
        if !card.isCertificate, !Card.withPhoto.contains(card.design) { card.design = "bloom" }
    }
    private func share() {
        busy = true
        let wanted = card
        Task { @MainActor in
            let image = await page.picture(wanted)
            busy = false
            if let image { ready = ShareImage(image: image) } else { model.say("The card could not be made. Try again") }
        }
    }
}

struct ShareImage: Identifiable { let id = UUID(); let image: UIImage }
/// iOS's own sheet: the person picks the app and the person, and sends it there.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
