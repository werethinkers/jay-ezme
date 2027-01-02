// Video Editor, Enhance: make a picture or a video look sharper and cleaner, and save it at HD, Full HD or 4K.
import SwiftUI
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import UniformTypeIdentifiers
import AppKit

private struct EnhanceError: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

/// What to do to every picture or video frame.
struct EnhanceSettings: Equatable {
    var auto = true          // brightness, contrast and colour balance fixed automatically
    var denoise = 0.3        // removes grain and compression blocks
    var sharpen = 0.5        // crisper edges and detail
    var colour = 0.3         // richer colours and a little more contrast
    var size = "Original"    // Original, HD, Full HD, 4K
    var ai = true            // AI super resolution: real added detail (needs the built-in model)

    static let sizes = ["Original", "HD", "Full HD", "4K"]
    /// Long side in pixels for a size name, nil for the original size.
    static func longSide(_ name: String) -> CGFloat? {
        switch name { case "HD": return 1280; case "Full HD": return 1920; case "4K": return 3840; default: return nil }
    }
    static func caption(_ name: String) -> String {
        switch name { case "HD": return "HD 720p"; case "Full HD": return "Full HD 1080p"; case "4K": return "4K Ultra HD"; default: return "Original size" }
    }
}

enum KeyDoEnhance {
    static let context = CIContext(options: [.useSoftwareRenderer: false])

    /// The scale that brings the long side to the chosen size (1 for the original).
    static func scale(for extent: CGRect, size: String) -> CGFloat {
        guard let target = EnhanceSettings.longSide(size) else { return 1 }
        let long = max(extent.width, extent.height)
        return long > 0 ? target / long : 1
    }

    /// Final size of a picture or frame, rounded to even numbers (video needs that).
    static func outputSize(for extent: CGRect, size: String) -> CGSize {
        let k = scale(for: extent, size: size)
        func even(_ v: CGFloat) -> CGFloat { max(2, (v * k / 2).rounded() * 2) }
        return CGSize(width: even(extent.width), height: even(extent.height))
    }

    /// Whether AI enlarging may run on a picture or frame of this size.
    static func aiAllowed(_ extent: CGRect, video: Bool) -> Bool {
        guard KeyDoSuperRes.shared.available else { return false }
        return max(extent.width, extent.height) <= (video ? KeyDoSuperRes.maxVideoSide : KeyDoSuperRes.maxPictureSide)
    }

    static func apply(_ source: CIImage, _ s: EnhanceSettings, video: Bool = false, enlarged: CIImage? = nil) -> CIImage {
        var image = source
        let origin = source.extent.origin
        if s.auto {
            image = KDAutoLook.better(image, redEye: false)
        }
        // AI enlarging four times adds real detail; the result is then brought to the size that was asked for.
        var usedAI = false
        if s.ai, aiAllowed(source.extent, video: video) {
            if let big = enlarged ?? KeyDoSuperRes.shared.upscale(image) { image = big; usedAI = true }
        }
        let sourceLong = max(source.extent.width, source.extent.height)
        let wanted = EnhanceSettings.longSide(s.size) ?? sourceLong
        let current = max(image.extent.width, image.extent.height)
        let k = current > 0 ? wanted / current : 1
        if abs(k - 1) > 0.001 {
            let lanczos = CIFilter.lanczosScaleTransform()
            lanczos.inputImage = image.clampedToExtent(); lanczos.scale = Float(k); lanczos.aspectRatio = 1
            if let out = lanczos.outputImage {
                let box = image.extent
                image = out.cropped(to: CGRect(x: box.origin.x * k, y: box.origin.y * k, width: box.width * k, height: box.height * k))
            }
        }
        _ = origin
        var tuned = s
        if usedAI { tuned.sharpen *= 0.5; tuned.denoise *= 0.5 }   // the model already restores detail; less is needed on top
        let area = image.extent
        if tuned.denoise > 0.01 {
            let noise = CIFilter.noiseReduction()
            noise.inputImage = image; noise.noiseLevel = Float(0.01 + 0.04 * tuned.denoise); noise.sharpness = 0.4
            image = noise.outputImage ?? image
        }
        if tuned.sharpen > 0.01 {
            let unsharp = CIFilter.unsharpMask()
            unsharp.inputImage = image; unsharp.radius = Float(1.5 + 2.0 * tuned.sharpen); unsharp.intensity = Float(0.3 + 1.2 * tuned.sharpen)
            image = unsharp.outputImage ?? image
            let detail = CIFilter.sharpenLuminance()
            detail.inputImage = image; detail.sharpness = Float(0.2 + 0.6 * tuned.sharpen)
            image = detail.outputImage ?? image
        }
        if tuned.colour > 0.01 {
            let vibrance = CIFilter.vibrance()
            vibrance.inputImage = image; vibrance.amount = Float(0.5 * tuned.colour)
            image = vibrance.outputImage ?? image
            let controls = CIFilter.colorControls()
            controls.inputImage = image; controls.contrast = Float(1 + 0.12 * tuned.colour); controls.saturation = Float(1 + 0.1 * tuned.colour); controls.brightness = 0
            image = controls.outputImage ?? image
        }
        return image.cropped(to: area)
    }
}

