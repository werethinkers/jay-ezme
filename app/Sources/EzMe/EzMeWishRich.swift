// EzMeWishRich.swift
// A Word-style editor for letters and agreements in WishStudio: a white paper that scrolls through as many pages
// as you write (page breaks are drawn), with a toolbar of icons for font, size, bold, italic, underline, colour,
// alignment, undo and variables. Hover an icon to see its name.
// Each paragraph keeps its look (font, size, bold, italic, colour, alignment) when it becomes the pages of the app.
// Limits: the look is kept per paragraph (the first character decides), and underline is shown while editing only.
import SwiftUI
import AppKit

/// How one paragraph of a document looks.
struct WishParaStyle {
    var bold = false
    var italic = false
    var underline = false
    var align = "left"
    /// Size in page pixels (the page is 1654 wide).
    var size: Double = 30
    var colorHex = "#1F2A2E"
    var fontName = "Helvetica Neue"
}

/// Styles handed from the editor to the document builder (keyed by app id), used once.
@MainActor enum WishDocStyles {
    static var pending: [String: [WishParaStyle]] = [:]
    static func take(_ appID: String) -> [WishParaStyle] { defer { pending[appID] = nil }; return pending[appID] ?? [] }
}

enum WishRichText {
    static let paperWidth: CGFloat = 640
    static let pageHeight: CGFloat = 640 * 1.4142
    static let pixelsPerPoint: Double = 1654.0 / 640.0

    static func baseFont(_ size: CGFloat = 12) -> NSFont { NSFont(name: "Helvetica Neue", size: size) ?? NSFont.systemFont(ofSize: size) }

    static func plain(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: baseFont(), .foregroundColor: NSColor.black])
    }

    static func hex(_ color: NSColor?) -> String {
        guard let c = color?.usingColorSpace(.sRGB) else { return "#1F2A2E" }
        return String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }

    /// Paragraphs (blank-line separated, like before) with the look of each.
    static func paragraphs(of text: NSAttributedString) -> [(String, WishParaStyle)] {
        let whole = text.string as NSString
        var result: [(String, WishParaStyle)] = []
        var start = 0
        func close(_ end: Int) {
            guard end > start else { return }
            let range = NSRange(location: start, length: end - start)
            let raw = whole.substring(with: range)
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let lead = raw.count - raw.drop(while: { $0.isWhitespace || $0.isNewline }).count
            let probe = min(max(0, start + lead), max(0, whole.length - 1))
            let attrs = text.attributes(at: probe, effectiveRange: nil)
            var style = WishParaStyle()
            if let font = attrs[.font] as? NSFont {
                let traits = NSFontManager.shared.traits(of: font)
                style.bold = traits.contains(.boldFontMask)
                style.italic = traits.contains(.italicFontMask)
                style.size = Double(font.pointSize) * pixelsPerPoint
                let family = font.familyName ?? "Helvetica Neue"
                style.fontName = family
            }
            if let paragraph = attrs[.paragraphStyle] as? NSParagraphStyle {
                switch paragraph.alignment { case .center: style.align = "center"; case .right: style.align = "right"; default: style.align = "left" }
            }
            style.underline = ((attrs[.underlineStyle] as? Int) ?? 0) != 0
            style.colorHex = hex(attrs[.foregroundColor] as? NSColor)
            result.append((trimmed, style))
        }
        var i = 0
        while i < whole.length {
            if whole.character(at: i) == 10, i + 1 < whole.length, whole.character(at: i + 1) == 10 {
                close(i)
                i += 2
                while i < whole.length, whole.character(at: i) == 10 { i += 1 }
                start = i
            } else { i += 1 }
        }
        close(whole.length)
        return result
    }
}

@MainActor final class WishPaperController: ObservableObject {
    weak var textView: NSTextView?
    let basic = TemplateRichEditorController()

    func attach(_ view: NSTextView) { textView = view; basic.textView = view }

