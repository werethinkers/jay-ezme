// EzMeGifTools.swift
// GIF to MP4 and GIF enhancement, frame by frame, all on this Mac.
// Reads every frame and its delay with ImageIO, improves each frame with KeyDoEnhance (the same steps and
// AI detail as pictures and videos), then writes either a new GIF or an H.264 MP4 with the same timing.
import Foundation
import AVFoundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers

struct GifToolError: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

enum KeyDoGif {
    static let maxFrames = 800

    static func isGIF(_ url: URL) -> Bool { url.pathExtension.lowercased() == "gif" }

    /// Seconds a frame stays on screen (browsers treat tiny values as 0.1 s, so do we).
    private static func delay(_ source: CGImageSource, _ index: Int) -> Double {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] else { return 0.1 }
        let value = (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
        return value < 0.02 ? 0.1 : value
    }

    /// Converts a GIF. `settings` is applied to every frame (pass an all-off value to only convert).
    /// Runs on a background thread; `progress` is called with 0...1.
    static func convert(_ url: URL, to output: URL, settings: EnhanceSettings, asMP4: Bool, progress: @escaping @Sendable (Double) -> Void) async throws {
        try await Task.detached(priority: .userInitiated) {
            try run(url, to: output, settings: settings, asMP4: asMP4, progress: progress)
        }.value
    }

    private static func run(_ url: URL, to output: URL, settings: EnhanceSettings, asMP4: Bool, progress: @Sendable (Double) -> Void) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw GifToolError(text: "This GIF could not be opened.") }
        let count = min(CGImageSourceGetCount(source), maxFrames)
        guard count > 0 else { throw GifToolError(text: "This GIF has no pictures in it.") }
        try? FileManager.default.removeItem(at: output)

        func improved(_ index: Int) -> CIImage? {
            guard let cg = CGImageSourceCreateImageAtIndex(source, index, nil) else { return nil }
            return KeyDoEnhance.apply(CIImage(cgImage: cg), settings, video: true)
        }
        guard let first = improved(0) else { throw GifToolError(text: "The first picture of this GIF could not be read.") }
        let width = max(2, Int((first.extent.width / 2).rounded()) * 2)
        let height = max(2, Int((first.extent.height / 2).rounded()) * 2)

        if asMP4 {
            let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: max(2_000_000, width * height * 4), AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel]
            ])
            input.expectsMediaDataInRealTime = false
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height])
            guard writer.canAdd(input) else { throw GifToolError(text: "This Mac cannot make an MP4 of this size.") }
            writer.add(input)
            guard writer.startWriting() else { throw writer.error ?? GifToolError(text: "The MP4 could not be started.") }
            writer.startSession(atSourceTime: .zero)
            var time = 0.0
            for index in 0..<count {
                guard let frame = index == 0 ? first : improved(index) else { continue }
                var buffer: CVPixelBuffer?
                CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &buffer)
                guard let target = buffer else { throw GifToolError(text: "Not enough memory to make the MP4.") }
                let fit = frame.transformed(by: CGAffineTransform(translationX: -frame.extent.origin.x, y: -frame.extent.origin.y))
                    .transformed(by: CGAffineTransform(scaleX: CGFloat(width) / frame.extent.width, y: CGFloat(height) / frame.extent.height))
                KeyDoEnhance.context.render(fit, to: target, bounds: CGRect(x: 0, y: 0, width: width, height: height), colorSpace: CGColorSpaceCreateDeviceRGB())
                while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
                adaptor.append(target, withPresentationTime: CMTime(seconds: time, preferredTimescale: 600))
                time += delay(source, index)
                progress(Double(index + 1) / Double(count))
            }
            input.markAsFinished()
            writer.endSession(atSourceTime: CMTime(seconds: time, preferredTimescale: 600))
            let done = DispatchSemaphore(value: 0)
            writer.finishWriting { done.signal() }
            done.wait()
            if writer.status != .completed { throw writer.error ?? GifToolError(text: "The MP4 could not be saved.") }
        } else {
            guard let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.gif.identifier as CFString, count, nil) else { throw GifToolError(text: "The GIF could not be created.") }
            CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for index in 0..<count {
                guard let frame = index == 0 ? first : improved(index),
                      let cg = KeyDoEnhance.context.createCGImage(frame, from: frame.extent) else { continue }
                CGImageDestinationAddImage(destination, cg, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay(source, index)]] as CFDictionary)
                progress(Double(index + 1) / Double(count))
            }
            guard CGImageDestinationFinalize(destination) else { throw GifToolError(text: "The GIF could not be saved.") }
        }
    }
}