/// Apple's automatic correction, with a time limit. It asks a service of macOS, and that service sometimes never answers.
enum KDAutoLook {
    private final class Box: @unchecked Sendable { var image: CIImage?; var input: CIImage; let lock = NSLock(); init(_ image: CIImage) { input = image } }
    /// After one silence it is not asked again until KeyDo starts anew, so a film does not wait for every picture.
    nonisolated(unsafe) private static var silent = false

    static func better(_ image: CIImage, redEye: Bool, seconds: Double = 8) -> CIImage {
        if silent { return gentle(image) }
        let box = Box(image), done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            var made = box.input
            for filter in made.autoAdjustmentFilters(options: [.redEye: redEye]) { filter.setValue(made, forKey: kCIInputImageKey); made = filter.outputImage ?? made }
            box.lock.lock(); box.image = made; box.lock.unlock()
            done.signal()
        }
        guard done.wait(timeout: .now() + seconds) == .success else { silent = true; return gentle(image) }
        box.lock.lock(); defer { box.lock.unlock() }
        return box.image ?? image
    }
    /// A little more life in the colours and light in the shadows: safe for every photo.
    static func gentle(_ image: CIImage) -> CIImage {
        let life = CIFilter.vibrance(); life.inputImage = image; life.amount = 0.3
        let light = CIFilter.highlightShadowAdjust(); light.inputImage = life.outputImage ?? image; light.shadowAmount = 0.25; light.highlightAmount = 0.95
        return (light.outputImage ?? image).cropped(to: image.extent)
    }
}

@MainActor struct VideoEnhanceView: View {
    var clips: [Clip]
    var attachmentDirectory: URL
    var onSave: (Clip) -> Void
    var onExport: (Clip) -> Void

    @State private var sourceURL: URL?
    @State private var original: CIImage?
    @State private var shown: NSImage?
    @State private var sourceLabel = "Choose a picture or a video"
    @State private var settings = EnhanceSettings()
    @State private var comparing = false
    @State private var frameTime = 0.0
    @State private var duration = 0.0
    @State private var frameRate = 30.0
    @State private var sourceSize = CGSize.zero
    @State private var aiCache: CIImage?
    @State private var aiKey = ""
    @State private var name = "Enhanced"
    @State private var code = "enhanced"
    @State private var saveTo = "Save as shortcut"
    @State private var busy = false
    @State private var message = ""
    @State private var gifOutput = "GIF"