    func setPlain(_ text: String) {
        guard let view = textView else { return }
        view.textStorage?.setAttributedString(WishRichText.plain(text))
        view.didChangeText()
    }
    func bold() { basic.toggleBold() }
    func italic() { basic.toggleItalic() }
    func underline() { basic.toggleUnderline() }
    func size(_ delta: CGFloat) {
        guard let view = textView else { return }
        var current: CGFloat = 12
        if view.selectedRange().length == 0 {
            current = (view.typingAttributes[.font] as? NSFont)?.pointSize ?? 12
        } else if let storage = view.textStorage,
                  let font = storage.attribute(.font, at: view.selectedRange().location, effectiveRange: nil) as? NSFont {
            current = font.pointSize
        }
        basic.setFontSize(min(72, max(8, current + delta)))
    }
    func setSize(_ points: CGFloat) { basic.setFontSize(points) }
    func color(_ color: NSColor) { basic.setColor(color) }
    func align(_ choice: Int) {
        guard let view = textView else { return }
        switch choice { case 0: view.alignLeft(nil); case 1: view.alignCenter(nil); case 2: view.alignRight(nil); default: view.alignJustified(nil) }
    }
    func font(_ family: String) {
        guard let view = textView else { return }
        let manager = NSFontManager.shared
        func change(_ old: NSFont) -> NSFont {
            let traits = manager.traits(of: old)
            var made = manager.convert(old, toFamily: family)
            if traits.contains(.boldFontMask) { made = manager.convert(made, toHaveTrait: .boldFontMask) }
            if traits.contains(.italicFontMask) { made = manager.convert(made, toHaveTrait: .italicFontMask) }
            return made
        }
        let range = view.selectedRange()
        if range.length == 0 { view.typingAttributes[.font] = change(view.typingAttributes[.font] as? NSFont ?? WishRichText.baseFont()); return }
        guard let storage = view.textStorage else { return }
        var updates: [(NSRange, NSFont)] = []
        storage.enumerateAttribute(.font, in: range, options: []) { value, sub, _ in updates.append((sub, change(value as? NSFont ?? WishRichText.baseFont()))) }
        storage.beginEditing(); for (r, f) in updates { storage.addAttribute(.font, value: f, range: r) }; storage.endEditing()
        view.setSelectedRange(range); view.didChangeText()
    }
    func insert(_ text: String) { textView?.insertText(text, replacementRange: textView?.selectedRange() ?? NSRange(location: 0, length: 0)) }
    func undo() { textView?.undoManager?.undo() }
    func redo() { textView?.undoManager?.redo() }
}

/// The text view draws a faint line and "Page n" where each page of the paper ends.
private final class WishPaperTextView: NSTextView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let page = WishRichText.pageHeight
        var n = 1
        var y = page
        while y < bounds.height + page {
            NSColor.black.withAlphaComponent(0.18).setStroke()
            let path = NSBezierPath(); path.setLineDash([6, 4], count: 2, phase: 0)
            path.move(to: NSPoint(x: 0, y: y)); path.line(to: NSPoint(x: bounds.width, y: y)); path.lineWidth = 1; path.stroke()
            ("Page \(n + 1)" as NSString).draw(at: NSPoint(x: bounds.width - 64, y: y + 4), withAttributes: [.font: NSFont.systemFont(ofSize: 9, weight: .semibold), .foregroundColor: NSColor.black.withAlphaComponent(0.35)])
            y += page; n += 1
        }
    }
}

struct WishPaperEditor: NSViewRepresentable {
    @Binding var rtf: Data?
    let controller: WishPaperController
    let initialText: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = true
        scroll.backgroundColor = .white
        scroll.borderType = .noBorder
        scroll.appearance = NSAppearance(named: .aqua)
        let view = WishPaperTextView(frame: NSRect(x: 0, y: 0, width: WishRichText.paperWidth, height: WishRichText.pageHeight))
        view.isRichText = true
        view.allowsUndo = true
        view.usesFontPanel = true
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        view.textContainerInset = NSSize(width: 54, height: 60)
        view.backgroundColor = .white
        view.drawsBackground = true
        view.insertionPointColor = .black
        view.appearance = NSAppearance(named: .aqua)
        view.typingAttributes = [.font: WishRichText.baseFont(), .foregroundColor: NSColor.black]
        view.minSize = NSSize(width: 0, height: WishRichText.pageHeight)
        view.delegate = context.coordinator
        if let saved = TemplateRichEditorController.attributed(rtf), saved.length > 0 { view.textStorage?.setAttributedString(saved) }
        else { view.textStorage?.setAttributedString(WishRichText.plain(initialText)) }
        scroll.documentView = view
        controller.attach(view)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        if let view = scroll.documentView as? NSTextView { controller.attach(view) }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: WishPaperEditor
        init(_ parent: WishPaperEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.rtf = TemplateRichEditorController.rtf(view.attributedString())
            view.needsDisplay = true
        }
    }
}

