// "More looks": turns a finished AppDesigner design into a ready prompt plus its pictures, and sends them to ChatGPT or Gemini
// in the browser side panel so 2 to 5 more template options come back.
import SwiftUI
import AppKit

enum DesignMorePrompt {
    /// What the AI is told about the design. The printed text, logo, icons and pictures stay; the boxes apps fill stay blank and unnamed.
    @MainActor static func text(for design: AppDesign, pages: [ImageTemplate], count: Int) -> String {
        let title = design.appTitle ?? design.name
        var lines = [String]()
        lines.append("I am designing a template called \"\(title)\". The attached picture\(pages.count == 1 ? " is" : "s are") its current page\(pages.count == 1 ? "" : "s").")
        lines.append("Create \(count) more template options for it. Each option must look clearly different (layout, colours, type style) while keeping the same size and the same fixed content.")
        lines.append("")
        lines.append("KEEP exactly as in the pictures: every fixed text, image, logo and icon.")
        lines.append("LEAVE EMPTY: the blank areas where my own content will be added later. Do not write any words, names, labels, sample text or placeholders in them, and do not put anything in them. Keep them empty, in the same places, as clean blank space of the same size.")
        for (index, page) in pages.enumerated() {
            let texts = page.slots.filter { $0.kind == .text }
            let pictures = page.slots.filter { $0.kind == .image }
            lines.append("")
            lines.append("Page \(index + 1): \(page.pixelWidth) x \(page.pixelHeight) px. Empty areas to keep: \(texts.count) for text, \(pictures.count) for a picture.")
            for slot in page.slots where slot.kind != .logo {
                let place = "centre \(Int(slot.cx * 100))% across and \(Int(slot.cy * 100))% down, \(Int(slot.w * 100))% wide, \(Int(slot.h * 100))% tall"
                lines.append("- empty \(slot.kind == .text ? "text" : "picture") area: \(place)")
            }
        }
        lines.append("")
        lines.append("Give each option a short name, then the finished picture at the same pixel size. If you cannot draw pictures, give clean HTML and CSS for each option with the empty areas left empty.")
        return lines.joined(separator: "\n")
    }

    /// PNG copies of the design's pages, saved in a temporary folder so the browser can upload them.
    @MainActor static func pictures(for pages: [ImageTemplate]) -> [String] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDoMoreLooks-" + UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var paths = [String]()
        for (index, page) in pages.enumerated() {
            guard let base = TemplateStore.shared.basePicture(for: page),
                  let image = TemplateRenderer.render(page, base: base, texts: [:], images: [:], useSamples: false, maxSide: 1600),
                  let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { continue }
            let file = folder.appendingPathComponent("template-page-\(index + 1).png")
            if (try? png.write(to: file)) != nil { paths.append(file.path) }
        }
        return paths
    }
}

struct DesignMoreLooksSheet: View {
    let designID: String
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var designs = AppDesignStore.shared
    @State private var count = 3
    @State private var prompt = ""
    @State private var pictures = [String]()
    @State private var status = ""

    private var design: AppDesign? { designs.design(id: designID) }
    private var pages: [ImageTemplate] { design.map { TemplateLinks.pages(for: "design:" + $0.id) } ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "sparkles.rectangle.stack.fill").foregroundStyle(Butter.burnt).font(.title3)
                VStack(alignment: .leading, spacing: 1) {
                    Text("More looks for \(design?.appTitle ?? design?.name ?? "this design")").font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa)
                    Text("Your fixed text, logos and icons stay. Blank areas are sent empty, with no names.").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
                }
                Spacer()
                Button("Close") { dismiss() }
            }
            HStack(spacing: 10) {
                Stepper("Options: \(count)", value: $count, in: 2...5).onChange(of: count) { _, _ in rebuild() }.frame(width: 150)
                Text("\(pictures.count) picture\(pictures.count == 1 ? "" : "s") attached").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
                Spacer()
                Button { rebuild() } label: { Label("Refresh prompt", systemImage: "arrow.clockwise") }.controlSize(.small)
            }
            TextEditor(text: $prompt).scrollContentBackground(.hidden).font(ZervaFonts.text(12)).frame(minHeight: 190).padding(6)
                .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10))
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(pictures, id: \.self) { path in
                        if let image = NSImage(contentsOfFile: path) { Image(nsImage: image).resizable().scaledToFit().frame(height: 64).clipShape(RoundedRectangle(cornerRadius: 6)) }
                    }
                }
            }
            HStack(spacing: 8) {
                Button { send("ChatGPT") } label: { Label("Send to ChatGPT", systemImage: "paperplane.fill") }.buttonStyle(.kdProminent).tint(Butter.coral)
                Button { send("Gemini") } label: { Label("Send to Gemini", systemImage: "paperplane.fill") }.buttonStyle(.kdProminent).tint(Butter.coral)
                Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(prompt, forType: .string); status = "Prompt copied." } label: { Label("Copy", systemImage: "doc.on.doc") }
                Spacer()
            }
            if !status.isEmpty { Text(status).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.cocoa) }
            Text("The browser opens in the side panel, the pictures are added and the prompt is sent. Sign in on the site once if it asks.").font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted)
        }
        .padding(16).frame(width: 560, height: 560)
        .onAppear { rebuild() }
    }

    private func rebuild() {
        guard let design else { return }
        pictures = DesignMorePrompt.pictures(for: pages)
        prompt = DesignMorePrompt.text(for: design, pages: pages, count: count)
    }

    private func send(_ site: String) {
        guard let target = PromptTargets.load().first(where: { $0.name == site }) else { status = "\(site) is not in your Prompt Builder sites. Add it there first."; return }
        NotificationCenter.default.post(name: .keydoSendPrompt, object: PromptDispatchRequest(target: target, prompt: prompt, files: pictures))
        status = "Opening \(site) in the side panel with \(pictures.count) picture\(pictures.count == 1 ? "" : "s") and your prompt…"
    }
}
