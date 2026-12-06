// AI super-resolution for the Video Editor's Enhance tab. A Real-ESRGAN "general x4v3" model, converted to Core ML and built into the
// app, runs on the Mac's Neural Engine or GPU: it adds real detail to soft or small pictures and video frames. No internet, no account.
import Foundation
import CoreML
import CoreImage
import CoreVideo

final class KeyDoSuperRes: @unchecked Sendable {
    static let shared = KeyDoSuperRes()

    static let tile = 128      // the model works on 128 pixel squares and makes 512 pixel squares
    static let margin = 8      // each square overlaps its neighbours so no seams show
    static let factor = 4
    /// Largest picture side the app enlarges with AI. Four times this is the working size.
    static let maxPictureSide: CGFloat = 1600
    static let maxVideoSide: CGFloat = 1280

    private let lock = NSLock()
    private var model: MLModel?
    private var inputBuffer: CVPixelBuffer?
    private let context = CIContext(options: [.useSoftwareRenderer: false])
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    private var modelURL: URL? { Bundle.main.url(forResource: "KeyDoSuperRes", withExtension: "mlmodelc") }
    var available: Bool { modelURL != nil }

    /// How many 128 pixel squares a frame of this size needs.
    static func tiles(width: CGFloat, height: CGFloat) -> Int {
        let step = CGFloat(tile - 2 * margin)
        return Int(ceil(width / step)) * Int(ceil(height / step))
    }

    private func loadModel() -> MLModel? {
        if let model { return model }
        guard let url = modelURL else { return nil }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        model = try? MLModel(contentsOf: url, configuration: configuration)
        return model
    }

    private func makeBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:], kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true]
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        return buffer
    }

    /// The picture enlarged four times with real added detail, or nil when the model is not available or fails.
    func upscale(_ source: CIImage) -> CIImage? {
        lock.lock(); defer { lock.unlock() }
        guard let model = loadModel() else { return nil }
        let extent = source.extent.integral
        let width = Int(extent.width), height = Int(extent.height)
        guard width > 0, height > 0 else { return nil }
        let tile = Self.tile, margin = Self.margin, factor = Self.factor
        let step = tile - 2 * margin
        // The source moved to the origin and extended by repeating its edge, so squares at the border have real pixels around them.
        let moved = source.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
        let padded = moved.clampedToExtent()
        if inputBuffer == nil { inputBuffer = makeBuffer(width: tile, height: tile) }
        guard let input = inputBuffer, let destination = makeBuffer(width: width * factor, height: height * factor) else { return nil }
        CVPixelBufferLockBaseAddress(destination, [])
        defer { CVPixelBufferUnlockBaseAddress(destination, []) }
        guard let destinationBase = CVPixelBufferGetBaseAddress(destination) else { return nil }
        let destinationRow = CVPixelBufferGetBytesPerRow(destination)
        var y0 = 0
        while y0 < height {
            let coreH = min(step, height - y0)
            var x0 = 0
            while x0 < width {
                let coreW = min(step, width - x0)
                let region = CGRect(x: x0 - margin, y: y0 - margin, width: tile, height: tile)
                let square = padded.cropped(to: region).transformed(by: CGAffineTransform(translationX: -region.origin.x, y: -region.origin.y))
                context.render(square, to: input, bounds: CGRect(x: 0, y: 0, width: tile, height: tile), colorSpace: colorSpace)
                guard let provider = try? MLDictionaryFeatureProvider(dictionary: ["input": MLFeatureValue(pixelBuffer: input)]),
                      let result = try? model.prediction(from: provider),
                      let output = result.featureValue(for: "output")?.imageBufferValue else { return nil }
                guard CVPixelBufferGetPixelFormatType(output) == kCVPixelFormatType_32BGRA,
                      CVPixelBufferGetWidth(output) == tile * factor, CVPixelBufferGetHeight(output) == tile * factor else { return nil }
                CVPixelBufferLockBaseAddress(output, .readOnly)
                if let outBase = CVPixelBufferGetBaseAddress(output) {
                    let outRow = CVPixelBufferGetBytesPerRow(output)
                    let outHeight = CVPixelBufferGetHeight(output)
                    // Rows are stored top first: the core of the square starts (tile - margin - coreH) pixels below its top.
                    let firstRow = (tile - margin - coreH) * factor
                    let destTop = (height - (y0 + coreH)) * factor
                    let bytes = coreW * factor * 4
                    for row in 0..<(coreH * factor) where firstRow + row < outHeight {
                        let from = outBase + (firstRow + row) * outRow + margin * factor * 4
                        let to = destinationBase + (destTop + row) * destinationRow + x0 * factor * 4
                        memcpy(to, from, bytes)
                    }
                }
                CVPixelBufferUnlockBaseAddress(output, .readOnly)
                x0 += step
            }
            y0 += step
        }
        let enlarged = CIImage(cvPixelBuffer: destination, options: [.colorSpace: colorSpace])
        return enlarged.transformed(by: CGAffineTransform(translationX: extent.origin.x * CGFloat(factor), y: extent.origin.y * CGFloat(factor)))
    }
}