/// One icon button of the toolbar. The name shows under it while the pointer is over it.
private struct RichIcon: View {
    let symbol: String
    let name: String
    var active = false
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(hover || active ? WZ.ink : WZ.text)
                .frame(width: 30, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(hover || active ? AnyShapeStyle(WZ.gradient) : AnyShapeStyle(Color.clear)))
        }
        .buttonStyle(.kdPress)
        .onHover { hover = $0 }
        .help(name)
        .overlay(alignment: .top) {
            if hover {
                Text(name).font(ZervaFonts.text(10.5, .bold)).foregroundStyle(WZ.ink)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(WZ.gradient))
                    .fixedSize().offset(y: 34).zIndex(10).allowsHitTesting(false)
            }
        }
        .zIndex(hover ? 10 : 0)
    }
}

struct WishRichToolbar: View {
    @ObservedObject var controller: WishPaperController
    private static let swatches: [(String, NSColor)] = [("Black", .black), ("Navy", NSColor(srgbRed: 0.1, green: 0.16, blue: 0.4, alpha: 1)), ("Maroon", NSColor(srgbRed: 0.5, green: 0.1, blue: 0.18, alpha: 1)), ("Gold", NSColor(srgbRed: 0.72, green: 0.53, blue: 0.16, alpha: 1)), ("Green", NSColor(srgbRed: 0.13, green: 0.4, blue: 0.27, alpha: 1)), ("Grey", NSColor.darkGray)]
    private static let fonts = ["Helvetica Neue", "Georgia", "Times New Roman", "Palatino", "Baskerville", "Didot", "Avenir Next", "Courier New"]
    private static let sizes: [CGFloat] = [9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 36]

    var body: some View {
        HStack(spacing: 2) {
            RichIcon(symbol: "arrow.uturn.backward", name: "Undo") { controller.undo() }
            RichIcon(symbol: "arrow.uturn.forward", name: "Redo") { controller.redo() }
            divider
            Menu {
                ForEach(Self.fonts, id: \.self) { name in Button(name) { controller.font(name) } }
            } label: { Image(systemName: "textformat").font(.system(size: 13, weight: .semibold)).foregroundStyle(WZ.text).frame(width: 30, height: 28) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Font")
            Menu {
                ForEach(Self.sizes, id: \.self) { value in Button("\(Int(value)) pt") { controller.setSize(value) } }
            } label: { Image(systemName: "textformat.size").font(.system(size: 13, weight: .semibold)).foregroundStyle(WZ.text).frame(width: 30, height: 28) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Text size")
            RichIcon(symbol: "minus", name: "Smaller") { controller.size(-1) }
            RichIcon(symbol: "plus", name: "Bigger") { controller.size(1) }
            divider
            RichIcon(symbol: "bold", name: "Bold") { controller.bold() }
            RichIcon(symbol: "italic", name: "Italic") { controller.italic() }
            RichIcon(symbol: "underline", name: "Underline") { controller.underline() }
            Menu {
                ForEach(Array(Self.swatches.enumerated()), id: \.offset) { _, item in Button(item.0) { controller.color(item.1) } }
            } label: { Image(systemName: "paintpalette").font(.system(size: 13, weight: .semibold)).foregroundStyle(WZ.text).frame(width: 30, height: 28) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Text colour")
            divider
            RichIcon(symbol: "text.alignleft", name: "Align left") { controller.align(0) }
            RichIcon(symbol: "text.aligncenter", name: "Centre") { controller.align(1) }
            RichIcon(symbol: "text.alignright", name: "Align right") { controller.align(2) }
            RichIcon(symbol: "text.justify", name: "Justify") { controller.align(3) }
            divider
            RichIcon(symbol: "curlybraces", name: "Insert a word you type each time") { controller.insert("{{name}}") }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Capsule().fill(WZ.panel2))
        .overlay(Capsule().stroke(WZ.gold.opacity(0.35), lineWidth: 1))
    }

    private var divider: some View { Rectangle().fill(WZ.line).frame(width: 1, height: 18).padding(.horizontal, 4) }
}
