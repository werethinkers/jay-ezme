// EzMeVideoWords.swift
// Edit a video by saying what should change: "vertical, cut the first 5 seconds, take out the pauses, captions, title Summer Sale".
// It can also follow another video: its shape, its colours and how fast it cuts. Only the style is taken, never a picture or a sound of it.
// Everything is done on this Mac with Apple's frameworks. The original stays as it is; a new file is put next to it.
import SwiftUI
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Speech
import Vision
import UniformTypeIdentifiers

struct KDFilmEdit: Equatable, Sendable {
    /// Seconds of the original that go. An end below zero counts from the end of the film.
    struct Cut: Equatable, Sendable { var from: Double; var to: Double }
    var cuts: [Cut] = []
    var dropEnd = 0.0
    var keepFirst = 0.0
    var pauses = false
    var speed = 1.0
    var mute = false
    var captions = false
    var shape = ""
    var look = ""
    var title = ""
    /// The picture comes closer and goes back every few seconds, as fast films do. 0 is off.
    var punch = 0.0
    /// What each colour is multiplied with, and how much colour there is: taken from another video.
    var gains: [Double] = []
    var colour = 1.0
    var said: [String] = []
    var empty: Bool { said.isEmpty }

    static func seconds(_ text: String) -> Double? {
        let clean = text.lowercased().trimmingCharacters(in: .whitespaces)
        if clean.contains(":") { let p = clean.split(separator: ":").compactMap { Double($0) }; return p.isEmpty ? nil : p.reduce(0) { $0 * 60 + $1 } }
        let words = ["one": 1.0, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "fifteen": 15, "twenty": 20, "thirty": 30]
        return Double(clean) ?? words[clean]
    }

