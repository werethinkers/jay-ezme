// EzMeZervaShowcase.swift
// A Zerva-style showcase strip: tilted rounded cards with a pill label, one per existing app.
// Uses the real cover (picture, GIF or video) of an app when it has one; celebration apps (birthday,
// anniversary) show a card drawn by KeyDo itself; other apps show their icon on a Zerva panel.
import SwiftUI
import AppKit

struct ZervaShowcaseItem: Identifiable {
    let id: String
    let title: String
    let label: String
    let coverPath: String
    let framing: WishFraming
    let sample: NSImage?
    let symbol: String
    let open: () -> Void
}

@MainActor enum ZervaSamples {
    private static var cache: [String: NSImage] = [:]
    /// A real card, drawn locally with the same code that makes the cards people send.
    static func card(for name: String) -> NSImage? {
        let lower = name.lowercased()
        let kind: CelebrationCard.Kind
        if lower.contains("birthday") || lower.contains("hbd") { kind = .birthday }
        else if lower.contains("anniversary") || lower.contains("hwa") { kind = .anniversary }
        else { return nil }
        let key = kind == .birthday ? "b" : "a"
        if let hit = cache[key] { return hit }
        guard let data = CelebrationCard.pngData(kind: kind, name: kind == .birthday ? "Rahul" : "Priya & Arjun", sender: CelebrationCard.senderFirstName(), photo: nil),
              let image = NSImage(data: data) else { return nil }
        cache[key] = image
        return image
    }
}

struct ZervaShowcase: View {
    let items: [ZervaShowcaseItem]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("SHOWCASE").font(ZervaFonts.display(30)).tracking(0.5).foregroundStyle(Zerva.text)
            Text("Real cards and covers from your apps. Tap one to open it.").font(ZervaFonts.text(12, .medium)).foregroundStyle(Zerva.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        ShowcaseCard(item: item, tilt: index % 2 == 0 ? -1.6 : 1.4)
                    }
                }
                .padding(.vertical, 14).padding(.horizontal, 4)
            }
        }
    }
}

private struct ShowcaseCard: View {
    let item: ZervaShowcaseItem
    let tilt: Double
    @State private var hover = false

    var body: some View {
        Button(action: item.open) {
            ZStack(alignment: .bottomLeading) {
                surface.frame(width: 190, height: 262).clipped()
                Text(item.label)
                    .font(ZervaFonts.text(11, .bold)).foregroundStyle(Zerva.text)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.62)))
                    .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: Zerva.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Zerva.cardRadius, style: .continuous).stroke(Zerva.line, lineWidth: 1))
            .rotationEffect(.degrees(hover ? 0 : tilt))
            .scaleEffect(hover ? 1.04 : 1)
            .shadow(color: .black.opacity(0.5), radius: hover ? 16 : 8, y: 8)
            .animation(.easeOut(duration: 0.18), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(item.title)
    }

    @ViewBuilder private var surface: some View {
        if !item.coverPath.isEmpty, FileManager.default.fileExists(atPath: item.coverPath) {
            EzCoverMedia(path: item.coverPath, framing: item.framing)
        } else if let image = item.sample {
            Image(nsImage: image).resizable().scaledToFill()
        } else {
            ZStack {
                LinearGradient(colors: [Zerva.panel2, Zerva.panel], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 10) {
                    Image(systemName: item.symbol).font(.system(size: 44)).foregroundStyle(Zerva.accent)
                    Text(item.title).font(ZervaFonts.text(14, .bold)).foregroundStyle(Zerva.text).multilineTextAlignment(.center).padding(.horizontal, 12)
                }
            }
        }
    }
}
