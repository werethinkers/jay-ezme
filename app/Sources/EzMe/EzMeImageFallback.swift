// Pictures that Quick Look may not draw (WebP, HEIF and others): read them with ImageIO so Finder and Collections always show them.
import AppKit
import ImageIO

enum KeyDoImageFallback {
    static let pictureTypes: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tif", "tiff", "bmp", "ico"]

    static func isPicture(_ url: URL) -> Bool { pictureTypes.contains(url.pathExtension.lowercased()) }

    /// A picture no larger than `maxPixel` on its long side, or nil when the file cannot be read as a picture.
    static func thumbnail(_ url: URL, maxPixel: CGFloat) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: maxPixel, kCGImageSourceShouldCacheImmediately: true]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}