    static func read(_ spoken: String) -> KDFilmEdit {
        var edit = KDFilmEdit()
        let text = spoken.replacingOccurrences(of: "\u{2019}", with: "'")
        func hits(_ pattern: String) -> [[String]] {
            guard let rule = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
            return rule.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { hit in (0..<hit.numberOfRanges).map { Range(hit.range(at: $0), in: text).map { String(text[$0]) } ?? "" } }
        }
        func has(_ pattern: String) -> Bool { !hits(pattern).isEmpty }
        let time = "(\\d+(?::\\d{2})?(?:\\.\\d+)?|one|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|thirty)"
        if let hit = hits("\\b(?:cut|remove|drop|delete|take|trim|skip)\\b[^,]{0,16}\\bfirst " + time + "? ?(?:seconds?|secs?|s)\\b").first { let end = hit[1].isEmpty ? 1 : seconds(hit[1]) ?? 0; if end > 0 { edit.cuts.append(Cut(from: 0, to: end)); edit.said.append("the first \(KDHandy.show(end)) seconds are gone") } }
        if let hit = hits("\\b(?:cut|remove|drop|delete|take|trim)\\b[^,]{0,16}\\blast " + time + "? ?(?:seconds?|secs?|s)\\b").first { let end = hit[1].isEmpty ? 1 : seconds(hit[1]) ?? 0; if end > 0 { edit.dropEnd = end; edit.said.append("the last \(KDHandy.show(end)) seconds are gone") } }
        if let hit = hits("\\b(?:keep|only)\\b[^,]{0,10}\\bfirst " + time + " ?(?:seconds?|secs?|s)\\b").first, let end = seconds(hit[1]), end > 0 { edit.keepFirst = end; edit.said.append("only the first \(KDHandy.show(end)) seconds") }
        for hit in hits("\\b(?:cut|remove|delete|take)\\b(?: out)?(?: everything| the part)? ?(?:from |between )" + time + "(?: seconds?)? (?:to|and|until) " + time) { if let from = seconds(hit[1]), let to = seconds(hit[2]), to > from { edit.cuts.append(Cut(from: from, to: to)); edit.said.append("the part from \(hit[1]) to \(hit[2]) is gone") } }
        if has("\\b(?:pauses?|silences?|silent parts?|dead air|quiet parts?|gaps)\\b") { edit.pauses = true; edit.said.append("the pauses are cut out") }
        if let hit = hits("\\b(\\d(?:\\.\\d+)?) ?(?:x|times)\\b(?: faster| as fast| speed)?").first, let speed = Double(hit[1]), speed >= 0.25, speed <= 8 { edit.speed = has("\\bslow") && speed > 1 ? 1 / speed : speed } else if has("\\b(?:twice as fast|double speed)\\b") { edit.speed = 2 } else if has("\\b(?:half speed|slow motion|slow[- ]?mo|slower)\\b") { edit.speed = 0.5 } else if has("\\b(?:faster|speed (?:it|this|the video) up|speed up)\\b") { edit.speed = 1.25 }
        if edit.speed != 1 { edit.said.append("\(KDHandy.show(edit.speed)) times the speed") }
        if has("\\b(?:mute|no sound|without sound|remove (?:the )?sound|silence it)\\b") { edit.mute = true; edit.said.append("no sound") }
        if has("\\b(?:captions?|subtitles?|words on (?:it|the screen))\\b") { edit.captions = true; edit.said.append("captions") }
        if has("\\b(?:vertical|9:16|reels?|shorts?|tiktok|story|portrait)\\b") { edit.shape = "9:16" } else if has("\\b(?:square|1:1)\\b") { edit.shape = "1:1" } else if has("\\b(?:4:5)\\b") { edit.shape = "4:5" } else if has("\\b(?:horizontal|16:9|wide(?:screen)?|landscape)\\b") { edit.shape = "16:9" }
        if !edit.shape.isEmpty { edit.said.append(edit.shape == "9:16" ? "vertical" : edit.shape == "1:1" ? "square" : edit.shape) }
        for (look, words) in [("grey", "black and white|black & white|monochrome|gr[ae]yscale"), ("warm", "warm(?:er)?|golden|sunny"), ("cool", "cool(?:er)?|cold(?:er)?|blue tone"), ("vivid", "vivid|colou?rful|pop(?:ping)?|more colou?r"), ("film", "cinematic|film look|moody|vintage|retro"), ("bright", "bright(?:er)?|light(?:er)?")] where has("\\b(?:" + words + ")\\b") { edit.look = look; edit.said.append(["grey": "black and white", "warm": "warmer colours", "cool": "cooler colours", "vivid": "stronger colours", "film": "a film look", "bright": "brighter"][look] ?? look); break }
        if has("\\b(?:zooms?|punch[- ]?ins?|dynamic|energetic)\\b") { edit.punch = 2.5; edit.said.append("small zooms") }
        if let hit = hits("\\b(?:title|headline|text|call it)\\b(?: says?| saying|:)? [\"\u{201C}]?([^,\"\u{201D}]{2,60})").first { let words = hit[1].trimmingCharacters(in: .whitespacesAndNewlines); if !words.isEmpty { edit.title = words; edit.said.append("the title \u{201C}" + words + "\u{201D}") } }
        return edit
    }

    /// Does this sentence ask to change a video? One small change is done by the tools that do just that.
    static func asked(_ spoken: String) -> Bool {
        guard spoken.range(of: "\\b(?:video|film|clip|reel|footage)\\b", options: [.regularExpression, .caseInsensitive]) != nil, spoken.range(of: "^(?:make|create|write|plan|find|search|open|play|send|post|download) (?:me )?(?:a|an|some|my) ", options: [.regularExpression, .caseInsensitive]) == nil else { return false }
        if spoken.range(of: "^(?:please )?edit (?:this |the |my |a )?(?:video|film|clip|reel)", options: [.regularExpression, .caseInsensitive]) != nil { return true }
        if spoken.range(of: "\\b(?:like|style of) (?:another|this other|that|the other)\\b", options: [.regularExpression, .caseInsensitive]) != nil { return true }
        let edit = read(spoken), starts = spoken.range(of: "^(?:make|cut|add|put|speed|remove|take|turn|give|trim|drop|slow)\\b", options: [.regularExpression, .caseInsensitive]) != nil
        return starts && (edit.said.count > 1 || edit.captions || edit.pauses)
    }

    /// The pieces that stay, in seconds of the original.
    func kept(_ length: Double, silent: [Cut] = []) -> [Cut] {
        var end = length - dropEnd
        if keepFirst > 0 { end = min(end, (cuts.first { $0.from == 0 }?.to ?? 0) + keepFirst) }
        guard end > 0.1 else { return [] }
        var pieces = [Cut(from: 0, to: end)]
        for cut in cuts + silent {
            pieces = pieces.flatMap { piece -> [Cut] in
                if cut.to <= piece.from || cut.from >= piece.to { return [piece] }
                return [Cut(from: piece.from, to: cut.from), Cut(from: cut.to, to: piece.to)].filter { $0.to - $0.from > 0.08 }
            }
        }
        return pieces
    }
}

