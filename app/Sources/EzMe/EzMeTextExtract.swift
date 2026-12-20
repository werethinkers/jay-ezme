// Text extractor: reads the text in a picture on this Mac (Apple's Vision framework, nothing is uploaded).
// Crop screen now copies the picture AND its text together; the browser has Extract text from page, where you draw
// a box on the page, read the text and copy both. One clipboard item holds the picture and the text, so pasting into a
// picture field gives the picture and pasting into a text field gives the text.
import SwiftUI
import AppKit
import Vision
import WebKit

enum TextExtractor {
    static let copyTextKey = "keydoCropCopyText"
    /// Marks a clipboard item that holds a picture together with its text, so the history keeps both.
    static let markerType = NSPasteboard.PasteboardType("com.ezme.keydo.imagewithtext")

    static var copyTextByDefault: Bool { UserDefaults.standard.object(forKey: copyTextKey) as? Bool ?? true }

    /// The text in a picture, top to bottom. Empty when there is none.
    nonisolated static func recognize(_ image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        do { try VNImageRequestHandler(cgImage: image, options: [:]).perform([request]) } catch { return "" }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    static func recognizeAsync(_ image: CGImage) async -> String {
        await Task.detached(priority: .userInitiated) { recognize(image) }.value
    }

    /// One clipboard item with the picture (PNG and TIFF) and, when there is text, the text too.
    @MainActor static func copy(image: NSImage, text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        let item = NSPasteboardItem()
        if let tiff = image.tiffRepresentation {
            item.setData(tiff, forType: .tiff)
            if let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) { item.setData(png, forType: .png) }
        }
        if !text.isEmpty {
            item.setString(text, forType: .string)
            item.setString("1", forType: markerType)
        }
        board.writeObjects([item])
    }

    /// For Crop screen: reads the text of the saved crop and copies the picture with it (when that is switched on, as it is by default).
    @MainActor static func copyImageWithText(atPath path: String) async -> (copied: Bool, characters: Int) {
        guard let image = NSImage(contentsOfFile: path) else { return (false, 0) }
        guard copyTextByDefault, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return (EzClipboard.copyImage(atPath: path), 0) }
        let text = await recognizeAsync(cg)
        copy(image: image, text: text)
        return (true, text.count)
    }
}

/// Opens the extractor for the page showing in a browser tab.
@MainActor
enum BrowserTextExtract {
    private static var window: NSWindow?

    static func start(webView: WKWebView?) {
        guard let webView, webView.bounds.width > 0 else { NSSound.beep(); return }
        let configuration = WKSnapshotConfiguration()
        configuration.rect = webView.bounds
        configuration.snapshotWidth = NSNumber(value: Double(webView.bounds.width * 2))
        webView.takeSnapshot(with: configuration) { image, _ in
            DispatchQueue.main.async { if let image { show(image) } else { NSSound.beep() } }
        }
    }

    static func show(_ image: NSImage) {
        window?.close()
        let view = TextExtractView(image: image) { window?.close(); window = nil }
        let host = NSHostingController(rootView: view.keyDoThemed())
        let panel = NSWindow(contentViewController: host)
        panel.title = "Extract text from the page"
        panel.styleMask = [.titled, .closable, .resizable]
        panel.setContentSize(NSSize(width: 820, height: 760))
        panel.isReleasedWhenClosed = false
        panel.center()
        window = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }
}

struct TextExtractView: View {
    let image: NSImage
    var close: () -> Void
    @AppStorage(TextExtractor.copyTextKey) private var copyText = true
    @State private var rect: CGRect?
    @State private var text = ""
    @State private var status = "Drag a box over the part of the page to read, or leave it empty to read the whole page."
    @State private var busy = false
    @State private var cropped: NSImage?

    private func fit(in size: CGSize) -> CGRect {
        guard image.size.width > 0, image.size.height > 0, size.width > 0, size.height > 0 else { return .zero }
        let scale = min(size.width / image.size.width, size.height / image.size.height)
        let w = image.size.width * scale, h = image.size.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    private func picture(in size: CGSize) -> some View {
        let area = fit(in: size)
        return ZStack(alignment: .topLeading) {
            Image(nsImage: image).resizable().scaledToFit().frame(width: size.width, height: size.height)
            if let rect {
                Rectangle().fill(Butter.coral.opacity(0.18)).overlay(Rectangle().stroke(Butter.coral, lineWidth: 2))
                    .frame(width: rect.width, height: rect.height).offset(x: rect.minX, y: rect.minY).allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 4).onChanged { value in
            let box = CGRect(x: min(value.startLocation.x, value.location.x), y: min(value.startLocation.y, value.location.y),
                             width: abs(value.location.x - value.startLocation.x), height: abs(value.location.y - value.startLocation.y))
            rect = box.intersection(area)
        })
    }

    private func extract() {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        busy = true
        status = "Reading the text\u{2026}"
        let selection = rect
        Task {
            var region = CGRect(x: 0, y: 0, width: cg.width, height: cg.height)
            if let selection, selection.width > 8, selection.height > 8, let view = viewSize {
                let area = fit(in: view)
                let scale = CGFloat(cg.width) / max(area.width, 1)
                region = CGRect(x: (selection.minX - area.minX) * scale, y: (selection.minY - area.minY) * scale, width: selection.width * scale, height: selection.height * scale).integral
                    .intersection(region)
            }
            guard let part = cg.cropping(to: region) else { busy = false; return }
            let found = await TextExtractor.recognizeAsync(part)
            text = found
            cropped = NSImage(cgImage: part, size: NSSize(width: part.width, height: part.height))
            busy = false
            if found.isEmpty {
                status = "No text was found in that area."
            } else {
                TextExtractor.copy(image: cropped ?? image, text: copyText ? found : "")
                status = "Picture" + (copyText ? " and \(found.count) characters of text" : "") + " copied to the clipboard. Edit the text below if needed."
            }
        }
    }

    @State private var viewSize: CGSize?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geometry in
                picture(in: geometry.size).onAppear { viewSize = geometry.size }.onChange(of: geometry.size) { _, size in viewSize = size }
            }
            .frame(minHeight: 300).background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack(spacing: 10) {
                Button { extract() } label: { Label(busy ? "Reading\u{2026}" : "Extract text", systemImage: "text.viewfinder") }
                    .buttonStyle(.borderedProminent).tint(Butter.coral).disabled(busy)
                Button("Clear box") { rect = nil }.disabled(rect == nil)
                Toggle("Copy the text with the picture", isOn: $copyText).toggleStyle(.kdSwitch).controlSize(.small)
                Spacer()
                Button("Close") { close() }
            }
            Text(status).font(KeyDoType.small).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $text).font(KeyDoType.body).foregroundStyle(Butter.cocoa).scrollContentBackground(.hidden)
                .padding(8).frame(height: 170)
                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack {
                Button { let board = NSPasteboard.general; board.clearContents(); board.setString(text, forType: .string); status = "Text copied." } label: { Label("Copy text only", systemImage: "doc.on.doc") }
                    .disabled(text.isEmpty)
                Button { TextExtractor.copy(image: cropped ?? image, text: text); status = "Picture and text copied." } label: { Label("Copy picture and text", systemImage: "photo.on.rectangle") }
                    .disabled(text.isEmpty)
                Spacer()
            }
        }
        .padding(16).background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
    }
}
