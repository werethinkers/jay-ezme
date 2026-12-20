// EzMeWishImagePromptView.swift
// The "Image Prompt Writer" screen in WishStudio: a playful line-art stage, big friendly buttons,
// a prompt that rewrites itself with every move, ten ready scenes (each a GIF) and a product mode.
import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Small building blocks

struct IPPill: View {
    let title: String
    var emoji: String? = nil
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let emoji { Text(emoji).font(ZervaFonts.text(13)) }
                Text(title).font(ZervaFonts.text(12, .semibold)).lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .foregroundStyle(WishLightTheme.ink)
            .background(RoundedRectangle(cornerRadius: 10).fill(on ? Butter.coral : Color.white))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? Butter.coral : WishLightTheme.line, lineWidth: 1))
        }
        .buttonStyle(.kdPress)
    }
}

struct IPCard<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(ZervaFonts.text(13, .bold)).foregroundStyle(Butter.cocoa)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(WishLightTheme.line, lineWidth: 1))
    }
}

// MARK: - Screen

struct ImagePromptView: View {
    @ObservedObject var state: ImagePromptState

    private let pillColumns = [GridItem(.adaptive(minimum: 92), spacing: 6)]
    private let smallColumns = [GridItem(.adaptive(minimum: 64), spacing: 6)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                HStack(alignment: .top, spacing: 18) {
                    controls.frame(width: 340)
                    VStack(alignment: .leading, spacing: 14) {
                        stage
                        promptPanel
                    }
                    .frame(maxWidth: .infinity)
                }
                scenes
            }
            .padding(26)
            .frame(maxWidth: 1260, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Image Prompt Writer").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                Text("Play with the line art. Turn it, tilt the camera, zoom in. The prompt rewrites itself with every move.")
                    .font(ZervaFonts.text(13.5)).foregroundStyle(WishLightTheme.muted)
            }
            Spacer()
            Picker("", selection: $state.mode) {
                ForEach(IPMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 220)
        }
    }

    // MARK: controls

    private var controls: some View {
        VStack(spacing: 12) {
            if state.mode == .person {
                IPCard("Touch a body part") {
                    LazyVGrid(columns: pillColumns, spacing: 6) {
                        ForEach(IPBodyPart.allCases) { part in
                            IPPill(title: part.title, emoji: part.emoji, on: state.selectedPart == part) {
                                state.select(state.selectedPart == part ? nil : part)
                            }
                        }
                    }
                    Text("You can also touch the figure on the stage. Its options open here.")
                        .font(ZervaFonts.text(11.5)).foregroundStyle(WishLightTheme.muted)
                    if let part = state.selectedPart {
                        Divider()
                        IPBodyPanel(state: state, part: part)
                    }
                }
                IPCard("Who") {
                    LazyVGrid(columns: pillColumns, spacing: 6) {
                        ForEach(IPWho.allCases) { who in
                            IPPill(title: who.title, on: state.s.who == who) { state.s.who = who }
                        }
                    }
                }
                IPCard("What are they doing?") {
                    LazyVGrid(columns: pillColumns, spacing: 6) {
                        ForEach(IPAction.allCases) { action in
                            IPPill(title: action.title, emoji: action.emoji, on: state.s.action == action) { state.s.action = action }
                        }
                    }
                }
            } else {
                productCard
            }
            IPCard("Turn it") {
                LazyVGrid(columns: smallColumns, spacing: 6) {
                    yawPill("Front", 0)
                    yawPill("\u{00BE} right", 45)
                    yawPill("Side", 90)
                    yawPill("\u{00BE} back", 135)
                    yawPill("Back", 180)
                    yawPill("Side L", 270)
                }
                sliderRow("Angle", $state.s.yaw, 0...359)
                IPPill(title: state.s.spin ? "360\u{00B0} spin is on" : "Make it spin 360\u{00B0}", emoji: "\u{1F504}", on: state.s.spin) { state.s.spin.toggle() }
            }
            IPCard("Camera") {
                LazyVGrid(columns: smallColumns, spacing: 6) {
                    pitchPill("Low", -28)
                    pitchPill("Eye level", 0)
                    pitchPill("High", 30)
                    pitchPill("Top-down", 70)
                }
                sliderRow("Height", $state.s.pitch, -45...85)
                sliderRow("Tilt", $state.s.roll, -25...25)
                LazyVGrid(columns: smallColumns, spacing: 6) {
                    ForEach([24, 35, 50, 85], id: \.self) { mm in
                        IPPill(title: "\(mm)mm", on: state.s.lens == mm) { state.s.lens = mm }
                    }
                }
                LazyVGrid(columns: smallColumns, spacing: 6) {
                    ForEach(IPShot.allCases) { shot in
                        IPPill(title: shot.title, on: state.s.shot == shot) { state.s.shot = shot }
                    }
                }
            }
            IPCard("Look") {
                LazyVGrid(columns: pillColumns, spacing: 6) {
                    ForEach(IPStyle.allCases) { style in
                        IPPill(title: style.title, on: state.s.style == style) { state.s.style = style }
                    }
                }
                HStack(spacing: 8) {
                    ForEach(IPPalette.all) { p in
                        Circle().fill(Color(wishHex: p.top)).frame(width: 26, height: 26)
                            .overlay(Circle().strokeBorder(state.s.palette == p.id ? Butter.cocoa : Color.clear, lineWidth: 3))
                            .onTapGesture { state.s.palette = p.id }
                    }
                }
                if state.s.style == .lineArt {
                    Text("Line art is black on white. Pick another look to see the colours.")
                        .font(ZervaFonts.text(11.5)).foregroundStyle(WishLightTheme.muted)
                }
            }
            IPCard("Place and light") {
                LazyVGrid(columns: pillColumns, spacing: 6) {
                    ForEach(IPBackground.allCases) { bg in
                        IPPill(title: bg.title, on: state.s.background == bg) { state.s.background = bg }
                    }
                }
                LazyVGrid(columns: pillColumns, spacing: 6) {
                    ForEach(IPLight.allCases) { light in
                        IPPill(title: light.title, on: state.s.light == light) { state.s.light = light }
                    }
                }
                LazyVGrid(columns: pillColumns, spacing: 6) {
                    ForEach(IPMood.allCases) { mood in
                        IPPill(title: mood.title, on: state.s.mood == mood) { state.s.mood = mood }
                    }
                }
            }
        }
    }

    private func yawPill(_ title: String, _ value: Double) -> some View {
        IPPill(title: title, on: !state.s.spin && abs(state.s.yaw - value) < 1) {
            state.s.spin = false
            state.s.yaw = value
        }
    }

    private func pitchPill(_ title: String, _ value: Double) -> some View {
        IPPill(title: title, on: abs(state.s.pitch - value) < 2) { state.s.pitch = value }
    }

    private func sliderRow(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Text(title).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa).frame(width: 52, alignment: .leading)
            Slider(value: value, in: range).tint(Butter.coral)
            Text("\(Int(value.wrappedValue))\u{00B0}").font(.system(size: 12).monospacedDigit()).foregroundStyle(Butter.cocoa)
                .frame(width: 44, alignment: .trailing)
        }
    }

    // MARK: product

    private var productCard: some View {
        IPCard("Your product") {
            HStack(spacing: 6) {
                IPPill(title: state.productImage == nil ? "Upload a product PNG" : "Choose another", emoji: "\u{1F4E4}", on: true) { chooseProduct() }
                if state.productImage != nil {
                    IPPill(title: "Remove", on: false) { state.clearProduct() }.frame(width: 90)
                }
            }
            Text(state.productImage == nil
                 ? "A sample gift box is showing. Upload a picture, or drop one on the stage, and KeyDo draws its line art."
                 : "This is the line art of your picture. Turn it and tilt the camera.")
                .font(ZervaFonts.text(11.5)).foregroundStyle(WishLightTheme.muted)
            TextField("What is it? For example brass diya gift box", text: $state.productName).textFieldStyle(.roundedBorder)
            TextField("Material or finish, for example matte brass", text: $state.productMaterial).textFieldStyle(.roundedBorder)
            if state.productImage != nil {
                HStack(spacing: 8) {
                    Text("Line detail").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                    Slider(value: $state.lineDetail, in: 0...1).tint(Butter.coral)
                }
            }
        }
    }

    private func chooseProduct() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Choose a product picture"
        if panel.runModal() == .OK, let url = panel.url { state.loadProduct(url) }
    }

    // MARK: stage

    private var stage: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !(state.playing || state.s.spin))) { timeline in
                    let frame = state.frame(time: timeline.date.timeIntervalSinceReferenceDate)
                    IPCanvas(frame: frame)
                }
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { value in
                    state.tap(at: value.location, size: geo.size)
                })
            }
            .frame(height: 470)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(WishLightTheme.line, lineWidth: 1))
            .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
                guard let provider = providers.first else { return false }
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url { Task { @MainActor in state.loadProduct(url) } }
                }
                return true
            }
            HStack(spacing: 8) {
                IPPill(title: state.playing ? "Pause" : "Play", emoji: state.playing ? "\u{23F8}" : "\u{25B6}\u{FE0F}", on: false) { state.playing.toggle() }
                    .frame(width: 110)
                if !state.playing {
                    Text("Move").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                    Slider(value: $state.phase, in: 0...1).tint(Butter.coral)
                } else {
                    Spacer()
                }
            }
            Text(state.message).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.cocoa)
        }
    }

    // MARK: prompt

    private var promptPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Your prompt").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
                Spacer()
                Picker("", selection: $state.detail) {
                    ForEach(IPDetail.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 240)
            }
            Text(state.promptAttributed)
                .font(ZervaFonts.text(14))
                .foregroundStyle(Butter.cocoa)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(WishLightTheme.line, lineWidth: 1))
            if state.enhanced != nil {
                Text("Enhanced by AI. Move anything to go back to the live prompt.")
                    .font(ZervaFonts.text(11.5)).foregroundStyle(WishLightTheme.muted)
            }
            TextField("Add your own words, for example holding a red umbrella", text: $state.s.extra)
                .textFieldStyle(.roundedBorder)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                IPPill(title: "Copy prompt", emoji: "\u{1F4CB}", on: true) { state.copyPrompt() }
                IPPill(title: state.busy ? "Thinking\u{2026}" : "Enhance with AI", emoji: "\u{2728}", on: false) {
                    Task { @MainActor in await state.enhanceWithAI() }
                }
                IPPill(title: "Surprise me", emoji: "\u{1F3B2}", on: false) { state.surprise() }
                IPPill(title: "Save as GIF", emoji: "\u{1F39E}", on: true) {
                    Task { @MainActor in
                        state.message = "Making the GIF\u{2026}"
                        state.message = await IPGif.save(state.s, mode: state.mode, product: state.productImage,
                                                         lines: state.productLines, fill: state.productFill,
                                                         name: state.mode == .person ? "Image-prompt-" + state.s.action.title : "Product-turntable")
                    }
                }
            }
        }
    }

    // MARK: ten ready scenes

    private var scenes: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("10 ready scenes").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            Text("Each scene is a looping GIF with its prompt. Play with one to change it, copy its prompt, or save the GIF.")
                .font(ZervaFonts.text(13.5)).foregroundStyle(WishLightTheme.muted)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240, maximum: 320), spacing: 14)], alignment: .leading, spacing: 14) {
                ForEach(IPScene.all) { scene in sceneCard(scene) }
            }
        }
    }

    private func sceneCard(_ scene: IPScene) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            IPSceneThumb(scene: scene)
                .frame(height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(WishLightTheme.line, lineWidth: 1))
            Text(scene.title).font(ZervaFonts.text(14, .bold)).foregroundStyle(Butter.cocoa)
            Text(scene.blurb).font(ZervaFonts.text(11.5)).foregroundStyle(WishLightTheme.muted)
            Text(state.scenePrompt(scene)).font(ZervaFonts.text(11)).foregroundStyle(Butter.cocoa).lineLimit(4)
            HStack(spacing: 6) {
                IPPill(title: "Play", emoji: "\u{1F3AE}", on: true) {
                    state.apply(scene)
                }
                IPPill(title: "Copy", on: false) { state.copyPrompt(for: scene) }
                IPPill(title: "GIF", emoji: "\u{1F39E}", on: false) {
                    Task { @MainActor in
                        state.message = "Making the GIF\u{2026}"
                        state.message = await IPGif.save(scene.settings, mode: .person, product: nil, lines: nil, fill: nil, name: scene.title)
                    }
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(WishLightTheme.line, lineWidth: 1))
    }
}
