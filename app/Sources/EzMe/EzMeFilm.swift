// EzMeFilm.swift
// "Make a motion graphics video about coffee": a vertical film with moving words and drawings, made on this Mac in the background. No video AI and no cost.
import AppKit
import AVFoundation
import WebKit

struct KDFilmPlan: Equatable {
    struct Scene: Equatable { var big: String; var small: String; var theme: String }
    var scenes: [Scene]
    var brand = "", ground = "", main = ""
    var palette = 0

    /// What the writer is asked for: plain lines, which any model gets right.
    static func prompt(_ topic: String) -> String {
        "Write a short film of moving words about: \(topic)\nWrite exactly 5 lines and nothing else. Each line: a headline of 2 to 5 words, then |, then one short sentence of at most 9 words. Plain, concrete words. No hype, no invented facts, prices or numbers. The first line makes people stop. The last line says what to do next. Write in the language of the topic."
    }
    static func read(_ text: String, topic: String) -> KDFilmPlan? {
        let scenes = text.split(whereSeparator: { $0.isNewline }).compactMap { raw -> Scene? in
            let line = raw.replacingOccurrences(of: "^[\\s\\d.)*-]+", with: "", options: .regularExpression).replacingOccurrences(of: "*", with: "")
            let parts = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"")) }
            guard parts.count == 2, !parts[0].isEmpty, parts[0].count < 60 else { return nil }
            let own = KDPoster.theme(for: parts[0] + " " + parts[1])
            return Scene(big: parts[0], small: parts[1], theme: own == "any" ? KDPoster.theme(for: topic) : own)
        }
        return scenes.count >= 3 ? KDFilmPlan(scenes: Array(scenes.prefix(7))) : nil
    }
    /// With nobody to write it, the person's own words are the film.
    static func bare(_ topic: String) -> KDFilmPlan {
        let theme = KDPoster.theme(for: topic), title = topic.prefix(1).uppercased() + topic.dropFirst()
        let parts = topic.components(separatedBy: CharacterSet(charactersIn: ",.;")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let scenes = parts.count >= 3 ? parts.prefix(6).map { Scene(big: $0.prefix(1).uppercased() + $0.dropFirst(), small: "", theme: theme) } : [Scene(big: title, small: "", theme: theme), Scene(big: "Take a look", small: title, theme: "any"), Scene(big: "Tell a friend", small: title, theme: "party")]
        return KDFilmPlan(scenes: Array(scenes))
    }
    var length: Double { Double(scenes.count) * 2.6 }
    var values: [String: Any] {
        ["scenes": scenes.map { ["big": $0.big, "small": $0.small, "theme": $0.theme] }, "brand": brand, "palette": palette, "ground": ground.isEmpty ? "" : "#" + ground, "main": main.isEmpty ? "" : "#" + main]
    }
}

@MainActor final class KDFilmMaker {
    static let shared = KDFilmMaker()
    private var busy = false

    func make(_ plan: KDFilmPlan, progress: @escaping (Int) -> Void) async throws -> URL {
        guard !busy else { throw KDWriterProblem.nothingToUse("One film is still being made") }
        busy = true
        defer { busy = false }
        let size = NSSize(width: 540, height: 960), rate = 30
        let page = KDCardPage(size: size)
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = page.web
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        guard await page.film(plan.values) else { throw KDWriterProblem.nothingToUse("The film could not be drawn") }

        let folder = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let place = folder.appendingPathComponent("KeyDo", isDirectory: true)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let name = (plan.scenes.first?.big ?? "Film").components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined().prefix(40)
        let file = place.appendingPathComponent("\(name) \(UUID().uuidString.prefix(4)).mp4")
        let writer = try AVAssetWriter(outputURL: file, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1080, AVVideoHeightKey: 1920, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 9_000_000]])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: 1080, kCVPixelBufferHeightKey as String: 1920])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? URLError(.cannotCreateFile) }
        writer.startSession(atSourceTime: .zero)
        let total = Int(plan.length * Double(rate))
        for frame in 0..<total {
            guard await page.film(at: Double(frame) / Double(rate)), let picture = await page.snap(width: 1080) else { continue }
            var tries = 0
            while !input.isReadyForMoreMediaData, tries < 400 { try? await Task.sleep(nanoseconds: 5_000_000); tries += 1 }
            guard let pool = adaptor.pixelBufferPool, let buffer = Self.buffer(picture, pool) else { continue }
            if !adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(rate))) { throw writer.error ?? URLError(.cannotWriteToFile) }
            if frame % 15 == 0 { progress(frame * 100 / total) }
        }
        input.markAsFinished()
        await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in writer.finishWriting { next.resume() } }
        guard writer.status == .completed else { throw writer.error ?? URLError(.cannotWriteToFile) }
        return file
    }

    private static func buffer(_ image: CGImage, _ pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let buffer = made else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: 1080, height: 1920, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1080, height: 1920))
        return buffer
    }
}

extension KDCardPage {
    func film(_ values: [String: Any]) async -> Bool {
        await loaded()
        return await run("document.body.style.background = 'none'; await KeyDoFilm.set(film); if (KeyDoCard.fitWindow) { KeyDoFilm.at(0); KeyDoCard.fitWindow(); } return true", ["film": values])
    }
    func film(at time: Double) async -> Bool { await run("return KeyDoFilm.at(t)", ["t": time]) }

    private func run(_ script: String, _ values: [String: Any]) async -> Bool {
        await withCheckedContinuation { (next: CheckedContinuation<Bool, Never>) in
            web.callAsyncJavaScript(script, arguments: values, in: nil, in: .page) { result in
                if case .success(let value) = result { next.resume(returning: (value as? Bool) ?? false) } else { next.resume(returning: false) }
            }
        }
    }
    func snap(width: Int) async -> CGImage? {
        let setup = WKSnapshotConfiguration()
        setup.rect = web.bounds
        setup.snapshotWidth = NSNumber(value: width / 2)
        setup.afterScreenUpdates = true
        let image: NSImage? = await withCheckedContinuation { (next: CheckedContinuation<NSImage?, Never>) in
            web.takeSnapshot(with: setup) { image, _ in next.resume(returning: image) }
        }
        return image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}
