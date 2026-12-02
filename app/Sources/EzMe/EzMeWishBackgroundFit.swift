// Wish Studio: crop and resize a background. Backgrounds keep their own size and shape when imported; this sheet is for
// the times you want a different shape (1:1, 4:5, 9:16, 16:9, A4) or a smaller picture. Nothing is resized unless asked.
import SwiftUI
import AppKit

struct WishBackgroundFitSheet: View {
    var image: NSImage
    var onUse: (NSImage, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var ratio: Shape = .original
    @State private var sel = CGRect(x: 0, y: 0, width: 1, height: 1)
    @State private var dragStart: CGPoint?
    @State private var keepSize = true
    @State private var widthText = ""

    enum Shape: String, CaseIterable, Identifiable {
        case original = "Original", free = "Free", square = "1:1", four5 = "4:5", three4 = "3:4", story = "9:16", wide = "16:9", a4 = "A4"
        var id: String { rawValue }
        /// Width divided by height; nil when the shape is not fixed.
        var value: Double? {
            switch self {
            case .original, .free: return nil
            case .square: return 1
            case .four5: return 0.8
            case .three4: return 0.75
            case .story: return 9.0 / 16.0
            case .wide: return 16.0 / 9.0
            case .a4: return 210.0 / 297.0
            }
        }
    }

    private var px: CGSize { TemplateImages.pixelSize(image) }
    private var imageAspect: Double { Double(px.width) / Double(max(1, px.height)) }
    private var shown: CGSize {
        let box = CGSize(width: 560, height: 360)
        let scale = min(box.width / max(1, px.width), box.height / max(1, px.height))
        return CGSize(width: max(40, px.width * scale), height: max(40, px.height * scale))
    }
    private var cropPixels: CGSize { CGSize(width: max(1, (sel.width * px.width).rounded()), height: max(1, (sel.height * px.height).rounded())) }
    private var outputSize: CGSize {
        guard !keepSize, let wanted = Int(widthText), wanted >= 16 else { return cropPixels }
        let scale = Double(wanted) / Double(cropPixels.width)
        return CGSize(width: Double(wanted), height: max(1, (cropPixels.height * scale).rounded()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Crop and resize").font(.system(size: 17, weight: .semibold))
            Text("Your picture keeps its own size. Pick a shape or drag on the picture to choose the part to keep.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(Shape.allCases) { item in
                    Button { choose(item) } label: {
                        Text(item.rawValue).font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(ratio == item ? Butter.coral.opacity(0.14) : Color.clear))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(ratio == item ? Butter.coral : Color.primary.opacity(0.14), lineWidth: 0.5))
                    }.buttonStyle(.plain)
                }
            }
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.5, opacity: 0.12)).frame(width: shown.width, height: shown.height)
                Image(nsImage: image).resizable().frame(width: shown.width, height: shown.height)
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: shown))
                    path.addRect(CGRect(x: sel.minX * shown.width, y: sel.minY * shown.height, width: sel.width * shown.width, height: sel.height * shown.height))
                }
                .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true)).allowsHitTesting(false)
                Rectangle().stroke(Color.white, lineWidth: 1.5)
                    .frame(width: sel.width * shown.width, height: sel.height * shown.height)
                    .offset(x: sel.minX * shown.width, y: sel.minY * shown.height).allowsHitTesting(false)
            }
            .frame(width: shown.width, height: shown.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4)
                .onChanged { value in
                    if dragStart == nil { dragStart = unit(value.startLocation); if ratio == .original { ratio = .free } }
                    if let start = dragStart { sel = rect(from: start, to: unit(value.location)) }
                }
                .onEnded { _ in dragStart = nil })
            .frame(maxWidth: .infinity)
            HStack(spacing: 12) {
                Text("Keeps \(Int(cropPixels.width)) \u{00D7} \(Int(cropPixels.height)) px").font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Toggle("Keep original size", isOn: $keepSize).toggleStyle(.checkbox).font(.system(size: 12))
                if !keepSize {
                    TextField("Width", text: $widthText).textFieldStyle(.roundedBorder).frame(width: 74)
                    Text("px wide \u{2192} \(Int(outputSize.width)) \u{00D7} \(Int(outputSize.height))").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                Button("Reset") { ratio = .original; sel = CGRect(x: 0, y: 0, width: 1, height: 1) }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Add as new background") { finish(replace: false) }
                Button("Replace this background") { finish(replace: true) }.buttonStyle(.borderedProminent).tint(Butter.coral)
            }
        }
        .padding(20)
        .frame(width: 620)
    }

    private func unit(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(0, point.x / shown.width), 1), y: min(max(0, point.y / shown.height), 1))
    }

    private func choose(_ item: Shape) {
        ratio = item
        switch item {
        case .original: sel = CGRect(x: 0, y: 0, width: 1, height: 1)
        case .free: break
        default:
            guard let r = item.value else { return }
            var w = 1.0, h = imageAspect / r
            if h > 1 { h = 1; w = r / imageAspect }
            sel = CGRect(x: (1 - w) / 2, y: (1 - h) / 2, width: w, height: h)
        }
    }

    private func rect(from a: CGPoint, to b: CGPoint) -> CGRect {
        guard let r = ratio.value else {
            return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: max(0.02, abs(a.x - b.x)), height: max(0.02, abs(a.y - b.y)))
        }
        let sx: CGFloat = b.x >= a.x ? 1 : -1, sy: CGFloat = b.y >= a.y ? 1 : -1
        let room = min(sx > 0 ? 1 - a.x : a.x, (sy > 0 ? 1 - a.y : a.y) * r / imageAspect)
        let w = max(0.02, min(abs(b.x - a.x), room))
        let h = w * imageAspect / r
        return CGRect(x: sx > 0 ? a.x : a.x - w, y: sy > 0 ? a.y : a.y - h, width: w, height: h)
    }

    private func finish(replace: Bool) {
        guard let cg = TemplateImages.cgImage(image) else { dismiss(); return }
        let box = CGRect(x: (sel.minX * Double(cg.width)).rounded(), y: (sel.minY * Double(cg.height)).rounded(),
                         width: max(1, (sel.width * Double(cg.width)).rounded()), height: max(1, (sel.height * Double(cg.height)).rounded()))
        guard let cut = cg.cropping(to: box) else { dismiss(); return }
        let target = outputSize
        var result: NSImage
        if Int(target.width) == cut.width && Int(target.height) == cut.height {
            result = NSImage(size: NSSize(width: cut.width, height: cut.height))
            result.addRepresentation(NSBitmapImageRep(cgImage: cut))
        } else if let rep = TemplateImages.bitmap(width: Int(target.width), height: Int(target.height)), let context = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            context.cgContext.interpolationQuality = .high
            context.cgContext.draw(cut, in: CGRect(x: 0, y: 0, width: Int(target.width), height: Int(target.height)))
            NSGraphicsContext.restoreGraphicsState()
            result = NSImage(size: NSSize(width: Int(target.width), height: Int(target.height)))
            result.addRepresentation(rep)
        } else { dismiss(); return }
        onUse(result, replace)
        dismiss()
    }
}
