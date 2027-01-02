import SwiftUI

/// Tools: what KeyDo makes and does on the phone, in the same look as the Mac app. The keyboard's own switches are in Settings.
struct ToolsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        KDScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Tools").font(ZervaFonts.text(38, .bold)).tracking(-1.6).padding(.bottom, 2)
                    KDTalkCard { model.showDictation = true }
                    HStack(spacing: 12) {
                        KDTile(title: "Photo card", line: "Birthdays and thanks", ground: KDTint.coral, prints: ["sticker", "bloom", "cover"]) { model.card = Card() }
                        KDTile(title: "Poster", line: "AI designs it", ground: KDTint.sky, prints: ["poster-sale", "poster-summer", "poster-winter"]) { model.poster = Poster() }
                    }
                    HStack(spacing: 12) {
                        KDTile(title: "Certificate", line: "Ready in seconds", ground: KDTint.lilac, prints: ["certposter", "certseal"], wide: true) { var card = Card(); card.occasion = "certificate"; model.card = card }
                        KDTile(title: "Reply", line: "In your tone", ground: KDTint.sun, bubbles: true) { model.reply = "friendly" }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 24)
            }
        }
    }
}

enum KDTint {
    static let coral = Color(red: 0.988, green: 0.467, blue: 0.302), sky = Color(red: 0.749, green: 0.878, blue: 0.925), sun = Color(red: 0.965, green: 0.761, blue: 0.110), lilac = Color(red: 0.808, green: 0.780, blue: 0.953)
}

struct KDTalkCard: View {
    var action: () -> Void
    private static let heights: [CGFloat] = [16, 32, 54, 28, 66, 40, 58, 24, 44, 18]
    var body: some View {
        Button(action: action) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Talk to KeyDo").font(ZervaFonts.text(29, .bold)).tracking(-1.1)
                    Text("Say it. It gets done.").font(ZervaFonts.text(15, .semibold))
                }
                Spacer(minLength: 8)
                HStack(spacing: 4) { ForEach(Array(Self.heights.enumerated()), id: \.offset) { bar in Capsule().fill(KDTint.coral).frame(width: 5, height: bar.element) } }.frame(height: 70)
            }
            .foregroundColor(.white).padding(20).frame(maxWidth: .infinity).frame(height: 138, alignment: .bottom)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Butter.deep))
        }
        .buttonStyle(KDPressStyle(scale: 0.97)).accessibilityLabel("Talk to KeyDo")
    }
}

/// A tile with real work on it.
struct KDTile: View {
    var title: String
    var line: String
    var ground: Color
    var prints: [String] = []
    var wide = false
    var bubbles = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    if bubbles {
                        VStack(spacing: 8) {
                            bubble(86, .white, .leading); bubble(104, Butter.onCoral, .trailing); bubble(64, Butter.onCoral, .trailing)
                        }
                        .padding(.horizontal, 20).padding(.top, 14)
                    }
                    ForEach(Array(prints.enumerated()), id: \.offset) { item in
                        if let image = Self.print(item.element) {
                            let side = CGFloat(item.offset) - CGFloat(prints.count - 1) / 2
                            Image(uiImage: image).resizable().scaledToFill().frame(width: wide ? 104 : 74, height: wide ? 74 : 92).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)).shadow(color: .black.opacity(0.25), radius: 5, y: 3)
                                .rotationEffect(.degrees(Double(side) * 7)).offset(x: side * (wide ? 32 : 36), y: abs(side) * 6 + 12).zIndex(side == 0 || wide && side > 0 ? 1 : 0)
                        }
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 122).clipped().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(ZervaFonts.text(20, .bold)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.8)
                    Text(line).font(ZervaFonts.text(13.5, .medium)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 15).padding(.top, 8).padding(.bottom, 14).frame(maxWidth: .infinity, alignment: .leading).background(ground)
            }
            .foregroundColor(Butter.onCoral).background(ground).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(KDPressStyle(scale: 0.95)).accessibilityLabel(title + ". " + line)
    }
    private func bubble(_ size: CGFloat, _ colour: Color, _ side: Alignment) -> some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous).fill(colour).frame(width: size, height: 24).frame(maxWidth: .infinity, alignment: side)
    }
    static func print(_ name: String) -> UIImage? { Bundle.main.url(forResource: "Cards", withExtension: nil).flatMap { UIImage(contentsOfFile: $0.appendingPathComponent("thumbs/" + name + ".jpg").path) } }
}

/// The keyboard's tools, each with a switch. Shown in Settings.
struct KeyboardToolsView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            ForEach(FeatureRegistry.all, id: \.id) { feature in
                HStack(spacing: 12) {
                    Image(systemName: feature.symbol).font(.system(size: 16, weight: .semibold)).foregroundColor(Butter.cocoa).frame(width: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(feature.title).font(ZervaFonts.text(16, .semibold)).foregroundColor(Butter.cocoa)
                        if let why = missing(feature) { Text(why).font(ZervaFonts.text(13)).foregroundColor(Butter.inkMuted) }
                    }
                    Spacer(minLength: 0)
                    Toggle("", isOn: Binding(get: { !model.disabledFeatures.contains(feature.id) }, set: { on in if on { model.disabledFeatures.remove(feature.id) } else { model.disabledFeatures.insert(feature.id) } }))
                        .labelsHidden().tint(Butter.coral).accessibilityLabel(feature.title)
                }
                .padding(.vertical, 9)
            }
        }
        .kdCard(padding: 14)
    }
    private func missing(_ feature: any KeyDoFeature) -> String? {
        feature.requirements.first { if case .appInstalled(let scheme) = $0 { return !model.installedSchemes.contains(scheme) }; return false }?.explanation
    }
}
