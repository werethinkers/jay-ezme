// EzMeToolBoxFiles.swift
// Pictures, PDFs, videos and files. The original always stays: the result is a new file next to it (or in Downloads when that folder is closed).
// Renaming and tidying move files and never delete one. Every move is written down, and "Undo the last file change" takes it back.
import SwiftUI
import AppKit
import PDFKit
import AVFoundation
import Vision
import CryptoKit
import ImageIO
import UniformTypeIdentifiers
import CoreImage.CIFilterBuiltins

struct KDFileProblem: LocalizedError { let words: String; init(_ words: String) { self.words = words }; var errorDescription: String? { words } }

enum KDBoxFiles {
    typealias Made = KDBoxDo.Made
    static var home: URL { FileManager.default.homeDirectoryForCurrentUser }
    static var downloads: URL { FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? home.appendingPathComponent("Downloads") }
    static var desktop: URL { FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first ?? home.appendingPathComponent("Desktop") }
    static var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? home.appendingPathComponent("Documents") }

    static func stamp(_ date: Date = Date(), time: Bool = true) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = time ? "yyyy-MM-dd HH.mm.ss" : "yyyy-MM-dd"
        return format.string(from: date)
    }
    static func size(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

    /// A name that is not used yet: "Photo small.jpg", "Photo small 2.jpg".
    static func free(_ url: URL) -> URL {
        guard FileManager.default.fileExists(atPath: url.path) else { return url }
        let folder = url.deletingLastPathComponent(), end = url.pathExtension, name = url.deletingPathExtension().lastPathComponent
        for number in 2..<10_000 {
            let next = folder.appendingPathComponent(name + " \(number)" + (end.isEmpty ? "" : "." + end))
            if !FileManager.default.fileExists(atPath: next.path) { return next }
        }
        return folder.appendingPathComponent(UUID().uuidString + (end.isEmpty ? "" : "." + end))
    }

    /// Next to the original, with a word that says what was done.
    static func beside(_ url: URL, _ word: String, _ end: String) -> URL {
        let folder = url.deletingLastPathComponent(), open = FileManager.default.isWritableFile(atPath: folder.path) ? folder : downloads
        let name = url.deletingPathExtension().lastPathComponent + (word.isEmpty ? "" : " " + word)
        return free(open.appendingPathComponent(name + (end.isEmpty ? "" : "." + end)))
    }

    static func save(_ text: String, named name: String) throws -> URL {
        let file = free(downloads.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-") + " " + stamp() + ".txt"))
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    static func matches(_ url: URL, _ hint: String) -> Bool {
        let wanted = hint.split(separator: ",").map(String.init)
        var folder: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &folder)
        if wanted.contains("any") || wanted.contains("none") || wanted.isEmpty { return true }
        if folder.boolValue { return wanted.contains("folder") }
        let type = UTType(filenameExtension: url.pathExtension.lowercased())
        return wanted.contains { want in
            switch want {
            case "image": return type?.conforms(to: .image) == true
            case "pdf": return type?.conforms(to: .pdf) == true
            case "movie": return type?.conforms(to: .movie) == true || type?.conforms(to: .video) == true
            case "audio": return type?.conforms(to: .audio) == true
            case "zip": return ["zip"].contains(url.pathExtension.lowercased())
            case "text": return type?.conforms(to: .text) == true || ["md", "log", "csv", "json"].contains(url.pathExtension.lowercased())
            case "document": return ["docx", "doc", "rtf", "rtfd", "txt", "html", "htm", "odt", "md", "webarchive", "wordml"].contains(url.pathExtension.lowercased())
            default: return false
            }
        }
    }
    static func wants(_ hint: String) -> String {
        ["image": "a picture", "pdf": "a PDF", "movie": "a video", "movie,audio": "a video or a sound", "zip": "a zip file", "text": "text files", "document": "a document", "document,pdf": "a document or a PDF", "folder": "a folder"][hint] ?? "files"
    }

    // MARK: The list of jobs

    static func run(_ job: [String: Any], _ given: [URL]) async throws -> Made {
        let kind = job["do"] as? String ?? ""
        let words = { (key: String) -> String in job[key] as? String ?? "" }
        let number = { (key: String) -> Double in (job[key] as? NSNumber)?.doubleValue ?? 0 }
        let hint = hints[kind] ?? "any"
        let files = given.filter { matches($0, hint) }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        if hint != "none", files.isEmpty { throw KDFileProblem(given.isEmpty ? "Choose " + wants(hint) + " first" : "This needs " + wants(hint)) }
        if !kind.hasPrefix("film"), !kind.hasPrefix("sound") {
            let work = Work(kind: kind, files: files, words: ["type": words("type"), "look": words("look"), "words": words("words"), "place": words("place"), "password": words("password"), "name": words("name"), "find": words("find"), "to": words("to"), "text": words("text")],
                            numbers: ["size": number("size"), "quality": number("quality"), "wide": number("wide"), "high": number("high"), "by": number("by"), "percent": number("percent"), "gap": number("gap"), "dots": number("dots"), "from": number("from"), "start": number("start"), "days": number("days")],
                            down: job["down"] as? Bool ?? false, pages: (job["pages"] as? [NSNumber] ?? []).map { $0.intValue }, colour: (job["colour"] as? [NSNumber] ?? []).map { $0.doubleValue }, inside: job["inside"] as? [String] ?? [])
            // The Mac's own programs are waited for; everything else is heavy work and stays off the main thread.
            if let made = try await outside(work) { return made }
            return try await Task.detached(priority: .userInitiated) { try plain(work) }.value
        }
        return try await film(kind, files, job)
    }

    private static let hints: [String: String] = {
        var all: [String: String] = [:]
        for name in ["pic-type", "pic-size", "pic-light", "pic-crop", "pic-fit", "pic-cut-out", "pic-turn", "pic-mirror", "pic-look", "pic-round", "pic-clean", "pic-info", "pic-text", "pic-code", "pic-colours", "pic-join", "pic-sheet", "pic-icons", "pic-pdf", "pic-mark"] { all[name] = "image" }
        for name in ["pdf-join", "pdf-pages", "pdf-drop", "pdf-split", "pdf-turn", "pdf-back", "pdf-small", "pdf-words", "pdf-pictures", "pdf-lock", "pdf-open", "pdf-numbers", "pdf-mark", "pdf-info"] { all[name] = "pdf" }
        for name in ["film-size", "film-mp4", "film-sound", "film-mute", "film-gif", "film-frame", "film-join", "film-fast", "film-words"] { all[name] = "movie" }
        for name in ["film-cut", "film-info", "sound-type"] { all[name] = "movie,audio" }
        for name in ["doubles", "biggest", "oldest", "sort-kind", "sort-month", "tree"] { all[name] = "folder" }
        for name in ["new-text", "new-folder", "undo"] { all[name] = "none" }
        all["unzip"] = "zip"; all["doc-type"] = "document"; all["file-words"] = "document,pdf"; all["join-text"] = "text"
        return all
    }()

    struct Work: @unchecked Sendable {
        var kind: String, files: [URL], words: [String: String], numbers: [String: Double], down: Bool, pages: [Int], colour: [Double], inside: [String]
        func number(_ key: String) -> CGFloat { CGFloat(numbers[key] ?? 0) }
        func word(_ key: String) -> String { words[key] ?? "" }
    }

    // MARK: With the Mac's own programs

    private static func outside(_ work: Work) async throws -> Made? {
        let files = work.files
        switch work.kind {
        case "zip":
            let folder = files[0].deletingLastPathComponent()
            guard files.allSatisfy({ $0.deletingLastPathComponent() == folder }) else { throw KDFileProblem("Choose files from one folder") }
            let out = files.count == 1 ? beside(files[0], "", "zip") : free((FileManager.default.isWritableFile(atPath: folder.path) ? folder : downloads).appendingPathComponent("Files " + stamp(time: false) + ".zip"))
            let done = files.count == 1 ? await KDShell.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", files[0].path, out.path], limit: 1800) : await KDShell.run("/usr/bin/zip", ["-r", "-X", "-q", out.path] + files.map { "./" + $0.lastPathComponent }, in: folder, limit: 1800)
            guard done.code == 0 else { throw KDFileProblem("The files could not be packed") }
            return Made(files: [out])
        case "unzip":
            var made: [URL] = []
            for file in files {
                let out = beside(file, "", "")
                try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
                let done = await KDShell.run("/usr/bin/ditto", ["-x", "-k", file.path, out.path], limit: 1800)
                guard done.code == 0 else { throw KDFileProblem(file.lastPathComponent + " could not be opened. It may need a password") }
                made.append(out)
            }
            return Made(files: made)
        case "doc-type":
            var made: [URL] = []
            for file in files {
                let end = work.word("type"), out = beside(file, "", end)
                var arguments = ["-convert", end, "-output", out.path, file.path]
                if ["md", "txt"].contains(file.pathExtension.lowercased()) { arguments = ["-format", "txt", "-inputencoding", "UTF-8"] + arguments }
                let done = await KDShell.run("/usr/bin/textutil", arguments, limit: 120)
                guard done.code == 0, FileManager.default.fileExists(atPath: out.path) else { throw KDFileProblem(file.lastPathComponent + " could not be changed") }
                made.append(out)
            }
            return Made(files: made)
        case "file-words":
            var lines: [String] = [], total = 0
            for file in files {
                let text: String
                if file.pathExtension.lowercased() == "pdf" { text = PDFDocument(url: file)?.string ?? "" } else { text = (await KDShell.run("/usr/bin/textutil", ["-convert", "txt", "-stdout", file.path], limit: 120)).out }
                var count = 0
                text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in count += 1 }
                total += count
                lines.append(count.formatted(.number.locale(Locale(identifier: "en_US"))) + " words  " + file.lastPathComponent)
            }
            if files.count > 1 { lines.append(total.formatted(.number.locale(Locale(identifier: "en_US"))) + " words together") }
            return Made(text: lines.joined(separator: "\n"))
        default: return nil
        }
    }

    // MARK: Pictures

    /// The picture the right way up, whatever the camera did.
    static func picture(_ url: URL, most: CGFloat = 0) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return nil }
        let long = max((info[kCGImagePropertyPixelWidth] as? CGFloat) ?? 0, (info[kCGImagePropertyPixelHeight] as? CGFloat) ?? 0)
        guard long > 0 else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: most > 0 ? min(most, long) : long]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func write(_ image: CGImage, _ url: URL, quality: CGFloat = 0.9) throws {
        let type: UTType = ["jpg": .jpeg, "jpeg": .jpeg, "heic": .heic, "tiff": .tiff, "tif": .tiff, "gif": .gif][url.pathExtension.lowercased()] ?? .png
        var picture = image
        // These kinds have no clear parts, so clear becomes white and not black.
        if type == .jpeg || type == .heic, ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo), let flat = draw(image.width, image.height, { context, box in context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(box); context.draw(image, in: box) }) { picture = flat }
        guard let out = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else { throw KDFileProblem("This Mac cannot write " + url.pathExtension.uppercased()) }
        CGImageDestinationAddImage(out, picture, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(out) else { throw KDFileProblem("The picture could not be saved") }
    }

    static func draw(_ width: Int, _ height: Int, _ work: (CGContext, CGRect) -> Void) -> CGImage? {
        guard width > 0, height > 0, width < 40_000, height < 40_000, let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        work(context, CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// The kind the original has, when this Mac can write it.
    private static func end(_ url: URL, clear: Bool = false) -> String { let own = url.pathExtension.lowercased(); return clear ? "png" : ["jpg", "jpeg", "png", "heic", "tiff", "tif"].contains(own) ? own : "png" }

    private static func text(_ words: String, _ size: CGFloat, _ colour: NSColor) -> NSAttributedString { NSAttributedString(string: words, attributes: [.font: NSFont(name: "InstrumentSans-Bold", size: size) ?? NSFont.boldSystemFont(ofSize: size), .foregroundColor: colour]) }
    private static func put(_ words: NSAttributedString, at point: CGPoint, in context: CGContext) {
        let before = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        words.draw(at: point)
        NSGraphicsContext.current = before
    }

    private static func each(_ work: Work, _ word: String, clear: Bool = false, quality: CGFloat = 0.92, to type: String? = nil, _ change: (CGImage, URL) throws -> CGImage?) throws -> Made {
        var made: [URL] = []
        for file in work.files {
            try autoreleasepool {
                guard let image = picture(file) else { throw KDFileProblem(file.lastPathComponent + " is not a picture this Mac can read") }
                guard let next = try change(image, file) else { throw KDFileProblem(file.lastPathComponent + " could not be changed") }
                let out = beside(file, word, type ?? end(file, clear: clear))
                try write(next, out, quality: quality)
                made.append(out)
            }
        }
        return Made(files: made)
    }

    private static func plain(_ work: Work) throws -> Made {
        let files = work.files
        switch work.kind {
        case "pic-type": return try each(work, "", to: work.word("type")) { image, _ in image }
        case "pic-size": return try each(work, "small") { image, _ in
            let long = CGFloat(max(image.width, image.height)), scale = min(1, work.number("size") / long)
            return draw(max(1, Int((CGFloat(image.width) * scale).rounded())), max(1, Int((CGFloat(image.height) * scale).rounded()))) { $0.draw(image, in: $1) }
        }
        case "pic-light":
            var made: [URL] = [], before: Int64 = 0, after: Int64 = 0
            for file in files {
                guard let image = picture(file) else { throw KDFileProblem(file.lastPathComponent + " is not a picture this Mac can read") }
                let out = beside(file, "light", "jpg")
                try write(image, out, quality: work.number("quality") / 100)
                before += weight(file); after += weight(out); made.append(out)
            }
            return Made(files: made, note: size(before) + " is now " + size(after))
        case "pic-crop": return try each(work, "\(Int(work.number("wide")))x\(Int(work.number("high")))") { image, _ in
            let w = CGFloat(image.width), h = CGFloat(image.height), want = work.number("wide") / work.number("high")
            let box = w / h > want ? CGSize(width: h * want, height: h) : CGSize(width: w, height: w / want)
            return image.cropping(to: CGRect(x: ((w - box.width) / 2).rounded(), y: ((h - box.height) / 2).rounded(), width: box.width.rounded(.down), height: box.height.rounded(.down)))
        }
        case "pic-fit": return try each(work, "\(Int(work.number("wide")))x\(Int(work.number("high")))") { image, _ in
            let w = CGFloat(image.width), h = CGFloat(image.height), want = work.number("wide") / work.number("high")
            let all = w / h > want ? CGSize(width: w, height: w / want) : CGSize(width: h * want, height: h)
            let c = work.colour.count == 3 ? work.colour.map { CGFloat($0 / 255) } : [1, 1, 1]
            return draw(Int(all.width.rounded()), Int(all.height.rounded())) { context, box in
                context.setFillColor(CGColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: 1)); context.fill(box)
                context.draw(image, in: CGRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h))
            }
        }
        case "pic-turn": return try each(work, "turned") { image, _ in
            let by = Int(work.number("by")), side = by % 180 != 0, w = CGFloat(image.width), h = CGFloat(image.height)
            return draw(side ? image.height : image.width, side ? image.width : image.height) { context, box in
                context.translateBy(x: box.midX, y: box.midY); context.rotate(by: -CGFloat(by) * .pi / 180)
                context.draw(image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
            }
        }
        case "pic-mirror": return try each(work, "mirrored") { image, _ in draw(image.width, image.height) { context, box in context.translateBy(x: box.width, y: 0); context.scaleBy(x: -1, y: 1); context.draw(image, in: box) } }
        case "pic-look":
            let look = work.word("look"), context = CIContext()
            return try each(work, look == "grey" ? "grey" : look == "blur" ? "blurred" : "better") { image, _ in
                var made = CIImage(cgImage: image)
                let box = made.extent
                if look == "grey" { let filter = CIFilter.photoEffectNoir(); filter.inputImage = made; made = filter.outputImage ?? made } else if look == "blur" { let filter = CIFilter.gaussianBlur(); filter.inputImage = made.clampedToExtent(); filter.radius = Float(max(box.width, box.height) / 60); made = filter.outputImage ?? made } else { for filter in made.autoAdjustmentFilters(options: [.redEye: true]) { filter.setValue(made, forKey: kCIInputImageKey); made = filter.outputImage ?? made } }
                return context.createCGImage(made.cropped(to: box), from: box)
            }
        case "pic-cut-out": return try each(work, "cut out", clear: true) { image, file in
            let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: image, options: [:])
            try handler.perform([request])
            guard let found = request.results?.first, !found.allInstances.isEmpty else { throw KDFileProblem("Nothing stands out from the background in " + file.lastPathComponent) }
            let buffer = try found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: false)
            let made = CIImage(cvPixelBuffer: buffer)
            return CIContext().createCGImage(made, from: made.extent)
        }
        case "pic-round": return try each(work, "round", clear: true) { image, _ in draw(image.width, image.height) { context, box in
            let radius = min(box.width, box.height) * work.number("percent") / 100
            context.addPath(CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)); context.clip(); context.draw(image, in: box)
        } }
        // Written again from its pixels, so nothing that was stored beside them comes along.
        case "pic-clean": return try each(work, "clean", quality: 0.95) { image, _ in image }
        case "pic-mark": return try each(work, "marked") { image, _ in draw(image.width, image.height) { context, box in
            context.draw(image, in: box)
            let size = max(12, min(box.width, box.height) * 0.042), words = text(work.word("words"), size, NSColor.white.withAlphaComponent(0.92)), wide = words.size(), edge = size * 0.9, place = work.word("place")
            let x = place.contains("left") ? edge : place == "middle" ? (box.width - wide.width) / 2 : box.width - wide.width - edge
            let y = place.contains("top") ? box.height - wide.height - edge : place == "middle" ? (box.height - wide.height) / 2 : edge
            context.setShadow(offset: CGSize(width: 0, height: -size * 0.04), blur: size * 0.22, color: CGColor(gray: 0, alpha: 0.7))
            put(words, at: CGPoint(x: x, y: y), in: context)
        } }
        case "pic-info": return Made(text: files.map(about).joined(separator: "\n\n"))
        case "pic-text":
            let found = files.compactMap { picture($0).map { TextExtractor.recognize($0) } }.filter { !$0.isEmpty }
            guard !found.isEmpty else { throw KDFileProblem("There are no words on it") }
            return Made(text: found.joined(separator: "\n\n"))
        case "pic-code":
            guard let image = picture(files[0]) else { throw KDFileProblem("That picture cannot be read") }
            let request = VNDetectBarcodesRequest()
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            let found = (request.results ?? []).compactMap { $0.payloadStringValue }
            guard !found.isEmpty else { throw KDFileProblem("There is no code in that picture") }
            return Made(text: found.joined(separator: "\n"))
        case "pic-colours": return Made(text: try colours(files[0]))
        case "pic-join": return try join(work)
        case "pic-sheet": return try sheet(work)
        case "pic-icons": return try icons(files[0])
        case "pic-pdf":
            let paper = PDFDocument()
            for file in files { guard let image = picture(file), let page = PDFPage(image: NSImage(cgImage: image, size: CGSize(width: image.width, height: image.height))) else { throw KDFileProblem(file.lastPathComponent + " is not a picture this Mac can read") }; paper.insert(page, at: paper.pageCount) }
            let out = beside(files[0], files.count > 1 ? "and \(files.count - 1) more" : "", "pdf")
            guard paper.write(to: out) else { throw KDFileProblem("The PDF could not be saved") }
            return Made(files: [out])
        default: return work.kind.hasPrefix("pdf") ? try paper(work) : try filed(work)
        }
    }

    private static func about(_ file: URL) -> String {
        var lines = [file.lastPathComponent]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return lines[0] + "\nThis Mac cannot read it" }
        if let w = info[kCGImagePropertyPixelWidth] as? Int, let h = info[kCGImagePropertyPixelHeight] as? Int { lines.append("\(w) \u{00D7} \(h) pixels, " + String(format: "%.1f", Double(w * h) / 1_000_000) + " million") }
        lines.append(size(weight(file)) + ", " + file.pathExtension.uppercased())
        if let camera = info[kCGImagePropertyTIFFDictionary] as? [CFString: Any], let model = camera[kCGImagePropertyTIFFModel] as? String { lines.append("Camera: " + model) }
        if let more = info[kCGImagePropertyExifDictionary] as? [CFString: Any], let day = more[kCGImagePropertyExifDateTimeOriginal] as? String { lines.append("Taken: " + day.prefix(16).replacingOccurrences(of: ":", with: "-", range: day.startIndex..<(day.index(day.startIndex, offsetBy: 10, limitedBy: day.endIndex) ?? day.endIndex))) }
        if let place = info[kCGImagePropertyGPSDictionary] as? [CFString: Any], let lat = place[kCGImagePropertyGPSLatitude] as? Double, let long = place[kCGImagePropertyGPSLongitude] as? Double {
            let south = (place[kCGImagePropertyGPSLatitudeRef] as? String) == "S", west = (place[kCGImagePropertyGPSLongitudeRef] as? String) == "W"
            lines.append(String(format: "Place is stored: %.4f, %.4f", south ? -lat : lat, west ? -long : long))
        } else { lines.append("No place is stored in it") }
        return lines.joined(separator: "\n")
    }

    /// The colours that cover most of the picture, far enough apart to be useful.
    private static func colours(_ file: URL) throws -> String {
        guard let image = picture(file, most: 90) else { throw KDFileProblem("That picture cannot be read") }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let read = pixels.withUnsafeMutableBytes { room -> Bool in
            guard let context = CGContext(data: room.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)); return true
        }
        guard read else { throw KDFileProblem("That picture cannot be read") }
        var bins: [Int: (count: Int, r: Int, g: Int, b: Int)] = [:]
        for at in stride(from: 0, to: pixels.count, by: 4) where pixels[at + 3] > 200 {
            let r = Int(pixels[at]), g = Int(pixels[at + 1]), b = Int(pixels[at + 2]), key = (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5), old = bins[key] ?? (0, 0, 0, 0)
            bins[key] = (old.count + 1, old.r + r, old.g + g, old.b + b)
        }
        var picked: [(Int, Int, Int)] = []
        for one in bins.values.sorted(by: { $0.count > $1.count }) where picked.count < 5 {
            let c = (one.r / one.count, one.g / one.count, one.b / one.count)
            if picked.allSatisfy({ abs($0.0 - c.0) + abs($0.1 - c.1) + abs($0.2 - c.2) > 72 }) { picked.append(c) }
        }
        return picked.map { String(format: "#%02X%02X%02X", $0.0, $0.1, $0.2) }.joined(separator: "\n")
    }

    private static func join(_ work: Work) throws -> Made {
        let pictures = work.files.compactMap { picture($0, most: 4000) }
        guard pictures.count > 1 else { throw KDFileProblem("Choose two pictures or more") }
        let gap = work.number("gap"), down = work.down
        let side = CGFloat(pictures.map { down ? $0.width : $0.height }.min() ?? 0)
        let sizes = pictures.map { image -> CGSize in let scale = side / CGFloat(down ? image.width : image.height); return CGSize(width: (CGFloat(image.width) * scale).rounded(), height: (CGFloat(image.height) * scale).rounded()) }
        let long = sizes.reduce(0) { $0 + (down ? $1.height : $1.width) } + gap * CGFloat(sizes.count - 1)
        guard let made = draw(Int(down ? side : long), Int(down ? long : side), { context, box in
            context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(box)
            var at: CGFloat = down ? box.height : 0
            for (image, size) in zip(pictures, sizes) {
                if down { at -= size.height; context.draw(image, in: CGRect(x: 0, y: at, width: size.width, height: size.height)); at -= gap } else { context.draw(image, in: CGRect(x: at, y: 0, width: size.width, height: size.height)); at += size.width + gap }
            }
        }) else { throw KDFileProblem("Together they are too large") }
        let out = beside(work.files[0], "joined", "png")
        try write(made, out)
        return Made(files: [out])
    }

    private static func sheet(_ work: Work) throws -> Made {
        let files = Array(work.files.prefix(200)), across = max(2, min(6, Int(Double(files.count).squareRoot().rounded(.up)))), cell = CGSize(width: 420, height: 470), down = (files.count + across - 1) / across, edge: CGFloat = 40
        guard let made = draw(Int(CGFloat(across) * cell.width + edge * 2), Int(CGFloat(down) * cell.height + edge * 2), { context, box in
            context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(box)
            for (index, file) in files.enumerated() {
                autoreleasepool {
                    guard let image = picture(file, most: 800) else { return }
                    let x = edge + CGFloat(index % across) * cell.width, y = box.height - edge - CGFloat(index / across + 1) * cell.height
                    let scale = min(380 / CGFloat(image.width), 380 / CGFloat(image.height)), w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
                    context.draw(image, in: CGRect(x: x + (cell.width - w) / 2, y: y + 60 + (380 - h) / 2, width: w, height: h))
                    let name = file.deletingPathExtension().lastPathComponent, label = text(name.count > 26 ? name.prefix(25) + "\u{2026}" : name, 22, NSColor(white: 0.12, alpha: 1))
                    put(label, at: CGPoint(x: x + (cell.width - label.size().width) / 2, y: y + 20), in: context)
                }
            }
        }) else { throw KDFileProblem("These are too many pictures for one page") }
        let out = beside(files[0], "overview", "png")
        try write(made, out)
        return Made(files: [out])
    }

    private static func icons(_ file: URL) throws -> Made {
        guard let image = picture(file) else { throw KDFileProblem("That picture cannot be read") }
        let side = min(image.width, image.height)
        guard let square = image.cropping(to: CGRect(x: (image.width - side) / 2, y: (image.height - side) / 2, width: side, height: side)) else { throw KDFileProblem("That picture cannot be cut") }
        let folder = beside(file, "icons", "")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for size in [16, 32, 48, 64, 120, 128, 152, 167, 180, 192, 256, 512, 1024] {
            guard let one = draw(size, size, { $0.draw(square, in: $1) }) else { continue }
            try write(one, folder.appendingPathComponent("icon-\(size).png"))
        }
        return Made(files: [folder], note: side < 1024 ? "13 sizes. The picture is smaller than 1024, so the largest is soft" : "13 sizes made")
    }

    private static func weight(_ file: URL) -> Int64 { Int64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }

    // MARK: PDF

    private static func open(_ file: URL) throws -> PDFDocument {
        guard let paper = PDFDocument(url: file) else { throw KDFileProblem(file.lastPathComponent + " is not a PDF this Mac can read") }
        guard !paper.isLocked else { throw KDFileProblem(file.lastPathComponent + " has a password. Use \u{201C}Take the password off\u{201D} first") }
        return paper
    }

    /// A new PDF, drawn page by page, with something on top.
    private static func redrawn(_ paper: PDFDocument, to out: URL, _ over: (CGContext, CGRect, Int) -> Void) throws {
        guard let context = CGContext(out as CFURL, mediaBox: nil, nil) else { throw KDFileProblem("The PDF could not be saved") }
        for index in 0..<paper.pageCount {
            guard let page = paper.page(at: index) else { continue }
            let box = page.bounds(for: .cropBox), side = page.rotation % 180 != 0
            var room = CGRect(x: 0, y: 0, width: side ? box.height : box.width, height: side ? box.width : box.height)
            context.beginPage(mediaBox: &room)
            context.saveGState()
            page.draw(with: .cropBox, to: context)
            context.restoreGState()
            over(context, room, index)
            context.endPage()
        }
        context.closePDF()
    }

    private static func image(_ page: PDFPage, dots: CGFloat) -> CGImage? {
        let box = page.bounds(for: .cropBox), side = page.rotation % 180 != 0, scale = dots / 72
        let w = (side ? box.height : box.width) * scale, h = (side ? box.width : box.height) * scale
        return draw(Int(w.rounded()), Int(h.rounded())) { context, room in context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(room); context.scaleBy(x: scale, y: scale); page.draw(with: .cropBox, to: context) }
    }

    private static func paper(_ work: Work) throws -> Made {
        let files = work.files
        func each(_ word: String, _ change: (PDFDocument, URL) throws -> PDFDocument) throws -> Made {
            var made: [URL] = []
            for file in files { let next = try change(try open(file), file), out = beside(file, word, "pdf"); guard next.write(to: out) else { throw KDFileProblem("The PDF could not be saved") }; made.append(out) }
            return Made(files: made)
        }
        switch work.kind {
        case "pdf-join":
            guard files.count > 1 else { throw KDFileProblem("Choose two PDFs or more") }
            let all = PDFDocument()
            for file in files { let one = try open(file); for index in 0..<one.pageCount { if let page = one.page(at: index)?.copy() as? PDFPage { all.insert(page, at: all.pageCount) } } }
            let out = beside(files[0], "joined", "pdf")
            guard all.write(to: out) else { throw KDFileProblem("The PDF could not be saved") }
            return Made(files: [out], note: "\(files.count) PDFs, \(all.pageCount) pages")
        case "pdf-pages", "pdf-drop":
            let keep = work.kind == "pdf-pages"
            return try each(keep ? "pages" : "shorter") { paper, _ in
                let list = keep ? work.pages : Array(1...max(1, paper.pageCount)).filter { !work.pages.contains($0) }
                guard let last = work.pages.max(), last <= paper.pageCount else { throw KDFileProblem("It only has \(paper.pageCount) pages") }
                guard !list.isEmpty else { throw KDFileProblem("Then no page would be left") }
                let next = PDFDocument()
                for number in list { if let page = paper.page(at: number - 1)?.copy() as? PDFPage { next.insert(page, at: next.pageCount) } }
                return next
            }
        case "pdf-split":
            var made: [URL] = []
            for file in files {
                let paper = try open(file), folder = beside(file, "pages", ""), name = file.deletingPathExtension().lastPathComponent
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                for index in 0..<paper.pageCount { let one = PDFDocument(); if let page = paper.page(at: index)?.copy() as? PDFPage { one.insert(page, at: 0); one.write(to: folder.appendingPathComponent(name + String(format: " %02d.pdf", index + 1))) } }
                made.append(folder)
            }
            return Made(files: made)
        case "pdf-turn": return try each("turned") { paper, _ in for index in 0..<paper.pageCount { if let page = paper.page(at: index) { page.rotation = (page.rotation + Int(work.number("by"))) % 360 } }; return paper }
        case "pdf-back": return try each("reversed") { paper, _ in let next = PDFDocument(); for index in (0..<paper.pageCount).reversed() { if let page = paper.page(at: index)?.copy() as? PDFPage { next.insert(page, at: next.pageCount) } }; return next }
        case "pdf-small":
            var made: [URL] = [], before: Int64 = 0, after: Int64 = 0
            for file in files {
                let paper = try open(file), out = beside(file, "small", "pdf")
                guard let context = CGContext(out as CFURL, mediaBox: nil, nil) else { throw KDFileProblem("The PDF could not be saved") }
                for index in 0..<paper.pageCount {
                    autoreleasepool {
                        guard let page = paper.page(at: index), let full = image(page, dots: work.number("dots")) else { return }
                        let data = NSMutableData()
                        guard let target = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return }
                        CGImageDestinationAddImage(target, full, [kCGImageDestinationLossyCompressionQuality: 0.62] as CFDictionary)
                        guard CGImageDestinationFinalize(target), let source = CGDataProvider(data: data), let light = CGImage(jpegDataProviderSource: source, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return }
                        let box = page.bounds(for: .cropBox), side = page.rotation % 180 != 0
                        var room = CGRect(x: 0, y: 0, width: side ? box.height : box.width, height: side ? box.width : box.height)
                        context.beginPage(mediaBox: &room); context.draw(light, in: room); context.endPage()
                    }
                }
                context.closePDF()
                before += weight(file); after += weight(out); made.append(out)
            }
            // A PDF of pure text is already as small as it gets.
            if after >= before { for file in made { try? FileManager.default.removeItem(at: file) }; throw KDFileProblem("It is already as small as it gets (" + size(before) + ")") }
            return Made(files: made, note: size(before) + " is now " + size(after))
        case "pdf-words":
            let paper = try open(files[0])
            var words = (paper.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if words.isEmpty { words = (0..<min(60, paper.pageCount)).compactMap { paper.page(at: $0).flatMap { image($0, dots: 200) }.map { TextExtractor.recognize($0) } }.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines) }
            guard !words.isEmpty else { throw KDFileProblem("There are no words in it") }
            return Made(text: words)
        case "pdf-pictures":
            var made: [URL] = []
            for file in files {
                let paper = try open(file), folder = beside(file, "pictures", ""), name = file.deletingPathExtension().lastPathComponent, end = work.word("type") == "jpg" ? "jpg" : "png"
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                for index in 0..<paper.pageCount { try autoreleasepool { if let page = paper.page(at: index), let one = image(page, dots: 200) { try write(one, folder.appendingPathComponent(name + String(format: " %02d.", index + 1) + end)) } } }
                made.append(folder)
            }
            return Made(files: made)
        case "pdf-lock":
            var made: [URL] = []
            for file in files { let paper = try open(file), out = beside(file, "locked", "pdf"); guard paper.write(to: out, withOptions: [.userPasswordOption: work.word("password"), .ownerPasswordOption: work.word("password")]) else { throw KDFileProblem("The PDF could not be locked") }; made.append(out) }
            return Made(files: made, note: "Locked. Without the password nobody opens it, not even you")
        case "pdf-open":
            var made: [URL] = []
            for file in files {
                guard let paper = PDFDocument(url: file) else { throw KDFileProblem("That PDF cannot be read") }
                guard !paper.isLocked || paper.unlock(withPassword: work.word("password")) else { throw KDFileProblem("That is not the right password") }
                let next = PDFDocument(), out = beside(file, "open", "pdf")
                for index in 0..<paper.pageCount { if let page = paper.page(at: index)?.copy() as? PDFPage { next.insert(page, at: next.pageCount) } }
                guard next.write(to: out) else { throw KDFileProblem("The PDF could not be saved") }
                made.append(out)
            }
            return Made(files: made)
        case "pdf-numbers", "pdf-mark":
            var made: [URL] = []
            for file in files {
                let paper = try open(file), numbers = work.kind == "pdf-numbers", out = beside(file, numbers ? "numbered" : "marked", "pdf")
                try redrawn(paper, to: out) { context, room, index in
                    if numbers { let label = text("\(Int(work.number("from")) + index)", 11, NSColor(white: 0.2, alpha: 1)); put(label, at: CGPoint(x: (room.width - label.size().width) / 2, y: 22), in: context); return }
                    let words = work.word("words"), size = min(150, room.width * 1.05 / max(3, CGFloat(words.count)) * 1.5), label = text(words, size, NSColor(white: 0.45, alpha: 0.26)), wide = label.size()
                    context.saveGState(); context.translateBy(x: room.midX, y: room.midY); context.rotate(by: atan2(room.height, room.width) * 0.8)
                    let fit = min(1, room.width * 0.98 / wide.width); context.scaleBy(x: fit, y: fit)
                    put(label, at: CGPoint(x: -wide.width / 2, y: -wide.height / 2), in: context); context.restoreGState()
                }
                made.append(out)
            }
            return Made(files: made)
        case "pdf-info":
            return Made(text: try files.map { file in
                guard let paper = PDFDocument(url: file) else { throw KDFileProblem("That PDF cannot be read") }
                var lines = [file.lastPathComponent, "\(paper.pageCount) page\(paper.pageCount == 1 ? "" : "s"), " + size(weight(file))]
                if paper.isEncrypted { lines.append("Has a password") }
                if let box = paper.page(at: 0)?.bounds(for: .cropBox) { lines.append("Page \(Int((box.width / 72 * 25.4).rounded())) \u{00D7} \(Int((box.height / 72 * 25.4).rounded())) mm") }
                for (key, name) in [(PDFDocumentAttribute.titleAttribute, "Title"), (.authorAttribute, "By"), (.creatorAttribute, "Made with")] { if let value = paper.documentAttributes?[key] as? String, !value.isEmpty { lines.append(name + ": " + value) } }
                return lines.joined(separator: "\n")
            }.joined(separator: "\n\n"))
        default: throw KDFileProblem("This tool needs a newer KeyDo")
        }
    }

    // MARK: Files and folders

    private static let movesKey = "keydoFileMoves"
    private static func remember(_ moves: [(URL, URL)], folders: [URL] = []) { UserDefaults.standard.set(["from": moves.map { $0.0.path }, "to": moves.map { $0.1.path }, "folders": folders.map(\.path)], forKey: movesKey) }

    private static func move(_ pairs: [(URL, URL)], folders: [URL] = []) throws -> Int {
        var done: [(URL, URL)] = []
        for (from, to) in pairs where from != to {
            let place = free(to)
            do { try FileManager.default.moveItem(at: from, to: place); done.append((from, place)) } catch { remember(done, folders: folders); throw KDFileProblem(from.lastPathComponent + " could not be moved. \(done.count) others were, and you can undo that") }
        }
        remember(done, folders: folders)
        return done.count
    }

    private static func inside(_ folder: URL, deep: Bool) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentAccessDateKey, .contentModificationDateKey, .addedToDirectoryDateKey, .isPackageKey]
        if !deep { return ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []).filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true } }
        guard let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var found: [URL] = []
        for case let url as URL in walk { if (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { found.append(url) }; if found.count > 200_000 { break } }
        return found
    }

    static let kinds: [(name: String, ends: Set<String>)] = [
        ("Pictures", ["jpg", "jpeg", "png", "heic", "gif", "webp", "tiff", "tif", "svg", "bmp", "avif", "raw", "dng", "psd", "ai", "sketch", "fig"]),
        ("PDFs", ["pdf"]), ("Documents", ["doc", "docx", "pages", "txt", "rtf", "md", "odt", "epub"]), ("Tables", ["xls", "xlsx", "csv", "numbers", "tsv"]), ("Slides", ["ppt", "pptx", "key"]),
        ("Videos", ["mp4", "mov", "m4v", "avi", "mkv", "webm"]), ("Sound", ["mp3", "m4a", "wav", "aiff", "flac", "ogg", "aac"]), ("Zip files", ["zip", "rar", "7z", "tar", "gz", "tgz", "xz"]), ("Installers", ["dmg", "pkg"]),
        ("Code", ["js", "ts", "html", "css", "json", "py", "swift", "java", "c", "cpp", "sh", "yml", "yaml", "xml", "sql"]), ("Fonts", ["ttf", "otf", "woff", "woff2"]),
    ]
    /// Files that are still being fetched stay where they are.
    static let unfinished: Set<String> = ["download", "crdownload", "part", "partial", "tmp", "opdownload", "icloud"]

    private static func filed(_ work: Work) throws -> Made {
        let files = work.files, manager = FileManager.default
        func each(_ name: (URL, Int) -> String) throws -> Made {
            let count = try move(files.enumerated().map { ($0.element, $0.element.deletingLastPathComponent().appendingPathComponent(name($0.element, $0.offset))) })
            return Made(note: count == 0 ? "Nothing to change" : "\(count) file\(count == 1 ? "" : "s") renamed")
        }
        func end(_ url: URL) -> String { url.pathExtension.isEmpty ? "" : "." + url.pathExtension }
        func day(_ url: URL) -> Date { let info = try? url.resourceValues(forKeys: [.contentModificationDateKey, .addedToDirectoryDateKey]); return info?.contentModificationDate ?? info?.addedToDirectoryDate ?? Date() }
        switch work.kind {
        case "rename":
            let start = Int(work.number("start")), wide = max(2, String(start + files.count - 1).count)
            return try each { url, index in files.count == 1 && start == 1 ? work.word("name") + end(url) : work.word("name") + " " + String(format: "%0\(wide)d", start + index) + end(url) }
        case "rename-words": return try each { url, _ in let name = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: work.word("find"), with: work.word("to")).trimmingCharacters(in: .whitespaces); return (name.isEmpty ? url.deletingPathExtension().lastPathComponent : name) + end(url) }
        case "rename-date": return try each { url, _ in let date = stamp(day(url), time: false); return url.lastPathComponent.hasPrefix(date) ? url.lastPathComponent : date + " " + url.lastPathComponent }
        case "names":
            var folder: ObjCBool = false
            let list = files.count == 1 && manager.fileExists(atPath: files[0].path, isDirectory: &folder) && folder.boolValue ? ((try? manager.contentsOfDirectory(atPath: files[0].path)) ?? []).filter { !$0.hasPrefix(".") }.sorted { $0.localizedStandardCompare($1) == .orderedAscending } : files.map(\.lastPathComponent)
            return Made(text: list.isEmpty ? "The folder is empty" : list.joined(separator: "\n"))
        case "paths": return Made(text: files.map(\.path).joined(separator: "\n"))
        case "size":
            var all: Int64 = 0, lines: [String] = []
            for file in files { var folder: ObjCBool = false; manager.fileExists(atPath: file.path, isDirectory: &folder); let list = folder.boolValue ? inside(file, deep: true) : []; let bytes = folder.boolValue ? list.reduce(Int64(0)) { $0 + weight($1) } : weight(file); all += bytes; lines.append(size(bytes) + "  " + file.lastPathComponent + (folder.boolValue ? " (\(list.count) files)" : "")) }
            if files.count > 1 { lines.append(size(all) + "  together") }
            return Made(text: lines.joined(separator: "\n"))
        case "file-code": return Made(text: try files.map { try print($0) + "  " + $0.lastPathComponent }.joined(separator: "\n"))
        case "join-text":
            guard files.count > 1 else { throw KDFileProblem("Choose two files or more") }
            let out = beside(files[0], "joined", files[0].pathExtension.isEmpty ? "txt" : files[0].pathExtension)
            try files.map { file in guard let text = try? String(contentsOf: file, encoding: .utf8) else { throw KDFileProblem(file.lastPathComponent + " is not plain text") }; return text.trimmingCharacters(in: .newlines) }.joined(separator: "\n").write(to: out, atomically: true, encoding: .utf8)
            return Made(files: [out])
        case "doubles":
            var bySize: [Int64: [URL]] = [:]
            for file in files.flatMap({ inside($0, deep: true) }) { let bytes = weight(file); if bytes > 0 { bySize[bytes, default: []].append(file) } }
            var sets: [(Int64, [URL])] = []
            for (bytes, list) in bySize where list.count > 1 { for same in Dictionary(grouping: list, by: { (try? print($0)) ?? UUID().uuidString }).values where same.count > 1 { sets.append((bytes, same)) } }
            guard !sets.isEmpty else { return Made(text: "No double files") }
            sets.sort { $0.0 * Int64($0.1.count - 1) > $1.0 * Int64($1.1.count - 1) }
            let spare = sets.reduce(Int64(0)) { $0 + $1.0 * Int64($1.1.count - 1) }
            return Made(text: size(spare) + " could be free\n\n" + sets.prefix(25).map { set in size(set.0) + " each\n" + set.1.map { "  " + short($0, files) }.joined(separator: "\n") }.joined(separator: "\n\n") + "\n\nKeyDo deletes nothing. Pick what you do not need yourself.")
        case "biggest":
            let list = files.flatMap { inside($0, deep: true) }.map { ($0, weight($0)) }.sorted { $0.1 > $1.1 }.prefix(20)
            return Made(text: list.isEmpty ? "The folder is empty" : list.map { size($0.1) + "  " + short($0.0, files) }.joined(separator: "\n"))
        case "oldest":
            let line = Date().addingTimeInterval(-Double(work.number("days")) * 86400)
            let list = files.flatMap { inside($0, deep: true) }.compactMap { url -> (URL, Date)? in let info = try? url.resourceValues(forKeys: [.contentAccessDateKey, .contentModificationDateKey]); let last = max(info?.contentAccessDate ?? .distantPast, info?.contentModificationDate ?? .distantPast); return last < line && last > .distantPast ? (url, last) : nil }.sorted { $0.1 < $1.1 }
            let bytes = list.reduce(Int64(0)) { $0 + weight($1.0) }
            return Made(text: list.isEmpty ? "Everything was opened in that time" : "\(list.count) files, " + size(bytes) + "\n\n" + list.prefix(30).map { stamp($0.1, time: false) + "  " + short($0.0, files) }.joined(separator: "\n"))
        case "sort-kind", "sort-month":
            let folder = files[0]
            guard folder.path != home.path, folder.path != "/", !folder.path.hasPrefix("/System"), !folder.path.hasPrefix("/Applications"), !folder.path.hasPrefix(home.appendingPathComponent("Library").path) else { throw KDFileProblem("This folder belongs to the Mac. Choose one of your own") }
            var pairs: [(URL, URL)] = [], fresh: [URL] = []
            for file in inside(folder, deep: false) where !unfinished.contains(file.pathExtension.lowercased()) {
                let name = work.kind == "sort-month" ? String(stamp(day(file), time: false).prefix(7)) : kinds.first { $0.ends.contains(file.pathExtension.lowercased()) }?.name ?? "Other"
                let place = folder.appendingPathComponent(name)
                if !manager.fileExists(atPath: place.path) { try manager.createDirectory(at: place, withIntermediateDirectories: true); fresh.append(place) }
                pairs.append((file, place.appendingPathComponent(file.lastPathComponent)))
            }
            let count = try move(pairs, folders: fresh)
            return Made(note: count == 0 ? "It is already tidy" : "\(count) files put away")
        case "tree": return Made(text: files.map { $0.lastPathComponent + "\n" + tree($0, "", 0) }.joined(separator: "\n"))
        case "new-text":
            let out = free(desktop.appendingPathComponent(work.word("name") + ".txt"))
            try work.word("text").write(to: out, atomically: true, encoding: .utf8)
            return Made(files: [out])
        case "new-folder":
            let out = free(documents.appendingPathComponent(stamp(time: false) + " " + work.word("name")))
            try manager.createDirectory(at: out, withIntermediateDirectories: true)
            for name in work.inside { try manager.createDirectory(at: out.appendingPathComponent(name), withIntermediateDirectories: true) }
            return Made(files: [out])
        case "undo":
            guard let kept = UserDefaults.standard.dictionary(forKey: movesKey), let from = kept["from"] as? [String], let to = kept["to"] as? [String], !from.isEmpty else { throw KDFileProblem("There is nothing to undo") }
            var back = 0
            for (old, now) in zip(from, to).reversed() where manager.fileExists(atPath: now) && !manager.fileExists(atPath: old) { if (try? manager.moveItem(atPath: now, toPath: old)) != nil { back += 1 } }
            // Folders that were made for tidying go too, but only when nothing is in them.
            for path in kept["folders"] as? [String] ?? [] where ((try? manager.contentsOfDirectory(atPath: path)) ?? ["x"]).filter({ $0 != ".DS_Store" }).isEmpty { try? manager.removeItem(atPath: path) }
            UserDefaults.standard.removeObject(forKey: movesKey)
            return Made(note: "\(back) file\(back == 1 ? "" : "s") back where \(back == 1 ? "it was" : "they were")")
        default: throw KDFileProblem("This tool needs a newer KeyDo")
        }
    }

    private static func short(_ url: URL, _ tops: [URL]) -> String { for top in tops where url.path.hasPrefix(top.path + "/") { return String(url.path.dropFirst(top.path.count + 1)) }; return url.lastPathComponent }

    private static func print(_ file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let part = try handle.read(upToCount: 1 << 20), !part.isEmpty { hash.update(data: part) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func tree(_ folder: URL, _ before: String, _ deep: Int) -> String {
        guard deep < 5 else { return before + "\u{2514} \u{2026}\n" }
        let list = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])) ?? []).sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        return list.prefix(120).enumerated().map { index, url in
            let last = index == min(list.count, 120) - 1, info = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            return before + (last ? "\u{2514} " : "\u{251C} ") + url.lastPathComponent + "\n" + (info?.isDirectory == true && info?.isPackage != true ? tree(url, before + (last ? "   " : "\u{2502}  "), deep + 1) : "")
        }.joined() + (list.count > 120 ? before + "\u{2026} \(list.count - 120) more\n" : "")
    }

    // MARK: Video and sound

    private static func export(_ asset: AVAsset, _ preset: String, _ out: URL, _ type: AVFileType, range: CMTimeRange? = nil) async throws {
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { throw KDFileProblem("This Mac cannot change this video") }
        session.outputURL = out
        session.outputFileType = type
        session.shouldOptimizeForNetworkUse = true
        if let range { session.timeRange = range }
        await session.export()
        guard session.status == .completed else { throw KDFileProblem("It did not work: " + (session.error?.localizedDescription ?? "unknown")) }
    }

    private static func film(_ kind: String, _ files: [URL], _ job: [String: Any]) async throws -> Made {
        let number = { (key: String) -> Double in (job[key] as? NSNumber)?.doubleValue ?? 0 }
        let words = { (key: String) -> String in job[key] as? String ?? "" }
        let sound = { (url: URL) -> Bool in matches(url, "audio") }
        var made: [URL] = []
        switch kind {
        case "film-info":
            var all: [String] = []
            for file in files {
                let asset = AVURLAsset(url: file), length = try await asset.load(.duration).seconds
                var lines = [file.lastPathComponent, clock(length) + ", " + size(weight(file))]
                if let track = try await asset.loadTracks(withMediaType: .video).first {
                    let (extent, turn, rate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate), seen = extent.applying(turn)
                    lines.append("\(Int(abs(seen.width))) \u{00D7} \(Int(abs(seen.height))), \(Int(rate.rounded())) pictures a second")
                }
                lines.append(try await asset.loadTracks(withMediaType: .audio).isEmpty ? "No sound" : "With sound")
                all.append(lines.joined(separator: "\n"))
            }
            return Made(text: all.joined(separator: "\n\n"))
        case "film-size":
            let preset = ["480p": AVAssetExportPreset640x480, "540p": AVAssetExportPreset960x540, "720p": AVAssetExportPreset1280x720, "1080p": AVAssetExportPreset1920x1080, "4k": AVAssetExportPreset3840x2160][words("size")] ?? AVAssetExportPreset1280x720
            var before: Int64 = 0, after: Int64 = 0
            for file in files { let out = beside(file, words("size"), "mp4"); try await export(AVURLAsset(url: file), preset, out, .mp4); before += weight(file); after += weight(out); made.append(out) }
            return Made(files: made, note: size(before) + " is now " + size(after))
        case "film-mp4": for file in files { let out = beside(file, "", "mp4"); do { try await export(AVURLAsset(url: file), AVAssetExportPresetPassthrough, out, .mp4) } catch { try? FileManager.default.removeItem(at: out); try await export(AVURLAsset(url: file), AVAssetExportPresetHighestQuality, out, .mp4) }; made.append(out) }
        case "film-cut":
            for file in files {
                let asset = AVURLAsset(url: file), length = try await asset.load(.duration).seconds
                guard number("from") < length else { throw KDFileProblem("It is only " + clock(length) + " long") }
                let range = CMTimeRange(start: CMTime(seconds: number("from"), preferredTimescale: 600), end: CMTime(seconds: min(length, number("to")), preferredTimescale: 600)), out = beside(file, "cut", sound(file) ? "m4a" : "mp4")
                try await export(asset, sound(file) ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality, out, sound(file) ? .m4a : .mp4, range: range)
                made.append(out)
            }
        case "film-words":
            let edit = KDFilmEdit.read(words("words"))
            guard !edit.empty else { throw KDFileProblem("Say what should change, such as: vertical, captions, cut the first 5 seconds") }
            for file in files { let out = beside(file, "edited", "mp4"); try await KDFilmWords.make(file, edit, to: out) { _ in }; made.append(out) }
            return Made(files: made, note: edit.said.joined(separator: ", "))
        case "film-sound":
            for file in files { let asset = AVURLAsset(url: file); guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else { throw KDFileProblem(file.lastPathComponent + " has no sound") }; let out = beside(file, "sound", "m4a"); try await export(asset, AVAssetExportPresetAppleM4A, out, .m4a); made.append(out) }
        case "film-mute", "film-fast":
            for file in files {
                let asset = AVURLAsset(url: file), length = try await asset.load(.duration), whole = CMTimeRange(start: .zero, duration: length), mix = AVMutableComposition()
                guard let track = try await asset.loadTracks(withMediaType: .video).first, let line = mix.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw KDFileProblem("There is no video in it") }
                try line.insertTimeRange(whole, of: track, at: .zero)
                line.preferredTransform = try await track.load(.preferredTransform)
                if kind == "film-fast", let voice = try await asset.loadTracks(withMediaType: .audio).first, let second = mix.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) { try second.insertTimeRange(whole, of: voice, at: .zero) }
                if kind == "film-fast" { mix.scaleTimeRange(whole, toDuration: CMTimeMultiplyByFloat64(length, multiplier: 1 / max(0.1, number("speed")))) }
                let out = beside(file, kind == "film-mute" ? "silent" : "\(KDHandy.show(number("speed")))x", "mp4")
                try await export(mix, AVAssetExportPresetHighestQuality, out, .mp4)
                made.append(out)
            }
        case "film-join":
            guard files.count > 1 else { throw KDFileProblem("Choose two videos or more") }
            let mix = AVMutableComposition()
            guard let line = mix.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw KDFileProblem("This Mac cannot join them") }
            var voice: AVMutableCompositionTrack?, at = CMTime.zero
            for (index, file) in files.enumerated() {
                let asset = AVURLAsset(url: file), whole = CMTimeRange(start: .zero, duration: try await asset.load(.duration))
                guard let track = try await asset.loadTracks(withMediaType: .video).first else { continue }
                try line.insertTimeRange(whole, of: track, at: at)
                if index == 0 { line.preferredTransform = try await track.load(.preferredTransform) }
                if let sound = try await asset.loadTracks(withMediaType: .audio).first { if voice == nil { voice = mix.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) }; try voice?.insertTimeRange(whole, of: sound, at: at) }
                at = CMTimeAdd(at, whole.duration)
            }
            let out = beside(files[0], "joined", "mp4")
            try await export(mix, AVAssetExportPresetHighestQuality, out, .mp4)
            made.append(out)
        case "film-frame":
            for file in files {
                let maker = AVAssetImageGenerator(asset: AVURLAsset(url: file))
                maker.appliesPreferredTrackTransform = true
                maker.requestedTimeToleranceBefore = .zero; maker.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
                let frame = try await maker.image(at: CMTime(seconds: number("at"), preferredTimescale: 600)).image, out = beside(file, "picture", "png")
                try write(frame, out); made.append(out)
            }
        case "film-gif":
            for file in files {
                let asset = AVURLAsset(url: file), maker = AVAssetImageGenerator(asset: asset), length = min(max(0.2, number("seconds")), try await asset.load(.duration).seconds), steps = max(2, Int(length * 12)), out = beside(file, "", "gif")
                maker.appliesPreferredTrackTransform = true
                maker.maximumSize = CGSize(width: number("wide"), height: number("wide") * 4)
                maker.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 30); maker.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30)
                guard let target = CGImageDestinationCreateWithURL(out as CFURL, UTType.gif.identifier as CFString, steps, nil) else { throw KDFileProblem("The GIF could not be saved") }
                CGImageDestinationSetProperties(target, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
                for step in 0..<steps { let frame = try await maker.image(at: CMTime(seconds: Double(step) / 12, preferredTimescale: 600)).image; CGImageDestinationAddImage(target, frame, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.0 / 12]] as CFDictionary) }
                guard CGImageDestinationFinalize(target) else { throw KDFileProblem("The GIF could not be saved") }
                made.append(out)
            }
        case "sound-type":
            for file in files {
                let end = words("type"), out = beside(file, "", end)
                if sound(file), end != "m4a" { let done = await KDShell.run("/usr/bin/afconvert", end == "wav" ? [file.path, out.path, "-f", "WAVE", "-d", "LEI16"] : [file.path, out.path, "-f", "AIFF", "-d", "BEI16"], limit: 600); guard done.code == 0 else { throw KDFileProblem("This sound could not be changed") } } else {
                    let middle = end == "m4a" ? out : FileManager.default.temporaryDirectory.appendingPathComponent("keydo-" + UUID().uuidString + ".m4a")
                    try await export(AVURLAsset(url: file), AVAssetExportPresetAppleM4A, middle, .m4a)
                    if end != "m4a" { let done = await KDShell.run("/usr/bin/afconvert", end == "wav" ? [middle.path, out.path, "-f", "WAVE", "-d", "LEI16"] : [middle.path, out.path, "-f", "AIFF", "-d", "BEI16"], limit: 600); try? FileManager.default.removeItem(at: middle); guard done.code == 0 else { throw KDFileProblem("This sound could not be changed") } }
                }
                made.append(out)
            }
        default: throw KDFileProblem("This tool needs a newer KeyDo")
        }
        return Made(files: made)
    }

    private static func clock(_ seconds: Double) -> String { let all = Int(seconds.rounded()); return all >= 3600 ? String(format: "%d:%02d:%02d", all / 3600, all / 60 % 60, all % 60) : String(format: "%d:%02d", all / 60, all % 60) }
}
