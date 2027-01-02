// EzMeMakerAI.swift
// AI inside the card and the poster window. One sentence becomes the words, the colours and the subject of a poster, and a picture when something here can draw.
// The words are written on this Mac first, so this part is free and needs no key. A picture that costs credits is only made after a yes.
import SwiftUI
import AppKit

enum KDPosterAI {
    static func prompt(_ wish: String) -> String {
        "Design one poster for: " + wish + "\nAnswer with exactly these lines and nothing else:\nTITLE: two to four strong words\nLINE: one short line, at most six words\nFOOT: the day, time and place if they were given, else empty\nTHEME: one of " + KDPoster.themes.map(\.id).joined(separator: ", ") + "\nGROUND: the background, one of " + KDPoster.grounds.joined(separator: ", ") + "\nMAIN: the letters, another one of the same list that is easy to read on it\nPICTURE: what a photo on this poster shows, in one sentence, without any text"
    }

    /// The answer on top of what was there. Nil when it is not an answer at all.
    static func read(_ text: String, wish: String, over now: KDPoster) -> (poster: KDPoster, picture: String)? {
        func part(_ name: String) -> String {
            for line in text.components(separatedBy: .newlines) {
                let bare = line.trimmingCharacters(in: CharacterSet(charactersIn: " *#-\t"))
                if bare.lowercased().hasPrefix(name.lowercased() + ":") { return String(bare.dropFirst(name.count + 1)).trimmingCharacters(in: CharacterSet(charactersIn: " *\"\u{201C}\u{201D}#")) }
            }
            return ""
        }
        let title = part("TITLE")
        guard !title.isEmpty, title.count < 60 else { return nil }
        var made = now
        made.title = title
        made.line = String(part("LINE").prefix(70))
        let foot = part("FOOT")
        // A day or place that was not in the sentence was made up.
        made.foot = known(foot, wish) ? foot : ""
        let theme = part("THEME").lowercased()
        made.theme = KDPoster.themes.contains { $0.id == theme } ? theme : KDPoster.theme(for: wish + " " + title)
        let ground = part("GROUND").uppercased(), main = part("MAIN").uppercased()
        if KDPoster.grounds.contains(ground) {
            made.ground = ground
            made.main = KDPoster.grounds.contains(main) && contrast(ground, main) >= 3 ? main : KDPoster.grounds.max { contrast(ground, $0) < contrast(ground, $1) } ?? "16181B"
        }
        made.photo = ""
        return (made, part("PICTURE"))
    }

    /// Every number in it was in the wish too, and at least one word.
    static func known(_ foot: String, _ wish: String) -> Bool {
        let parts = KDMatch.split(foot), given = Set(KDMatch.split(wish))
        guard !parts.isEmpty, foot.count < 70, !["empty", "none", "n/a"].contains(foot.lowercased()) else { return false }
        return parts.filter { $0.first?.isNumber == true }.allSatisfy { given.contains($0) } && parts.contains { given.contains($0) }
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

    static func line(for card: KDCard) -> String {
        "Write the words inside a greeting card. Occasion: " + card.occasionTitle + ". For: " + (card.name.isEmpty ? "a friend" : card.name) + "." + (card.message.isEmpty ? "" : " What matters: " + card.message + ".") + " One or two short, warm, natural sentences, at most 22 words. No name, no greeting, no quotation marks."
    }
}

@MainActor final class KDMakerAI: ObservableObject {
    static let shared = KDMakerAI()
    @Published private(set) var busy = ""
    @Published var note = ""
    /// What the picture on the poster should show. Kept until the next poster.
    @Published private(set) var picture = ""
    @Published private(set) var price: Int?

    func clear() { busy = ""; note = ""; picture = ""; price = nil }

    /// The words, colours and subject of the poster. Without any AI here the plain rules still make one.
    func poster(_ wish: String) {
        let asked = wish.trimmingCharacters(in: .whitespacesAndNewlines), tray = KDMadeTray.shared
        guard busy.isEmpty, asked.count > 2 else { return }
        busy = "Designing it"; note = ""; price = nil
        Task { @MainActor in
            defer { busy = "" }
            let text = (try? await KDWriter.write(KDPosterAI.prompt(asked), maxTokens: 260, role: "You are a poster designer with great taste. You write short, bold and true words.", free: true)) ?? ""
            if let made = KDPosterAI.read(text, wish: asked, over: tray.poster) {
                tray.poster = made.poster
                picture = made.picture.isEmpty ? asked : made.picture
            } else {
                var made = KDPoster.read("make a poster for " + asked); made.design = tray.poster.design; made.tone = tray.poster.tone; made.seed = tray.poster.seed + 1
                tray.poster = made; picture = asked
                note = "Made without AI. Turn on Apple Intelligence or add a key for better words."
            }
        }
    }

    /// A real picture behind the words. The first maker that works on this Mac.
    func draw() {
        let tray = KDMadeTray.shared, credits = CreditsCenter.shared, cost = credits.cost(.aiImage)
        guard busy.isEmpty else { return }
        if cost > credits.approvalLimit, price == nil {
            guard credits.balance >= cost else { note = "This needs \(cost) credits. You have \(credits.balance)."; return }
            price = cost; return
        }
        let words = "A striking photograph for a poster, no text, no letters, calm space at the top. " + (picture.isEmpty ? tray.poster.title : picture)
        let approved = price != nil
        price = nil; busy = "Drawing it"; note = ""
        credits.approvedInPopup = approved
        Task { @MainActor in
            defer { busy = ""; credits.approvedInPopup = false }
            var problem = ""
            for way in KDPictureWay.all() {
                do {
                    let data: Data? = try await withThrowingTaskGroup(of: Data?.self) { group in
                        group.addTask { @MainActor in try await way.make(words) }
                        group.addTask { try await Task.sleep(nanoseconds: 120_000_000_000); throw KDPictureTimeout() }
                        defer { group.cancelAll() }
                        return try await group.next() ?? nil
                    }
                    guard let data, !data.isEmpty else { continue }
                    let place = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDo-" + UUID().uuidString + ".png")
                    guard (try? data.write(to: place)) != nil, let address = KDCard.dataAddress(place) else { continue }
                    tray.poster.photo = address
                    return
                } catch { if problem.isEmpty { problem = error.localizedDescription } }
            }
            note = problem.isEmpty ? "Nothing here can draw yet. Use Google Flow, or add a picture key in Settings." : String(problem.prefix(110))
        }
    }

    /// "Happy birthday" in better words, for the card that is open.
    func words() {
        let tray = KDCardTray.shared, card = tray.card
        guard busy.isEmpty else { return }
        busy = "Writing"
        Task { @MainActor in
            defer { busy = "" }
            guard let text = try? await KDWriter.write(KDPosterAI.line(for: card), maxTokens: 90, role: "You write greeting cards people keep.", free: true), case let line = text.trimmingCharacters(in: CharacterSet(charactersIn: " \n\"\u{201C}\u{201D}")), !line.isEmpty, line.count < 220 else { PillCenter.shared.say("Turn on Apple Intelligence or add a key, and I write it"); return }
            if tray.card.name == card.name { tray.card.message = line }
        }
    }
}