enum KDFilmWords {
    struct Word: Sendable { var text: String; var from: Double; var to: Double }

    // MARK: Listening to the sound

    /// Where nothing is said for more than half a second. A little air stays on both sides.
    static func silences(_ asset: AVAsset) async -> [KDFilmEdit.Cut] {
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first, let reader = try? AVAssetReader(asset: asset) else { return [] }
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
        guard reader.canAdd(out) else { return [] }
        reader.add(out)
        guard reader.startReading() else { return [] }
        var levels: [Double] = [], sum = 0.0, count = 0
        while let buffer = out.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            var data = Data(count: CMBlockBufferGetDataLength(block))
            let size = data.count
            data.withUnsafeMutableBytes { room in if let base = room.baseAddress { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: size, destination: base) } }
            data.withUnsafeBytes { room in for sample in room.bindMemory(to: Int16.self) { let x = Double(sample) / 32768; sum += x * x; count += 1; if count == 800 { levels.append((sum / 800).squareRoot()); sum = 0; count = 0 } } }
        }
        return quiet(levels, step: 0.05)
    }
    /// Kept apart, so it can be checked: loudness every twentieth of a second in, quiet parts out.
    static func quiet(_ levels: [Double], step: Double) -> [KDFilmEdit.Cut] {
        guard levels.count > 20 else { return [] }
        let sorted = levels.sorted(), loud = sorted[Int(Double(sorted.count) * 0.9)], floor = sorted[Int(Double(sorted.count) * 0.1)]
        // The same noise all the time, such as music: nothing is a pause.
        guard loud > 0.01, loud > floor * 3 else { return [] }
        let limit = max(floor * 1.8, loud * 0.12)
        var cuts: [KDFilmEdit.Cut] = [], from: Int?
        for at in 0...levels.count {
            if at < levels.count, levels[at] < limit { if from == nil { from = at } } else if let start = from {
                if Double(at - start) * step > 0.55 { cuts.append(KDFilmEdit.Cut(from: start == 0 ? 0 : Double(start) * step + 0.14, to: at == levels.count ? Double(at) * step : Double(at) * step - 0.14)) }
                from = nil
            }
        }
        return cuts
    }

    static func words(_ file: URL) async -> [Word] {
        let allowed = await withCheckedContinuation { (next: CheckedContinuation<Bool, Never>) in SFSpeechRecognizer.requestAuthorization { next.resume(returning: $0 == .authorized) } }
        let id = await MainActor.run { UserDefaults.standard.string(forKey: VoiceKeys.locale) ?? "" }
        guard allowed, let ear = (id.isEmpty ? SFSpeechRecognizer() : SFSpeechRecognizer(locale: Locale(identifier: id))) ?? SFSpeechRecognizer(), ear.isAvailable else { return [] }
        let ask = SFSpeechURLRecognitionRequest(url: file)
        ask.shouldReportPartialResults = false
        ask.addsPunctuation = false
        if ear.supportsOnDeviceRecognition { ask.requiresOnDeviceRecognition = true }
        final class Once: @unchecked Sendable { var done = false; let lock = NSLock(); func first() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true } }
        let once = Once()
        return await withCheckedContinuation { (next: CheckedContinuation<[Word], Never>) in
            ear.recognitionTask(with: ask) { result, error in
                if let result, result.isFinal { if once.first() { next.resume(returning: result.bestTranscription.segments.map { Word(text: $0.substring, from: $0.timestamp, to: $0.timestamp + max(0.12, $0.duration)) }) } } else if error != nil, once.first() { next.resume(returning: []) }
            }
        }
    }
    /// Three or four words at a time, a new group after a pause.
    static func groups(_ words: [Word]) -> [[Word]] {
        var all: [[Word]] = []
        for word in words {
            if let last = all.last, last.count < 4, word.from - (last.last?.to ?? 0) < 0.45, last.map(\.text.count).reduce(0, +) + word.text.count < 22 { all[all.count - 1].append(word) } else { all.append([word]) }
        }
        return all
    }

    // MARK: Drawing on the picture

    /// The captions and the title as pictures, drawn when they are needed and kept for the next frame.
    private final class Paint: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: [String: CIImage] = [:]
        private let size: CGSize
        private let groups: [[Word]]
        private let title: String
        init(_ size: CGSize, _ groups: [[Word]], _ title: String) { self.size = size; self.groups = groups; self.title = title }

        func at(_ time: Double) -> [CIImage] {
            var list: [CIImage] = []
            if !title.isEmpty, time < 3 { list.append(image("title", [title], -1, size.width * 0.095, 0.74)) }
            if let at = groups.firstIndex(where: { group in time >= (group.first?.from ?? 0) - 0.05 && time < (group.last?.to ?? 0) + 0.3 }) {
                let group = groups[at], now = group.lastIndex { time >= $0.from - 0.05 } ?? 0
                list.append(image("\(at)-\(now)", group.map(\.text), now, size.width * (size.width < size.height ? 0.078 : 0.05), 0.2))
            }
            return list
        }
        private func image(_ key: String, _ words: [String], _ now: Int, _ points: CGFloat, _ high: CGFloat) -> CIImage {
            lock.lock(); defer { lock.unlock() }
            if let done = kept[key] { return done }
            if kept.count > 24 { kept.removeAll() }
            let made = draw(words, now, points, high)
            kept[key] = made
            return made
        }
        private func draw(_ words: [String], _ now: Int, _ points: CGFloat, _ high: CGFloat) -> CIImage {
            let font = CTFontCreateWithName("InstrumentSans-Bold" as CFString, points, nil), line = NSMutableAttributedString()
            for (at, word) in words.enumerated() {
                let colour = at == now ? CGColor(red: 1, green: 0.78, blue: 0.16, alpha: 1) : CGColor(red: 1, green: 1, blue: 1, alpha: 1)
                line.append(NSAttributedString(string: (at == 0 ? "" : " ") + word, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): colour]))
            }
            var align = CTTextAlignment.center
            let style = withUnsafePointer(to: &align) { spot -> CTParagraphStyle in
                var setting = CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: spot)
                return CTParagraphStyleCreate(&setting, 1)
            }
            line.addAttribute(NSAttributedString.Key(kCTParagraphStyleAttributeName as String), value: style, range: NSRange(location: 0, length: line.length))
            let setter = CTFramesetterCreateWithAttributedString(line), room = CGSize(width: size.width * 0.86, height: size.height * 0.4)
            let need = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(location: 0, length: 0), nil, room, nil), pad = points * 0.5
            let box = CGSize(width: ceil(room.width + pad * 2), height: ceil(need.height + pad * 2))
            guard let page = CGContext(data: nil, width: Int(box.width), height: Int(box.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return CIImage.empty() }
            let plate = CGRect(x: (box.width - need.width) / 2 - pad * 0.7, y: pad * 0.45, width: need.width + pad * 1.4, height: need.height + pad * 1.1)
            page.setFillColor(CGColor(red: 0.07, green: 0.075, blue: 0.085, alpha: 0.82))
            page.addPath(CGPath(roundedRect: plate, cornerWidth: min(points * 0.36, plate.height / 2), cornerHeight: min(points * 0.36, plate.height / 2), transform: nil))
            page.fillPath()
            CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), CGPath(rect: CGRect(x: pad, y: pad, width: room.width, height: need.height + 2), transform: nil), nil), page)
            guard let made = page.makeImage() else { return CIImage.empty() }
            return CIImage(cgImage: made).transformed(by: CGAffineTransform(translationX: (size.width - box.width) / 2, y: size.height * high - box.height / 2))
        }
    }

    // MARK: Another video as the example

    struct Style: Sendable { var shape: String; var gains: [Double]; var colour: Double; var shot: Double }
    private static func look(_ file: URL, _ most: Int = 40) async -> (mean: [Double], colour: Double, shot: Double, size: CGSize)? {
        let asset = AVURLAsset(url: file), maker = AVAssetImageGenerator(asset: asset)
        guard let length = try? await asset.load(.duration).seconds, length > 0.5 else { return nil }
        maker.appliesPreferredTrackTransform = true
        maker.maximumSize = CGSize(width: 64, height: 64)
        maker.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 10); maker.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 10)
        let span = min(length, 30), step = max(0.25, span / Double(most * 2))
        var mean = [0.0, 0, 0], colour = 0.0, frames = 0.0, cuts = 0, before: [UInt8] = [], size = CGSize.zero
        for at in stride(from: 0.1, to: span, by: step) {
            guard let frame = try? await maker.image(at: CMTime(seconds: at, preferredTimescale: 600)).image else { continue }
            size = CGSize(width: frame.width, height: frame.height)
            var pixels = [UInt8](repeating: 0, count: 16 * 16 * 4)
            guard let page = CGContext(data: &pixels, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            page.draw(frame, in: CGRect(x: 0, y: 0, width: 16, height: 16))
            var change = 0
            for at in stride(from: 0, to: pixels.count, by: 4) {
                let (r, g, b) = (Double(pixels[at]), Double(pixels[at + 1]), Double(pixels[at + 2]))
                mean[0] += r; mean[1] += g; mean[2] += b
                let high = max(r, g, b)
                colour += high > 0 ? (high - min(r, g, b)) / high : 0
                if !before.isEmpty { change += abs(Int(pixels[at]) - Int(before[at])) + abs(Int(pixels[at + 1]) - Int(before[at + 1])) + abs(Int(pixels[at + 2]) - Int(before[at + 2])) }
            }
            if !before.isEmpty, Double(change) / 768 > 38 { cuts += 1 }
            before = pixels; frames += 1
        }
        guard frames > 1 else { return nil }
        let all = frames * 256
        return (mean.map { $0 / all }, colour / all, span / Double(cuts + 1), size)
    }
    static func style(of example: URL, for file: URL) async -> Style? {
        guard let want = await look(example), let have = await look(file) else { return nil }
        let wide = want.size.width / max(1, want.size.height)
        func near(_ value: Double, _ low: Double, _ high: Double) -> Double { min(high, max(low, value)) }
        return Style(shape: wide < 0.68 ? "9:16" : wide < 0.9 ? "4:5" : wide < 1.2 ? "1:1" : "16:9", gains: zip(want.mean, have.mean).map { near($0 / max(8, $1), 0.72, 1.4) }, colour: near(want.colour / max(0.04, have.colour), 0.5, 1.6), shot: want.shot)
    }

    // MARK: Making the new film

    static func size(_ shape: String, _ now: CGSize) -> CGSize {
        switch shape {
        case "9:16": return CGSize(width: 1080, height: 1920)
        case "1:1": return CGSize(width: 1080, height: 1080)
        case "4:5": return CGSize(width: 1080, height: 1350)
        case "16:9": return CGSize(width: 1920, height: 1080)
        default: let k = min(1, 1920 / max(now.width, now.height)); return CGSize(width: (now.width * k / 2).rounded() * 2, height: (now.height * k / 2).rounded() * 2)
        }
    }

    static func make(_ file: URL, _ plan: KDFilmEdit, example: URL? = nil, to out: URL, told: @escaping @Sendable (String) -> Void) async throws {
        var edit = plan
        if let example {
            told("Looking at the other video")
            guard let style = await style(of: example, for: file) else { throw KDFileProblem("The other video could not be read") }
            if edit.shape.isEmpty { edit.shape = style.shape }
            edit.gains = style.gains; edit.colour = style.colour
            // Fast films cut every three seconds or sooner. Yours keeps its pictures, so it moves closer and back in the same rhythm.
            if style.shot < 4 { edit.punch = max(1.2, style.shot); edit.pauses = true }
        }
        let asset = AVURLAsset(url: file), length = try await asset.load(.duration).seconds
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw KDFileProblem("There is no video in " + file.lastPathComponent) }
        let (natural, turn) = try await track.load(.naturalSize, .preferredTransform), voice = try await asset.loadTracks(withMediaType: .audio).first
        if edit.pauses { told("Finding the pauses") }
        let pieces = edit.kept(length, silent: edit.pauses ? await silences(asset) : [])
        guard !pieces.isEmpty else { throw KDFileProblem("Nothing would be left of this video") }

        let mix = AVMutableComposition()
        guard let line = mix.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw KDFileProblem("This Mac cannot change this video") }
        let sound = voice != nil ? mix.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) : nil
        line.preferredTransform = turn
        var at = CMTime.zero
        for piece in pieces {
            let range = CMTimeRange(start: CMTime(seconds: piece.from, preferredTimescale: 600), end: CMTime(seconds: piece.to, preferredTimescale: 600))
            try line.insertTimeRange(range, of: track, at: at)
            if let voice, let sound { try? sound.insertTimeRange(range, of: voice, at: at) }
            at = CMTimeAdd(at, range.duration)
        }
        if edit.speed != 1 { mix.scaleTimeRange(CMTimeRange(start: .zero, duration: at), toDuration: CMTimeMultiplyByFloat64(at, multiplier: 1 / edit.speed)) }

        var groups: [[Word]] = []
        if edit.captions, sound != nil {
            told("Writing down what is said")
            let heard = FileManager.default.temporaryDirectory.appendingPathComponent("keydo-" + UUID().uuidString + ".m4a")
            defer { try? FileManager.default.removeItem(at: heard) }
            try await save(mix, AVAssetExportPresetAppleM4A, heard, .m4a, nil)
            groups = Self.groups(await words(heard))
            if groups.isEmpty { told("No words were understood, so there are no captions") }
        }
        if edit.mute, let sound { mix.removeTrack(sound) }

        let seen = natural.applying(turn), now = CGSize(width: abs(seen.width), height: abs(seen.height)), target = size(edit.shape, now)
        let middle = target.width / target.height < now.width / now.height - 0.05 ? await face(asset, length) : 0.5
        let paint = Paint(target, groups, edit.title), job = edit
        told("Making the new video")
        let change = try await AVMutableVideoComposition.videoComposition(with: mix, applyingCIFiltersWithHandler: { request in
            let time = request.compositionTime.seconds, source = request.sourceImage, box = source.extent
            var zoom = max(target.width / box.width, target.height / box.height)
            if job.punch > 0, Int(time / job.punch) % 2 == 1 { zoom *= 1.12 }
            let wide = box.width * zoom, high = box.height * zoom
            let x = min(0, max(target.width - wide, target.width / 2 - wide * middle)), y = (target.height - high) * (job.punch > 0 ? 0.42 : 0.5)
            var image = source.transformed(by: CGAffineTransform(translationX: -box.minX, y: -box.minY)).transformed(by: CGAffineTransform(scaleX: zoom, y: zoom)).transformed(by: CGAffineTransform(translationX: x, y: y))
            image = tone(image, job)
            for layer in paint.at(time) { image = layer.composited(over: image) }
            request.finish(with: image.cropped(to: CGRect(origin: .zero, size: target)), context: nil)
        })
        change.renderSize = target
        change.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2; change.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2; change.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        change.frameDuration = CMTime(value: 1, timescale: 30)
        try await save(mix, AVAssetExportPresetHighestQuality, out, .mp4, change)
    }

    private static func tone(_ image: CIImage, _ edit: KDFilmEdit) -> CIImage {
        guard !edit.look.isEmpty || edit.gains.count == 3 else { return image }
        // Core Image works in linear light, where a little contrast turns every dark place black.
        // The changes are made in the numbers a screen uses, as an editor does, and turned back after.
        let screen = CIFilter.linearToSRGBToneCurve(); screen.inputImage = image
        var made = screen.outputImage ?? image
        func control(_ colour: Float, _ light: Float, _ contrast: Float) { let filter = CIFilter.colorControls(); filter.inputImage = made; filter.saturation = colour; filter.brightness = light; filter.contrast = contrast; made = filter.outputImage ?? made }
        func gain(_ r: Double, _ g: Double, _ b: Double) { let filter = CIFilter.colorMatrix(); filter.inputImage = made; filter.rVector = CIVector(x: r, y: 0, z: 0, w: 0); filter.gVector = CIVector(x: 0, y: g, z: 0, w: 0); filter.bVector = CIVector(x: 0, y: 0, z: b, w: 0); made = filter.outputImage ?? made }
        if edit.gains.count == 3 { gain(edit.gains[0], edit.gains[1], edit.gains[2]); control(Float(edit.colour), 0, 1) }
        switch edit.look {
        case "grey": control(0, 0, 1.1)
        case "warm": gain(1.08, 1.01, 0.9)
        case "cool": gain(0.92, 1, 1.09)
        case "vivid": control(1.35, 0, 1.06)
        case "film": control(0.82, -0.02, 1.14); gain(1.04, 1, 0.95)
        case "bright": control(1.03, 0.06, 1.02)
        default: break
        }
        let back = CIFilter.sRGBToneCurveToLinear(); back.inputImage = made
        return back.outputImage ?? made
    }

    /// When a wide film becomes a tall one, the person stays in the picture.
    private static func face(_ asset: AVAsset, _ length: Double) async -> CGFloat {
        let maker = AVAssetImageGenerator(asset: asset)
        maker.appliesPreferredTrackTransform = true
        maker.maximumSize = CGSize(width: 900, height: 900)
        var places: [CGFloat] = []
        for part in [0.1, 0.25, 0.4, 0.55, 0.7, 0.85] {
            guard let frame = try? await maker.image(at: CMTime(seconds: length * part, preferredTimescale: 600)).image else { continue }
            let ask = VNDetectFaceRectanglesRequest()
            try? VNImageRequestHandler(cgImage: frame, options: [:]).perform([ask])
            if let best = ask.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }) { places.append(best.boundingBox.midX) }
        }
        return places.isEmpty ? 0.5 : places.sorted()[places.count / 2]
    }

    private static func save(_ asset: AVAsset, _ preset: String, _ out: URL, _ type: AVFileType, _ change: AVVideoComposition?) async throws {
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { throw KDFileProblem("This Mac cannot change this video") }
        session.outputURL = out
        session.outputFileType = type
        session.shouldOptimizeForNetworkUse = true
        session.audioTimePitchAlgorithm = .spectral
        session.videoComposition = change
        await session.export()
        guard session.status == .completed else { try? FileManager.default.removeItem(at: out); throw KDFileProblem("It did not work: " + (session.error?.localizedDescription ?? "unknown")) }
    }
}

