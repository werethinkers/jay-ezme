// EzMeCarousel.swift
// "Make a carousel about five ways to sell more coffee": up to seven slides that belong together, drawn like the posters, 1080 by 1350, ready for Instagram and LinkedIn.
import SwiftUI
import AppKit

struct KDCarousel: Equatable {
    struct Slide: Equatable { var big: String; var small: String }
    var slides: [Slide]
    var topic = ""

    static func prompt(_ topic: String) -> String {
        "Write a social media carousel about: \(topic)\nWrite 6 lines and nothing else. Each line: a headline of 2 to 6 words, then |, then one sentence of at most 14 words that says something useful. Line 1 makes people want to swipe. Lines 2 to 5 give one point each. Line 6 says what to do next. Plain, concrete words. No hype, no hashtags, no invented numbers. Write in the language of the topic."
    }
    static func read(_ text: String, topic: String) -> KDCarousel? {
        let slides = text.split(whereSeparator: { $0.isNewline }).compactMap { raw -> Slide? in
            let line = raw.replacingOccurrences(of: "^[\\s\\d.)*-]+", with: "", options: .regularExpression).replacingOccurrences(of: "*", with: "")
            let parts = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"")) }
            guard parts.count == 2, !parts[0].isEmpty, parts[0].count < 70 else { return nil }
            return Slide(big: parts[0], small: parts[1])
        }
        return slides.count >= 3 ? KDCarousel(slides: Array(slides.prefix(7)), topic: topic) : nil
    }
    /// The slides as posters: one look, the subject drawn on each, and a count at the foot.
    func posters(brand: KDBrand?, tone: Int) -> [KDPoster] {
        let theme = KDPoster.theme(for: topic)
        return slides.enumerated().map { index, slide in
            var one = KDPoster()
            // The first and the last stop the thumb, the ones between are calm to read.
            one.design = index == 0 || index == slides.count - 1 ? "huge" : "paper"
            one.title = slide.big
            one.line = slide.small
            one.foot = index == slides.count - 1 ? "" : "\(index + 1) / \(slides.count)"
            let own = KDPoster.theme(for: slide.big + " " + slide.small)
            one.theme = own == "any" ? theme : own
            one.tone = tone
            one.seed = index
            if let brand { one = KDBrands.dress(one, brand); one.photo = "" }
            return one
        }
    }

    @MainActor static func make(_ posters: [KDPoster], name: String, progress: (Int) -> Void) async -> (folder: URL, files: [URL], sheet: NSImage)? {
        let base = (FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory).appendingPathComponent("KeyDo", isDirectory: true)
        let clean = name.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined().prefix(40).trimmingCharacters(in: .whitespaces)
        let folder = base.appendingPathComponent("Carousel " + clean + " " + UUID().uuidString.prefix(4), isDirectory: true)
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return nil }
        var files: [URL] = [], images: [NSImage] = []
        for (index, poster) in posters.enumerated() {
            guard let data = await KDCardMaker.shared.png(poster), let image = NSImage(data: data) else { return nil }
            let file = folder.appendingPathComponent("\(index + 1).png")
            guard (try? data.write(to: file)) != nil else { return nil }
            files.append(file)
            images.append(image)
            progress(index + 1)
        }
        return (folder, files, strip(images))
    }
    /// All slides in one picture, to look at.
    static func strip(_ images: [NSImage]) -> NSImage {
        let across = min(4, images.count), down = (images.count + across - 1) / max(1, across), wide: CGFloat = 270, tall: CGFloat = 338, gap: CGFloat = 12
        let size = NSSize(width: CGFloat(across) * (wide + gap) - gap, height: CGFloat(down) * (tall + gap) - gap)
        return NSImage(size: size, flipped: true) { _ in
            for (index, image) in images.enumerated() {
                let place = NSRect(x: CGFloat(index % across) * (wide + gap), y: CGFloat(index / across) * (tall + gap), width: wide, height: tall)
                image.draw(in: place, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            return true
        }
    }
}