    private static let videoTypes = ["mp4", "mov", "m4v", "avi", "webm", "mpeg", "mpg"]
    private static let limit = 500 * 1_048_576
    private var isGifSource: Bool { sourceURL.map { KeyDoGif.isGIF($0) } ?? false }
    private var isVideoSource: Bool { sourceURL.map { Self.videoTypes.contains($0.pathExtension.lowercased()) } ?? false }
    private func isMedia(_ path: String) -> Bool {
        guard FileManager.default.fileExists(atPath: path) else { return false }
        let url = URL(fileURLWithPath: path)
        return Self.videoTypes.contains(url.pathExtension.lowercased()) || KeyDoImageFallback.isPicture(url)
    }
    /// AI detail can run on this source (the model is built in and the picture or video is not already large).
    private var aiPossible: Bool {
        KeyDoEnhance.aiAllowed(CGRect(origin: .zero, size: sourceSize), video: isVideoSource)
    }
    /// A rough time for the whole video with AI detail on, so nobody is surprised.
    private var timeNote: String {
        guard isVideoSource, aiPossible, settings.ai, duration > 0 else { return "" }
        let tiles = Double(KeyDoSuperRes.tiles(width: sourceSize.width, height: sourceSize.height))
        let seconds = duration * frameRate * tiles * 0.02
        let text = seconds < 90 ? "about \(Int(seconds.rounded(.up))) seconds" : "about \(Int((seconds / 60).rounded(.up))) minutes"
        return "This video: \(text) on a typical Mac. Keep KeyDo open while it works."
    }
    private var mediaShortcuts: [Clip] { clips.filter { clip in clip.files.contains { isMedia($0) } } }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 12) { sourceBar; previewArea }.frame(maxWidth: .infinity)
            inspector.frame(width: 300)
        }
        .padding(14)
        .task(id: "\(settings.ai)-\(settings.auto)-\(Int(settings.denoise * 20))-\(Int(settings.sharpen * 20))-\(Int(settings.colour * 20))-\(settings.size)-\(sourceURL?.path ?? "")") { await refresh() }
    }

    // MARK: Pieces

    private var sourceBar: some View {
        HStack(spacing: 8) {
            Button { openFile() } label: { Label("Upload", systemImage: "square.and.arrow.up") }.buttonStyle(.kdProminent).tint(Butter.coral)
            Menu {
                ForEach(mediaShortcuts) { clip in
                    Button("\(displayTrigger(clip.key)) \u{00B7} \(clip.name)") {
                        if let path = clip.files.first(where: { isMedia($0) }) { Task { await load(URL(fileURLWithPath: path)) } }
                    }
                }
            } label: { Label("From shortcut", systemImage: "command") }.disabled(mediaShortcuts.isEmpty)
            Spacer()
            Text(sourceLabel).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
        }
    }

    private var previewArea: some View {
        VStack(spacing: 8) {
            ZStack {
                Color.black.opacity(0.9)
                if let picture = shown {
                    Image(nsImage: comparing ? (original.flatMap { image(from: $0) } ?? picture) : picture).resizable().scaledToFit().padding(6)
                } else {
                    Text("Upload a picture, a GIF or a video to improve it.").font(ZervaFonts.text(13)).foregroundStyle(Color.white.opacity(0.85))
                }
                if comparing {
                    Text("ORIGINAL").font(ZervaFonts.text(11, .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(Color.black.opacity(0.6)))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(12)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 430)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 10) {
                Button { comparing.toggle() } label: { Label(comparing ? "Show improved" : "Compare with original", systemImage: "rectangle.split.2x1") }
                    .buttonStyle(.kdBordered).disabled(shown == nil)
                if isVideoSource && duration > 0 {
                    KDSlider(value: $frameTime, in: 0...max(0.1, duration)) { editing in if !editing { Task { await refresh() } } }
                    Text("Preview frame").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
                } else { Spacer() }
            }
        }
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Improve quality").font(ZervaFonts.text(14, .semibold))
            HStack(spacing: 6) {
                preset("Auto", EnhanceSettings(auto: true, denoise: 0.3, sharpen: 0.5, colour: 0.3, size: settings.size))
                preset("Crisp", EnhanceSettings(auto: true, denoise: 0.2, sharpen: 0.9, colour: 0.4, size: settings.size))
                preset("Clean", EnhanceSettings(auto: true, denoise: 0.8, sharpen: 0.4, colour: 0.2, size: settings.size))
                preset("Off", EnhanceSettings(auto: false, denoise: 0, sharpen: 0, colour: 0, size: settings.size))
            }
            Toggle("AI detail: sharper, cleaner, bigger", isOn: $settings.ai).toggleStyle(.kdSwitch).tint(Butter.coral).disabled(!KeyDoSuperRes.shared.available)
            Text(aiNote).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            Toggle("Fix light and colour automatically", isOn: $settings.auto).toggleStyle(.kdSwitch).tint(Butter.coral)
            slider("Clean grain and blocks", $settings.denoise)
            slider("Sharpen detail", $settings.sharpen)
            slider("Richer colour", $settings.colour)
            Divider()
            Text("Size").font(ZervaFonts.text(14, .semibold))
            KDSegmentedPicker(selection: $settings.size, options: EnhanceSettings.sizes.map { KDSegmentOption(value: $0, title: "\($0)", icon: nil) }).labelsHidden()
            Text(sizeNote).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            Divider()
            TextField("Shortcut code", text: $code).textFieldStyle(.kdField).font(.system(size: 13, design: .monospaced))
            TextField("Displayed name", text: $name).textFieldStyle(.kdField)
            KDSegmentedPicker(selection: $saveTo, options: [KDSegmentOption(value: "Save as shortcut", title: "Save as shortcut", icon: nil), KDSegmentOption(value: "Save to Desktop", title: "Save to Desktop", icon: nil)]).labelsHidden()
            if isGifSource {
                KDSegmentedPicker(selection: $gifOutput, options: [KDSegmentOption(value: "GIF", title: "Keep as GIF", icon: nil), KDSegmentOption(value: "MP4 video", title: "Make an MP4", icon: nil)]).labelsHidden()
                Button { Task { await save(convertOnly: true) } } label: { Label("Convert to MP4 only (no changes)", systemImage: "film").frame(maxWidth: .infinity) }
                    .buttonStyle(.kdBordered).disabled(busy)
            }
            Button { Task { await save() } } label: { Label(busy ? "Working\u{2026}" : "Save improved \(isVideoSource ? "video" : (isGifSource ? "GIF" : "picture"))", systemImage: "wand.and.stars").frame(maxWidth: .infinity) }
                .buttonStyle(.kdProminent).tint(Butter.coral).disabled(busy || sourceURL == nil)
            if !message.isEmpty { Text(message).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private var aiNote: String {
        if !KeyDoSuperRes.shared.available { return "The AI model is not part of this build." }
        if sourceURL != nil && !aiPossible { return "This one is already large (pictures up to \(Int(KeyDoSuperRes.maxPictureSide)) pixels, videos up to \(Int(KeyDoSuperRes.maxVideoSide))), so AI detail is skipped. The other improvements still apply." }
        let base = "Adds real detail to soft, small or compressed pictures and video, on this Mac. Nothing is sent anywhere."
        return timeNote.isEmpty ? base : base + " " + timeNote
    }

    private var sizeNote: String {
        let target = EnhanceSettings.caption(settings.size)
        guard let original else { return target }
        let extent = sourceSize.width > 0 ? CGRect(origin: .zero, size: sourceSize) : original.extent
        let out = KeyDoEnhance.outputSize(for: extent, size: settings.size)
        let up = KeyDoEnhance.scale(for: extent, size: settings.size) > 1.001
        return "\(target): \(Int(out.width)) \u{00D7} \(Int(out.height)) pixels" + (up ? ". Smaller pictures are enlarged smoothly; the detail is sharpened, not invented." : ".")
    }

    private func preset(_ title: String, _ value: EnhanceSettings) -> some View {
        Button(title) { settings = value }.buttonStyle(.kdBordered).controlSize(.small)
    }

    private func slider(_ title: String, _ value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack { Text(title).font(ZervaFonts.text(12.5)); Spacer(); Text("\(Int(value.wrappedValue * 100))%").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted) }
            KDSlider(value: value, in: 0...1).tint(Butter.coral)
        }
    }

    // MARK: Loading and preview

    private func image(from ci: CIImage) -> NSImage? {
        guard let cg = KeyDoEnhance.context.createCGImage(ci, from: ci.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .movie, .mpeg4Movie, .quickTimeMovie]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await load(url) }
    }

    private func load(_ url: URL) async {
        message = ""
        sourceURL = url
        sourceLabel = url.lastPathComponent
        aiCache = nil; aiKey = ""
        sourceSize = .zero
        frameTime = 0
        duration = 0
        if Self.videoTypes.contains(url.pathExtension.lowercased()) {
            let asset = AVURLAsset(url: url)
            if let track = try? await asset.loadTracks(withMediaType: .video).first {
                let natural = (try? await track.load(.naturalSize)) ?? .zero
                let turn = (try? await track.load(.preferredTransform)) ?? .identity
                let shownSize = natural.applying(turn)
                sourceSize = CGSize(width: abs(shownSize.width), height: abs(shownSize.height))
                let rate = (try? await track.load(.nominalFrameRate)) ?? 30
                frameRate = rate > 0 ? Double(rate) : 30
            }
            duration = ((try? await asset.load(.duration)).map { CMTimeGetSeconds($0) } ?? 0)
            if !duration.isFinite { duration = 0 }
            frameTime = min(1, duration / 2)
            original = await frame(of: asset, at: frameTime)
        } else if let picture = NSImage(contentsOf: url) ?? KeyDoImageFallback.thumbnail(url, maxPixel: 4096),
                  let cg = picture.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            original = CIImage(cgImage: cg)
            sourceSize = CGSize(width: cg.width, height: cg.height)
        } else {
            original = nil
            message = "This file could not be opened as a picture or video."
        }
    }

    private func frame(of asset: AVURLAsset, at seconds: Double) async -> CIImage? {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1920, height: 1920)
        guard let cg = try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image else { return nil }
        return CIImage(cgImage: cg)
    }

    private func refresh() async {
        guard let url = sourceURL else { shown = nil; return }
        if isVideoSource { original = await frame(of: AVURLAsset(url: url), at: frameTime) }
        guard let base = original else { shown = nil; return }
        // The preview is made on a smaller copy so it stays quick; the saved file uses the full size.
        var preview = settings
        preview.size = "Original"
        preview.ai = settings.ai && aiPossible
        let long = max(base.extent.width, base.extent.height)
        let cap: CGFloat = preview.ai ? 960 : 1600
        let shrink = long > cap ? cap / long : 1
        let source = shrink < 1 ? base.transformed(by: CGAffineTransform(scaleX: shrink, y: shrink)) : base
        var enlarged: CIImage?
        if preview.ai {
            let key = "\(url.path)-\(Int(frameTime * 10))"
            if aiKey == key, let cached = aiCache { enlarged = cached }
            else {
                message = "Adding detail\u{2026}"
                enlarged = await Task.detached(priority: .userInitiated) { KeyDoSuperRes.shared.upscale(source) }.value
                aiCache = enlarged; aiKey = key
                message = ""
            }
        }
        shown = image(from: KeyDoEnhance.apply(source, preview, video: isVideoSource, enlarged: enlarged))
    }

    // MARK: Saving

    private func save(convertOnly: Bool = false) async {
        guard let url = sourceURL else { return }
        busy = true
        message = isVideoSource ? "Improving the video\u{2026} this can take a few minutes." : "Improving the picture\u{2026}"
        defer { busy = false }
        do {
            try FileManager.default.createDirectory(at: attachmentDirectory, withIntermediateDirectories: true)
            let stem = name.lowercased().replacingOccurrences(of: "[^a-z0-9_-]+", with: "-", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            let fileStem = (stem.isEmpty ? "enhanced" : stem) + "-" + String(UUID().uuidString.prefix(6))
            let chosen = convertOnly ? EnhanceSettings(auto: false, denoise: 0, sharpen: 0, colour: 0, size: "Original", ai: false) : settings
            let output: URL
            if isVideoSource {
                if ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > Self.limit { throw EnhanceError(text: "Improving works on videos up to 500 MB.") }
                output = attachmentDirectory.appendingPathComponent(fileStem + ".mp4")
                let asset = AVURLAsset(url: url)
                guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw EnhanceError(text: "This video has no picture track.") }
                let natural = try await track.load(.naturalSize)
                let turn = try await track.load(.preferredTransform)
                let shownSize = natural.applying(turn)
                let extent = CGRect(x: 0, y: 0, width: abs(shownSize.width), height: abs(shownSize.height))
                let size = KeyDoEnhance.outputSize(for: extent, size: chosen.size)
                let composition = AVMutableVideoComposition(asset: asset, applyingCIFiltersWithHandler: { request in
                    let changed = KeyDoEnhance.apply(request.sourceImage, chosen, video: true)
                    request.finish(with: changed, context: nil)
                })
                composition.renderSize = size
                guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else { throw EnhanceError(text: "This video cannot be improved on this Mac.") }
                session.videoComposition = composition
                session.outputURL = output
                session.outputFileType = .mp4
                session.shouldOptimizeForNetworkUse = true
                let aiOn = chosen.ai && KeyDoEnhance.aiAllowed(extent, video: true)
                let progress = Task { @MainActor in
                    while !Task.isCancelled {
                        message = "Improving the video\u{2026} \(Int(session.progress * 100))%" + (aiOn ? " (adding AI detail, this takes a while)" : "")
                        try? await Task.sleep(nanoseconds: 1_000_000_000)
                    }
                }
                defer { progress.cancel() }
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    session.exportAsynchronously {
                        if session.status == .completed { continuation.resume() }
                        else { continuation.resume(throwing: session.error ?? EnhanceError(text: "The video could not be exported.")) }
                    }
                }
            } else if KeyDoGif.isGIF(url) {
                if ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 200 * 1_048_576 { throw EnhanceError(text: "GIFs up to 200 MB can be improved or converted.") }
                let asMP4 = convertOnly || gifOutput == "MP4 video"
                output = attachmentDirectory.appendingPathComponent(fileStem + (asMP4 ? ".mp4" : ".gif"))
                message = asMP4 ? "Making the MP4\u{2026}" : "Improving the GIF\u{2026}"
                try await KeyDoGif.convert(url, to: output, settings: chosen, asMP4: asMP4) { value in
                    Task { @MainActor in message = (asMP4 ? "Making the MP4\u{2026} " : "Improving the GIF\u{2026} ") + "\(Int(value * 100))%" }
                }
            } else {
                guard let picture = NSImage(contentsOf: url) ?? KeyDoImageFallback.thumbnail(url, maxPixel: 8192),
                      let cg = picture.cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw EnhanceError(text: "Open a picture first.") }
                let png: Data = try await Task.detached(priority: .userInitiated) { () throws -> Data in
                    let changed = KeyDoEnhance.apply(CIImage(cgImage: cg), chosen)
                    guard let out = KeyDoEnhance.context.createCGImage(changed, from: changed.extent) else { throw EnhanceError(text: "The picture could not be made.") }
                    guard let data = NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:]) else { throw EnhanceError(text: "The picture could not be saved.") }
                    return data
                }.value
                output = attachmentDirectory.appendingPathComponent(fileStem + ".png")
                try png.write(to: output, options: .atomic)
            }
            let cleaned = code.trimmingCharacters(in: CharacterSet(charactersIn: "/\\ ")).lowercased().replacingOccurrences(of: "[^a-z0-9_-]+", with: "-", options: .regularExpression)
            var key = normalizedTrigger("/" + (cleaned.isEmpty ? "enhanced" : cleaned))
            var serial = 2
            let base = key
            while clips.contains(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame }) { key = normalizedTrigger(base + "-\(serial)"); serial += 1 }
            let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let made = Clip(key: key, name: title.isEmpty ? output.deletingPathExtension().lastPathComponent : title,
                            text: "Enhanced \u{00B7} " + EnhanceSettings.caption(chosen.size) + (chosen.ai && aiPossible ? " \u{00B7} AI detail" : ""), group: "Sound & media", files: [output.path], directMediaPaste: true)
            if saveTo == "Save to Desktop" { onExport(made); message = "Saved to the Desktop as \(output.lastPathComponent)." }
            else { onSave(made); message = "Saved as \(displayTrigger(made.key))." }
        } catch {
            message = "Could not save: \(error.localizedDescription)"
        }
    }
}