/// The window around it: which video, what should change, and the result.
@MainActor enum KDFilmDesk {
    private static var busy = false
    private static func choose(_ words: String) -> URL? {
        let panel = NSOpenPanel()
        panel.message = words
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie]
        NSApp.activate(ignoringOtherApps: true)
        return panel.runModal() == .OK ? panel.url : nil
    }
    static func open(_ said: String = "") {
        guard !busy else { PillCenter.shared.say("One video is still being made"); return }
        guard let file = choose("Which video should I edit?") else { return }
        let like = said.range(of: "\\b(?:like|style of) (?:another|this other|that|the other)\\b", options: [.regularExpression, .caseInsensitive]) != nil, edit = KDFilmEdit.read(said)
        if like { copyStyle(file, edit); return }
        if !edit.empty { make(file, edit); return }
        ask(file)
    }
    private static func copyStyle(_ file: URL, _ edit: KDFilmEdit) {
        guard let example = choose("Which video has the style you like?") else { return }
        make(file, edit, example: example)
    }
    static func make(_ file: URL, _ edit: KDFilmEdit, example: URL? = nil) {
        busy = true
        PillCenter.shared.say("Editing your video. Keep working")
        let out = KDBoxFiles.beside(file, "edited", "mp4")
        Task { @MainActor in
            defer { busy = false }
            do {
                try await KDFilmWords.make(file, edit, example: example, to: out) { words in Task { @MainActor in PillCenter.shared.say(words) } }
                KDSheet.shared.show("Your video is ready", text: example != nil ? "In the shape, the colours and the rhythm of the other one." : edit.said.joined(separator: ", ").prefix(1).uppercased() + edit.said.joined(separator: ", ").dropFirst() + ".", film: out, buttons: [
                    KDSheetButton(title: "Show the file", main: true, run: { NSWorkspace.shared.activateFileViewerSelecting([out]) }),
                    KDSheetButton(title: "Change something", run: { ask(out) }),
                    KDSheetButton(title: "In another style", run: { copyStyle(file, edit) }),
                ])
            } catch { PillCenter.shared.say(String(error.localizedDescription.prefix(120))) }
        }
    }
    static func ask(_ file: URL) {
        KDSheet.shared.show("What should I change?", text: "In your own words, such as:\nvertical, cut the first 5 seconds, take out the pauses, captions, warmer, title Summer Sale", ask: "vertical with captions", answered: { words in
            let edit = KDFilmEdit.read(words)
            guard !edit.empty else { PillCenter.shared.say("I can cut, speed up, caption, reshape, colour and title a video"); return }
            KDSheet.shared.close()
            make(file, edit)
        }, buttons: [KDSheetButton(title: "Like another video") { copyStyle(file, KDFilmEdit()) }])
    }
}
