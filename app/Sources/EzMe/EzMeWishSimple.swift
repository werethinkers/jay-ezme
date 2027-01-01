// Wish Studio, simple: four steps. 1 Prompt (get four transparent backgrounds from KeyDo or ChatGPT), 2 Design (place
// variables, collections, functions, text, images and a logo; each fixed or dynamic), 3 Activate (the word that runs
// the app), 4 Use (fill in the blanks and make a card).
import SwiftUI
import AppKit

enum WishSimpleTheme {
    // Follows the WishStudio look switch (dark Zerva or light cream); see WZ.
    static var ink: Color { WZ.text }
    static var muted: Color { WZ.muted }
    static var paper: Color { WZ.bg }
    static var white: Color { WZ.panel }
    static var line: Color { WZ.line }
    static var accent: Color { WZ.accent }
    static var soft: Color { WZ.accent.opacity(0.14) }
    static var green: Color { WZ.green }
    static var stage: Color { WZ.stage }
    static func serif(_ size: CGFloat) -> Font { .custom("Georgia", size: size) }
}

private struct SimpleCard<Content: View>: View {
    var title: String = ""
    var trailing: String = ""
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !title.isEmpty {
                HStack {
                    Text(title).font(ZervaFonts.text(15, .semibold)).foregroundStyle(WZ.text)
                    Spacer()
                    if !trailing.isEmpty { Text(trailing).font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted) }
                }
                .padding(.horizontal, 16).padding(.vertical, 13)
                Divider().overlay(WishSimpleTheme.line)
            }
            content()
        }
        .background(RoundedRectangle(cornerRadius: 16).fill(WishSimpleTheme.white))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(WZ.goldLine, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct SimplePrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(ZervaFonts.text(13, .semibold)).foregroundStyle(WZ.ink)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(Capsule().fill(WZ.gradient.opacity(configuration.isPressed ? 0.8 : 1)))
            .kdSquash(configuration.isPressed).kdMagnetic()
    }
}

struct SimpleQuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(ZervaFonts.text(13, .semibold)).foregroundStyle(WishSimpleTheme.ink)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(WishSimpleTheme.white.opacity(configuration.isPressed ? 0.7 : 1)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(WishSimpleTheme.line, lineWidth: 1))
            .kdSquash(configuration.isPressed)
    }
}

// MARK: - The studio

struct WishSimpleStudio: View {
    @ObservedObject var model: WishStudioModel
    @ObservedObject private var designs = AppDesignStore.shared
    @ObservedObject private var templates = TemplateStore.shared
    @State private var step = 0
    @State private var pageIndex = 0
    @State private var hoverTip = ""
    @State private var started = false
    @State private var note = ""
    @State private var showPrompt = false
    @State private var showLibrary = false
    @State private var fitFile: String?
    @State private var selectedSlot: String?
    @State private var draft: ImageTemplate?
    /// Earlier and later versions of the layout, so undo and redo (button or voice) walk through the changes.
    @State private var renameFile: String?
    @State private var renameDraft = ""
    @State private var undoStack: [ImageTemplate] = []
    @State private var redoStack: [ImageTemplate] = []
    @State private var preview: NSImage?
    @State private var shortcut = ""
    @State private var lookFiles: [String] = []
    @State private var previewLook: String?
    @State private var phrases = ""
    @State private var drawing = false
    @State private var filterDraft: Double?
    /// The canvas zoom (1 = readable size, 0 = fit the whole card), the side panel tab, the "Ask KeyDo" box and a custom base colour.
    @State private var zoomLevel: CGFloat = 1
    @State private var inspectorTab = 0
    @State private var askText = ""
    @State private var customBackground = Color.white
    @State private var customTask: Task<Void, Never>?

    private var appID: String { model.appID }
    /// The template a card starts with: set in Activate, used in Use. Saved per app.
    private var defaultTemplate: Int {
        let saved = UserDefaults.standard.integer(forKey: "wishDefaultTemplate." + appID)
        return min(max(saved, 1), max(1, lookFiles.count))
    }
    private func setDefaultTemplate(_ number: Int) {
        UserDefaults.standard.set(number, forKey: "wishDefaultTemplate." + appID)
        if let id = designID, var current = designs.design(id: id) { current.defaultTemplate = number; designs.save(current) }
        selectTemplate(number)
        republishIfActive()
        note = "Template \(number) is now the default, also for typed commands."
    }
    private var heading: String { UserDefaults.standard.string(forKey: "wishHeading." + appID) ?? model.app.name }
    private var designID: String? { WishAppLink.designID(model) }
    private var design: AppDesign? { designs.design(id: designID) }
    private var workingTemplate: ImageTemplate? {
        design.flatMap { d in d.pages.isEmpty ? nil : d.pages[min(pageIndex, d.pages.count - 1)] }.flatMap { templates.template(id: $0) }
    }
    private var template: ImageTemplate? { draft ?? workingTemplate }
    private var active: Bool { (design?.version ?? 0) > 0 }
    private var backgroundHex: String { WishLookStore.backgroundHex(appID) }

    private let steps = [("Background", "Get your backgrounds"), ("Design", "Place your layers"), ("Name the app", "Save your shortcut"), ("Preview", "Make a card")]

    private var startStep: some View {
        PromptStep(model: model, heading: headingBinding, lookFiles: $lookFiles, note: $note, showPrompt: $showPrompt,
            onPick: { file, _ in pickLook(file) }, onDesign: { designWithKeyDo() }, onNext: { go(1) }, onSkip: { go(1) }, onBlank: { useBlank() }, blank: startedBlank, hasDocument: isDocument, onDocument: { useDocument($0) }, onImageMode: { leaveDocument() }, busy: drawing, onLibrary: { showLibrary = true }, onPaste: { pastePicture() },
            filterName: WishFilterStore.selection(appID)?.filter.name ?? "", filterRange: WishFilterStore.selection(appID)?.filter.range ?? 0...1,
            filterAmount: WishFilterStore.selection(appID)?.amount ?? 0, onFilter: { setFilter($0) }, onAmount: { setFilterAmount($0) },
            onImport: { importPNGs() }, onGreeting: { applyGreeting() }, onCrop: { cropSelected() }, preview: preview, onRename: { askRenameLook($0) })
    }

    var body: some View {
        VStack(spacing: 0) {
            topTabs
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Group {
                            switch step {
                            case 0: startStep
                            case 1: designStep
                            case 2: activateStep
                            default: useStep
                            }
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                        if !note.isEmpty { Text(note).font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted).padding(.top, 8) }
                        Text("Press Fn to show or hide the voice bar. " + voiceHint).font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted).padding(.top, 4)
                    }
                    .padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 8)
                    .frame(maxWidth: 1400, maxHeight: .infinity, alignment: .topLeading)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background(WishSimpleTheme.paper)
        .foregroundStyle(WishSimpleTheme.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onAppear {
            model.simpleVoice = { text in handleVoice(text) }
            guard !started else { return }
            started = true
            lookFiles = WishLookStore.files(appID)
            previewLook = WishLookStore.selectedFile(appID) ?? lookFiles.first
            draft = workingTemplate
            shortcut = design?.command ?? WishAppLink.currentWord(model.app.name)
            phrases = UserDefaults.standard.string(forKey: "wishPhrases." + appID) ?? BuilderPhrases.suggested(for: model.app.name).joined(separator: "\n")
            if designID != nil && !lookFiles.isEmpty { step = 1 }
            // Pictures sent here from other apps become templates of this app's design.
            if designID != nil, lookFiles.count - 1 > (design?.variants?.count ?? 0) { syncTemplates(); republishIfActive() }
            // A new app starts with the Blank template selected, so the live preview shows at once and every change is seen as it happens.
            if designID == nil {
                if lookFiles.isEmpty { addDefaultLooks() }
                else if let first = lookFiles.first { pickLook(previewLook ?? first) }
            }
            refreshPreview()
        }
        .onDisappear { model.simpleVoice = nil; republishIfActive() }
        .alert("Rename template", isPresented: Binding(get: { renameFile != nil }, set: { if !$0 { renameFile = nil } })) {
            TextField("Name", text: $renameDraft)
            Button("Rename") { if let file = renameFile { WishLookNames.set(renameDraft, for: file); model.objectWillChange.send() }; renameFile = nil }
            Button("Cancel", role: .cancel) { renameFile = nil }
        } message: { Text("Pick templates by this name, by hand or by voice.") }
        .sheet(isPresented: $showPrompt) { Group { WishPromptSheet(prompt: chatGPTPrompt) }.background(WZ.bg) }
        .sheet(isPresented: Binding(get: { fitFile != nil }, set: { if !$0 { fitFile = nil } })) { Group {
            if let file = fitFile, let image = WishLookStore.image(file) {
                WishBackgroundFitSheet(image: image) { cropped, replace in useCropped(cropped, replacing: replace ? file : nil) }
            }
        } }
        .sheet(isPresented: $showLibrary) { Group { WishLibrarySheet(appID: appID) { images in useFromLibrary(images) } } }
        .onChange(of: model.appID) { _, _ in
            started = false
            step = 0
            draft = nil
        }
    }

    private var headingBinding: Binding<String> {
        Binding(get: { heading }, set: { UserDefaults.standard.set($0, forKey: "wishHeading." + appID); applyGreeting() })
    }

    private var chatGPTPrompt: String {
        let brief = UserDefaults.standard.string(forKey: "wishBrief." + appID) ?? "Elegant artwork with celebratory details around the edges. Leave the centre clear for the recipient's name."
        return "Create 4 different \(heading) artwork PNGs for a \(WishStyleStore.style(appID).noun) (square, 2160 \u{00D7} 2160, unless I ask for another shape). Use real alpha transparency throughout the background, with no solid fill or painted checkerboard. Keep the centre and sign-off areas clear so I can place text and a name in KeyDo. Include decorative artwork only: no words and no letters. Creative direction: \(brief)"
    }

    // MARK: Rail

    /// The top bar: WishStudio, the app's name, the four steps joined by a line, then Back, Publish and Continue.
    private var topTabs: some View {
        HStack(spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "gift").font(.system(size: 18, weight: .medium)).foregroundStyle(Butter.coral)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Butter.coral.opacity(0.12)))
                Text("WishStudio").font(ZervaFonts.text(22, .bold)).foregroundStyle(WZ.text)
            }
            Rectangle().fill(WZ.line.opacity(0.6)).frame(width: 1, height: 28)
            Button { model.askRename(model.app) } label: {
                HStack(spacing: 8) {
                    Text(model.app.name).font(ZervaFonts.text(15, .medium)).foregroundStyle(WZ.text).lineLimit(1)
                    Image(systemName: "pencil").font(.system(size: 12, weight: .medium)).foregroundStyle(WZ.text)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(WZ.panel))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WZ.line.opacity(0.6), lineWidth: 1))
            }
            .buttonStyle(.kdPress).help("Rename this app")
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(WishSimpleTheme.green)
                Text("Saved").foregroundStyle(WZ.muted)
            }
            .font(ZervaFonts.text(12.5, .medium)).help("Every change is saved as you make it.")
            Spacer(minLength: 8)
            stepper
            Spacer(minLength: 8)
            if step > 0 {
                Button { go(step - 1) } label: { Image(systemName: "chevron.left") }.buttonStyle(SimpleQuietButton()).help("Back")
            }
            Button { publishApp() } label: { Label(active ? "Publish update" : "Publish", systemImage: "paperplane") }
                .buttonStyle(SimpleQuietButton())
                .help("Saves the app and makes it ready to use with its command word. Publishing to a marketplace is not available yet.")
            if step < 3 {
                Button { go(step + 1) } label: { Text("Continue \u{2192}") }.buttonStyle(SimplePrimaryButton())
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 12)
        .background(WishSimpleTheme.paper)
        .overlay(alignment: .bottom) { Divider().overlay(WishSimpleTheme.line) }
    }

    private var stepper: some View {
        HStack(spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, item in
                let done = index == 0 ? designID != nil : index == 1 ? !(template?.slots.isEmpty ?? true) : index == 2 ? active : false
                if index > 0 { Rectangle().fill(WZ.line.opacity(0.8)).frame(width: 30, height: 1) }
                Button { go(index) } label: {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle().fill(step == index ? Butter.coral : (done ? WishSimpleTheme.green.opacity(0.18) : Color.clear))
                            Circle().strokeBorder(step == index ? Color.clear : WZ.line, lineWidth: 1)
                            if done && step != index {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(WishSimpleTheme.green)
                            } else {
                                Text("\(index + 1)").font(ZervaFonts.text(12, .semibold)).foregroundStyle(step == index ? WZ.ink : WZ.text)
                            }
                        }
                        .frame(width: 28, height: 28)
                        Text(item.0).font(ZervaFonts.text(14, step == index ? .bold : .medium)).foregroundStyle(step == index ? WZ.accent : WZ.text).lineLimit(1)
                    }
                    .padding(.leading, 5).padding(.trailing, 14).padding(.vertical, 4)
                    .background(Capsule().fill(step == index ? Butter.coral.opacity(0.13) : Color.clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.kdPress)
                .help(item.1)
            }
        }
    }

    /// Publish: make the app live (the same as Activate), from any tab.
    private func publishApp() {
        if designID == nil {
            if lookFiles.isEmpty { addDefaultLooks() }
            if designID == nil { note = "Choose a background first."; step = 0; return }
        }
        go(2); activate()
    }

    private var voiceHint: String {
        switch step {
        case 0: return "Say: design with KeyDo, send to ChatGPT, import, next."
        case 1: return "Say: add variable, make it fixed, required, bigger, background pink, move up, next."
        case 2: return "Say: shortcut bday, add voice command make a birthday card, activate the app."
        default: return "Say: name Emma, template 3, download."
        }
    }

    private func go(_ index: Int) {
        if index >= 1 && designID == nil && !(index == 3 && model.app.builtIn) {
            if lookFiles.isEmpty { addDefaultLooks() }
            if !lookFiles.isEmpty { createDesign() }
            if designID == nil {
                note = "Could not start the design. Try step 1 again."
                step = 0
                return
            }
        }
        note = ""
        if index >= 2 { syncTemplates(); republishIfActive() }
        if index >= 3, designID != nil, UserDefaults.standard.integer(forKey: "wishDefaultTemplate." + appID) > 0 { selectTemplate(defaultTemplate) }
        step = index
        if index >= 1 { draft = workingTemplate; refreshPreview() }
    }

    private func stepPill(_ number: Int) -> some View {
        Text("Step \(number) of 4").font(ZervaFonts.text(11.5, .medium)).foregroundStyle(WishSimpleTheme.muted)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(WishSimpleTheme.white))
            .overlay(Capsule().strokeBorder(WishSimpleTheme.line, lineWidth: 0.5))
    }

    private func header(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(ZervaFonts.text(26, .bold)).foregroundStyle(WZ.text)
            Text("Wish Studio / \(model.app.name)").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted)
            Button { model.askRename(model.app) } label: { Image(systemName: "pencil").font(ZervaFonts.text(11, .semibold)) }
                .buttonStyle(.kdPress).foregroundStyle(WishSimpleTheme.accent).help("Rename this app")
            if let word = WishAppLink.commandWord(for: model.app) { Text("\\" + word + "-").font(.system(size: 12, design: .monospaced)).foregroundStyle(WishSimpleTheme.accent) }
            Text(detail).font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted).lineLimit(1).help(detail)
            Spacer()
        }
        .padding(.bottom, 12)
    }

    // MARK: Templates (looks), numbered 1, 2, 3 ...

    /// The button: lets the screen show "Drawing..." first, so the window never looks frozen while the backgrounds are painted.
    private func designWithKeyDo() {
        guard !drawing else { return }
        drawing = true
        note = "Drawing \(WishPaperLooks.count) backgrounds\u{2026}"
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 120_000_000)
            generate()
            drawing = false
        }
    }

    /// A plain card with no artwork, so the design can start at once. Colour and layers are chosen in the next step.
    private func useBlank() {
        guard !drawing else { return }
        if designID == nil { UserDefaults.standard.set(true, forKey: "wishBlank." + appID) }
        guard addBlankLook() else { note = "Could not make a blank template."; return }
        note = "Blank card added. Add lines below, or press Continue to place things on the canvas."
    }

    /// Every new app starts with the whole set of KeyDo's own paper-cut backgrounds, not one blank card. The colour around the
    /// artwork is the base colour and can be changed at any time.
    private func addDefaultLooks() {
        UserDefaults.standard.set(false, forKey: "wishBlank." + appID)
        if UserDefaults.standard.string(forKey: "wishBackground." + appID) == nil { WishLookStore.setBackgroundHex(WishPaperLooks.defaultBase, appID: appID) }
        var first: String?
        for (index, image) in WishPaperLooks.makeAll().enumerated() {
            guard let file = WishLookStore.add(image, appID: appID) else { continue }
            let spec = WishPaperLooks.specs[index]
            WishLookNames.set(spec.name, for: file)
            if spec.panel { WishLookPanel.mark(file) }
            if first == nil { first = file }
        }
        guard first != nil else { _ = addBlankLook(); return }
        lookFiles = WishLookStore.files(appID)
        afterLooksChanged(select: first)
    }

    /// Adds a plain background to the templates and selects it.
    private func addBlankLook() -> Bool {
        guard let image = WishLookMaker.blank(hex: backgroundHex), let file = WishLookStore.add(image, appID: appID) else { return false }
        if WishLookStore.files(appID).count == 1 || lookFiles.isEmpty { WishLookNames.set("Blank", for: file) }
        lookFiles = WishLookStore.files(appID)
        afterLooksChanged(select: file)
        return true
    }

    /// True while the app was started from the Blank template and has no layers of its own yet.
    private var startedBlank: Bool { UserDefaults.standard.bool(forKey: "wishBlank." + appID) }

    private func generate() {
        UserDefaults.standard.set(false, forKey: "wishBlank." + appID)
        let made = WishPaperLooks.makeAll()
        guard !made.isEmpty else { note = "Could not draw the backgrounds."; return }
        var first: String?
        for (index, image) in made.enumerated() {
            guard let file = WishLookStore.add(image, appID: appID) else { continue }
            WishLookNames.set(WishPaperLooks.specs[index].name, for: file)
            if WishPaperLooks.specs[index].panel { WishLookPanel.mark(file) }
            if first == nil { first = file }
        }
        lookFiles = WishLookStore.files(appID)
        afterLooksChanged(select: first)
        note = "KeyDo drew \(made.count) backgrounds. Pick one, then change the base colour if you like."
    }

    private func useFromLibrary(_ images: [NSImage]) {
        var last: String?
        for image in images { if let file = WishLookStore.add(image, appID: appID) { last = file } }
        lookFiles = WishLookStore.files(appID)
        afterLooksChanged(select: last)
        note = images.isEmpty ? "" : "Added \(images.count) from the library. They are templates \(max(1, lookFiles.count - images.count + 1)) to \(lookFiles.count)."
    }

    /// The picture on the clipboard becomes one of this app's artwork options.
    private func pastePicture() {
        guard let image = PhotoCanvas.pasted() else { note = "There is no picture on the clipboard. Copy one first."; return }
        useFromLibrary([image])
        note = "Pasted picture added as a template."
    }

    private func setFilter(_ id: String?) {
        WishFilterStore.set(id, appID: appID)
        refilter()
    }

    private func setFilterAmount(_ value: Double) {
        WishFilterStore.setAmount(value, appID: appID)
        refilter()
    }

    /// Redraws every template with the chosen filter, so the preview and the published app change at once.
    private func refilter() {
        afterLooksChanged(select: nil)
        refreshPreview()
        note = WishFilterStore.selection(appID).map { "Filter: \($0.filter.name). The templates were redrawn." } ?? "Filter removed. The templates were redrawn."
    }

    private func importPNGs() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.message = "Choose backgrounds. Each keeps its own size and shape; PNGs can be transparent."
        guard panel.runModal() == .OK else { return }
        var last: String?
        for url in panel.urls { if let image = NSImage(contentsOf: url), let file = WishLookStore.add(image, appID: appID) { last = file } }
        lookFiles = WishLookStore.files(appID)
        afterLooksChanged(select: last)
    }

    private func cropSelected() {
        guard let file = previewLook ?? WishLookStore.selectedFile(appID) ?? lookFiles.first, WishLookStore.image(file) != nil else { note = "Add a background first."; return }
        fitFile = file
    }

    private func useCropped(_ image: NSImage, replacing file: String?) {
        if let file, WishLookStore.replace(file, with: image) {
            afterLooksChanged(select: file)
            note = "Background cropped. It now keeps its new size."
        } else if let added = WishLookStore.add(image, appID: appID) {
            lookFiles = WishLookStore.files(appID)
            afterLooksChanged(select: added)
            note = "Added the cropped picture as a new background."
        }
    }

    private func afterLooksChanged(select file: String?) {
        if designID == nil { createDesign() } else { syncTemplates() }
        if let file { pickLook(file) }
        republishIfActive()
        model.objectWillChange.send()
    }

    /// Once an app is activated the backslash popup uses a published copy of its templates. When templates or layers change
    /// afterwards, publish again so the popup, the numbers and the cards it makes always match what you see here.
    private func republishIfActive() {
        guard let id = designID, active else { return }
        if let page = draft { TemplateStore.shared.save(page) }
        syncTemplates()
        WishDesignSync.sync(model)
        guard designs.design(id: id) != nil else { return }
        _ = designs.release(id)
        if let released = designs.design(id: id) { _ = DesignCommands.register(released) }
    }

    private func pickLook(_ file: String) {
        WishLookStore.select(file, appID: appID)
        previewLook = file
        if designID == nil { createDesign() }
        if var page = draft ?? workingTemplate {
            adjustInk(&page, hex: WishLookPanel.has(file) ? "#FFFFFF" : backgroundHex)
            draft = page
            TemplateStore.shared.save(page)
        }
        refreshPreview()
    }

    private func createDesign() {
        guard let firstFile = lookFiles.first, let image = WishLookStore.image(firstFile) else { return }
        guard let made = AppDesignStore.shared.newFromPicture(image, name: model.app.name) else { note = "Could not start the design."; return }
        TemplateStore.setWishTemplate("design:" + made.id, appID: appID)
        guard var page = TemplateLinks.pages(for: "design:" + made.id).first else { return }
        seedLayers(into: &page)
        TemplateStore.shared.save(page)
        draft = page
        syncTemplates()
        model.objectWillChange.send()
    }

    /// Every look is a template of the app: template 1 is the first look, template 2 the second, and so on. They share the layers.
    private func syncTemplates() {
        guard !isDocument, let id = designID, var current = designs.design(id: id), let mainID = current.pages.first, var main = templates.template(id: mainID) else { return }
        if let page = draft, page.id == mainID { main = page }
        var variants = current.variants ?? []
        for (offset, file) in lookFiles.enumerated() {
            guard let original = WishLookStore.image(file) else { continue }
            let art = WishFilterStore.apply(original, appID: appID)
            let fitted = TemplateImages.limited(art, maxSide: 8192)
            let size = TemplateImages.pixelSize(fitted)
            let base = TemplateBackground.composite(fitted, hex: backgroundHex) ?? fitted
            let layers = main.slots
            func fill(_ page: inout ImageTemplate) {
                page.slots = layers
                page.pixelWidth = Int(size.width)
                page.pixelHeight = Int(size.height)
                TemplateStore.shared.save(page)
                TemplateStore.shared.setOriginal(fitted, for: page)
                TemplateStore.shared.setPicture(base, for: page)
            }
            if offset == 0 {
                fill(&main)
            } else if offset - 1 < variants.count, let variantPage = variants[offset - 1].pages.first, var page = templates.template(id: variantPage) {
                fill(&page)
            } else if var copy = TemplateStore.shared.duplicate(mainID) {
                copy.designID = current.id
                copy.name = "\(current.name) temp\(offset + 1) page 1"
                fill(&copy)
                var variant = DesignVariant(name: "temp\(offset + 1)")
                variant.pages = [copy.id]
                variants.append(variant)
            }
        }
        current.variants = variants
        designs.save(current)
        draft = main
    }

    /// The heading, a name to fill in and the sign-off, like the sample wish.
    private func seedLayers(into page: inout ImageTemplate) {
        func slot(_ key: String, _ content: String?, _ sample: String, _ y: Double, _ size: Double, h: Double) -> TemplateSlot {
            var s = TemplateSlot(key: key, kind: .text)
            s.content = content; s.sample = sample
            s.cx = 0.5; s.cy = y; s.w = 0.8; s.h = h; s.fontSize = size
            s.fontName = "Georgia"; s.colorHex = "#26221F"
            return s
        }
        if startedBlank { page.slots = []; addExtraLines(into: &page); return }
        let sender = UserDefaults.standard.string(forKey: "wishSender." + appID) ?? "From Jay Jain & Family"
        let example = UserDefaults.standard.string(forKey: "wishExample." + appID) ?? "Emma"
        page.slots = [
            slot("heading", heading, heading, 0.26, 0.085, h: 0.12),
            slot("name", "{{name}}", example, 0.5, 0.12, h: 0.16),
            slot("sign-off", sender, sender, 0.87, 0.045, h: 0.08)
        ]
        page.slots[1].bold = true
        if !WishStyleStore.showSign(appID) { page.slots[2].content = ""; page.slots[2].sample = "" }
        var app = model.app
        if app.field("name") == nil {
            var field = WishField(key: "name", label: WishStyleStore.valueLabel(appID), type: .text)
            field.placeholder = example
            app.fields.append(field)
            model.store.updateApp(app)
        }
        addExtraLines(into: &page)
    }

    /// The extra lines from step 1: each one is a text layer. Typed-each-time lines also become fields of the app.
    private func addExtraLines(into page: inout ImageTemplate) {
        let extras = WishStyleStore.extras(appID)
        var app = model.app
        var appChanged = false
        for (offset, extra) in extras.enumerated() where !extra.label.trimmingCharacters(in: .whitespaces).isEmpty {
            let content = extra.fixed ? extra.value : "{{" + extra.key + "}}"
            if let at = page.slots.firstIndex(where: { $0.key == extra.key }) {
                page.slots[at].content = content; page.slots[at].sample = extra.value
            } else {
                var s = TemplateSlot(key: extra.key, kind: .text)
                s.content = content; s.sample = extra.value
                s.cx = 0.5; s.cy = min(0.72 + 0.06 * Double(offset), 0.82); s.w = 0.8; s.h = 0.06; s.fontSize = 0.035
                s.fontName = "Georgia"; s.colorHex = "#26221F"
                page.slots.append(s)
            }
            if !extra.fixed {
                if let at = app.fields.firstIndex(where: { $0.key == extra.key }) { app.fields[at].label = extra.label; app.fields[at].placeholder = extra.value; appChanged = true }
                else {
                    var field = WishField(key: extra.key, label: extra.label, type: .text)
                    field.placeholder = extra.value
                    app.fields.append(field); appChanged = true
                }
            }
        }
        // Lines that were removed in step 1 leave the design too.
        let keep = Set(["heading", "name", "sign-off"] + extras.map { $0.key })
        page.slots.removeAll { $0.kind == .text && !keep.contains($0.key) && wishWasExtraLine($0.key) }
        if appChanged { model.store.updateApp(app) }
    }

    private func wishWasExtraLine(_ key: String) -> Bool { UserDefaults.standard.stringArray(forKey: "wishExtraKeys." + appID)?.contains(key) ?? false }

    /// Step 1 words reach the design at once: the heading and sign-off are saved as fixed text, the name only as the example.
    private func applyGreeting() {
        model.objectWillChange.send()
        guard var page = draft ?? workingTemplate else { return }
        if startedBlank {
            addExtraLines(into: &page)
            UserDefaults.standard.set(WishStyleStore.extras(appID).map { $0.key }, forKey: "wishExtraKeys." + appID)
            draft = page; TemplateStore.shared.save(page); refreshPreview()
            return
        }
        let sender = UserDefaults.standard.string(forKey: "wishSender." + appID) ?? "From Jay Jain & Family"
        let example = UserDefaults.standard.string(forKey: "wishExample." + appID) ?? "Emma"
        var changed = false
        for index in page.slots.indices {
            switch page.slots[index].key {
            case "heading": page.slots[index].content = heading; page.slots[index].sample = heading; changed = true
            case "sign-off":
                let line = WishStyleStore.showSign(appID) ? sender : ""
                page.slots[index].content = line; page.slots[index].sample = line; changed = true
            case "name":
                page.slots[index].sample = example
                var app = model.app
                if let at = app.fields.firstIndex(where: { $0.key == "name" }) { app.fields[at].placeholder = example; app.fields[at].label = WishStyleStore.valueLabel(appID); model.store.updateApp(app) }
                changed = true
            default: break
            }
        }
        addExtraLines(into: &page)
        UserDefaults.standard.set(WishStyleStore.extras(appID).map { $0.key }, forKey: "wishExtraKeys." + appID)
        changed = true
        if changed { draft = page; TemplateStore.shared.save(page); refreshPreview() }
    }

    private func adjustInk(_ page: inout ImageTemplate, hex: String) {
        let dark = (NSColor(templateHex: hex).usingColorSpace(.deviceRGB)).map { 0.299 * $0.redComponent + 0.587 * $0.greenComponent + 0.114 * $0.blueComponent < 0.45 } ?? false
        for index in page.slots.indices where page.slots[index].kind == .text {
            let level = NSColor(templateHex: page.slots[index].colorHex).usingColorSpace(.deviceRGB).map { 0.299 * $0.redComponent + 0.587 * $0.greenComponent + 0.114 * $0.blueComponent } ?? 0.5
            if dark && level < 0.45 { page.slots[index].colorHex = "#FFFFFF" }
            if !dark && level > 0.75 { page.slots[index].colorHex = "#26221F" }
        }
    }

    /// Looks with a light writing panel keep dark text whatever the base colour is.
    private var panelLookShowing: Bool { (previewLook ?? lookFiles.first).map { WishLookPanel.has($0) } ?? false }

    private func setBackground(_ hex: String) {
        WishLookStore.setBackgroundHex(hex, appID: appID)
        guard var page = draft ?? workingTemplate else { return }
        adjustInk(&page, hex: panelLookShowing ? "#FFFFFF" : hex)
        draft = page
        TemplateStore.shared.save(page)
        refreshPreview()
    }

    /// The page as the picture on screen needs it: the layers are shared by every template, but each background has its own
    /// size and shape, so the canvas and preview take the pixel size of the background being shown instead of stretching
    /// it to template 1's size.
    private var canvasTemplate: ImageTemplate? {
        guard var page = template else { return nil }
        if !isDocument, let file = previewLook ?? lookFiles.first, let art = WishLookStore.image(file) {
            let size = TemplateImages.pixelSize(art)
            if size.width > 0, size.height > 0 { page.pixelWidth = Int(size.width); page.pixelHeight = Int(size.height) }
        }
        return page
    }

    /// True while the app is a letter or agreement made from text (white pages), not a picture background.
    private var isDocument: Bool { UserDefaults.standard.bool(forKey: "wishDoc." + appID) }

    private func useDocument(_ text: String) {
        let paragraphs = WishLetterKinds.paragraphs(of: text)
        guard !paragraphs.isEmpty else { note = "Write or paste the text first."; return }
        guard var made = designs.newFromDocument(name: model.app.name, paragraphs: paragraphs, styles: WishDocStyles.take(appID)) else { note = "Could not lay out the document."; return }
        for name in WishLetterKinds.variables(in: text) where made.variables[name] == nil { made.variables[name] = "" }
        designs.save(made)
        TemplateStore.setWishTemplate("design:" + made.id, appID: appID)
        UserDefaults.standard.set(true, forKey: "wishDoc." + appID)
        UserDefaults.standard.set(false, forKey: "wishBlank." + appID)
        draft = nil
        WishDesignSync.sync(model)
        republishIfActive()
        refreshPreview()
        model.objectWillChange.send()
        note = "Your document is ready (\(made.pages.count) page\(made.pages.count == 1 ? "" : "s")). Continue to move or change anything."
    }

    /// Going back to a picture background after a document: the app starts a fresh picture design on the next pick.
    private func leaveDocument() {
        guard isDocument else { return }
        UserDefaults.standard.set(false, forKey: "wishDoc." + appID)
        TemplateStore.setWishTemplate("", appID: appID)
        draft = nil; preview = nil
        refreshPreview()
        model.objectWillChange.send()
    }

    func refreshPreview() {
        guard let page = canvasTemplate else { preview = nil; return }
        var base: NSImage?
        if !isDocument, let file = previewLook ?? lookFiles.first, let art = WishLookStore.image(file) {
            base = TemplateBackground.composite(TemplateImages.limited(art, maxSide: 2000), hex: backgroundHex)
        }
        guard let image = base ?? TemplateStore.shared.basePicture(for: page) else { preview = nil; return }
        preview = TemplateRenderer.render(page, base: image, texts: nil, images: [:], useSamples: true, maxSide: isDocument ? 2000 : 1000)
    }

    private func undoDesign() {
        guard let before = undoStack.popLast() else { note = "Nothing to undo."; return }
        if let now = draft ?? workingTemplate { redoStack.append(now) }
        commit(before, record: false); selectedSlot = nil; note = "Undone."
    }

    private func redoDesign() {
        guard let after = redoStack.popLast() else { note = "Nothing to redo."; return }
        if let now = draft ?? workingTemplate { undoStack.append(now) }
        commit(after, record: false); selectedSlot = nil; note = "Redone."
    }

    private func commit(_ page: ImageTemplate, record: Bool = true) {
        if record, let before = draft ?? workingTemplate {
            undoStack.append(before); if undoStack.count > 30 { undoStack.removeFirst() }
            redoStack.removeAll()
        }
        draft = page
        TemplateStore.shared.save(page)
        refreshPreview()
        WishDesignSync.sync(model)
        model.objectWillChange.send()
    }

    // MARK: Step 2: design

    // MARK: Design step: Add to card and Layers on the left, the card in the middle, Style and Content on the right

    private var designStep: some View {
        HStack(alignment: .top, spacing: 16) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) { addCard; layersPanel }.padding(.bottom, 24)
            }
            .frame(width: 300)
            canvasColumn
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    inspectorPanel
                    backgroundPanel
                    if !isDocument { templatesPanel }
                }
                .padding(.bottom, 24)
            }
            .frame(width: 310)
        }
        .padding(.top, 4)
    }

    private func panelCard<Content: View>(_ title: String, symbol: String? = nil, trailing: String = "", @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(WZ.text) }
                Text(title).font(ZervaFonts.text(18, .bold)).foregroundStyle(WZ.text)
                Spacer()
                if !trailing.isEmpty { Text(trailing).font(ZervaFonts.text(11.5)).foregroundStyle(WZ.muted) }
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WZ.panel))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(WZ.line.opacity(0.55), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.04), radius: 8, y: 2)
    }

    private func addTile(_ title: String, _ symbol: String, _ tint: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 24, weight: .regular)).foregroundStyle(tint)
            Text(title).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(WZ.text)
        }
        .frame(maxWidth: .infinity).frame(height: 78)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WZ.bg.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(WZ.line.opacity(0.5), lineWidth: 1))
        .contentShape(Rectangle())
    }

    private var addCard: some View {
        let purple = Color(wishHex: "#8B6FD6")
        let hasText = template?.slots.contains { $0.kind == .text } ?? false
        return panelCard("Add to card") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                Button { addLayer("text") } label: { addTile("Text", "textformat", Butter.coral) }.buttonStyle(.kdPress).help("Words that stay the same")
                Button { addLayer("image") } label: { addTile("Image", "photo", purple) }.buttonStyle(.kdPress).help("A picture you place")
                Button { addLayer("logo") } label: { addTile("Logo", "leaf", WishSimpleTheme.green) }.buttonStyle(.kdPress).help("Your logo")
                Button { addLayer("variable") } label: { addTile("Variable", "curlybraces", Butter.coral) }.buttonStyle(.kdPress).help("Typed in each time")
                Button { addLayer("collection") } label: { addTile("Choice", "square.stack.3d.up", purple) }.buttonStyle(.kdPress).help("Pick from a list")
                LiveDataButton(onPick: { addLayer("function", pick: $0) }) { addTile("Live data", "function", WishSimpleTheme.green) }.help("Date, time, weather")
                WishShortcutsMenu(onPick: { addLayer("shortcuts", sub: $0) }) { addTile("Shortcuts", "text.quote", Butter.coral) }
                    .help("Pick a subcategory. The person types a shortcut from it (SS1, SS2 ...) and its full text fills the box, shrunk to fit.")
                Button { clearAllText() } label: { addTile("Clear text", "text.badge.xmark", WZ.muted) }
                    .buttonStyle(.kdPress).disabled(!hasText).opacity(hasText ? 1 : 0.5).help("Removes every text layer. Undo brings it back")
            }
        }
    }

    private var layersPanel: some View {
        panelCard("Layers", symbol: "square.3.layers.3d", trailing: "\(template?.slots.count ?? 0) placed") {
            VStack(spacing: 4) {
                if (template?.slots ?? []).isEmpty {
                    Text("Nothing is placed yet. Use Add to card.").font(ZervaFonts.text(12)).foregroundStyle(WZ.muted)
                }
                ForEach(template?.slots ?? []) { slot in layerLine(slot) }
            }
        }
    }

    private func layerLine(_ slot: TemplateSlot) -> some View {
        let kind = WishLayerKind.of(slot, app: model.app)
        let dynamic = kind.isDynamic(slot)
        let chosen = slot.id == selectedSlot
        return Button { selectedSlot = slot.id; inspectorTab = 0 } label: {
            HStack(spacing: 10) {
                Image(systemName: kind.symbol).font(.system(size: 14, weight: .medium)).frame(width: 20)
                    .foregroundStyle(dynamic ? (kind.tint ?? WZ.accent) : WZ.text)
                Text(slot.key).font(ZervaFonts.text(13.5, chosen ? .semibold : .regular)).foregroundStyle(WZ.text).lineLimit(1)
                Spacer()
                Text(dynamic ? kind.kindName : "Fixed").font(ZervaFonts.text(10.5, .semibold)).foregroundStyle(dynamic ? (kind.tint ?? WZ.accent) : WZ.muted)
            }
            .padding(.horizontal, 10).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(chosen ? Butter.coral.opacity(0.15) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
    }

    // The middle: a floating toolbar, the card on a dotted floor, and the "Ask KeyDo" bar.
    private var canvasColumn: some View {
        VStack(spacing: 10) {
            canvasToolbar
            WishCanvas(template: canvasTemplate, preview: preview, selected: $selectedSlot,
                       onMove: { id, x, y in moveSlot(id, x, y) }, onEnd: { if let page = draft { commit(page) } },
                       onResize: { id, x, y, w, h in resizeSlot(id, x, y, w, h) },
                       tintFor: { slot in
                           let kind = WishLayerKind.of(slot, app: model.app)
                           guard kind.isDynamic(slot), let tint = kind.tint else { return nil }
                           return (tint, kind.symbol, kind.kindName)
                       },
                       externalZoom: $zoomLevel, showsZoomBar: false)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(WZ.line.opacity(0.4), lineWidth: 1))
            if isDocument, let pages = design?.pages, !pages.isEmpty { pager(count: pages.count) }
            askBar
        }
        .frame(minWidth: 460)
    }

    private var selectedTextSlot: TemplateSlot? {
        (draft ?? workingTemplate)?.slots.first { $0.id == selectedSlot && $0.kind == .text }
    }

    private func setAlign(_ side: String) {
        guard var page = draft ?? workingTemplate, let id = selectedSlot, let i = page.slots.firstIndex(where: { $0.id == id }), page.slots[i].kind == .text else { return }
        page.slots[i].align = side
        commit(page)
    }

    private func toolIcon(_ symbol: String, _ tip: String, on: Bool = false, enabled: Bool = true, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(WZ.text)
                .frame(width: 34, height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? Butter.coral.opacity(0.18) : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).disabled(!enabled).opacity(enabled ? 1 : 0.4).help(tip)
    }

    private var zoomLabel: String { zoomLevel <= 0 ? "Fit" : "\(Int((zoomLevel * 100).rounded()))%" }

    private var canvasToolbar: some View {
        let side = selectedTextSlot?.align
        return HStack(spacing: 4) {
            toolIcon("arrow.uturn.backward", "Undo (say undo)", enabled: !undoStack.isEmpty) { undoDesign() }
            toolIcon("arrow.uturn.forward", "Redo (say redo)", enabled: !redoStack.isEmpty) { redoDesign() }
            Rectangle().fill(WZ.line.opacity(0.6)).frame(width: 1, height: 22).padding(.horizontal, 6)
            toolIcon("text.alignleft", "Align left", on: side == "left", enabled: selectedTextSlot != nil) { setAlign("left") }
            toolIcon("text.aligncenter", "Align centre", on: side == "center", enabled: selectedTextSlot != nil) { setAlign("center") }
            toolIcon("text.alignright", "Align right", on: side == "right", enabled: selectedTextSlot != nil) { setAlign("right") }
            Rectangle().fill(WZ.line.opacity(0.6)).frame(width: 1, height: 22).padding(.horizontal, 6)
            Menu {
                Button("Fit the whole card") { zoomLevel = 0 }
                Divider()
                ForEach([50, 75, 100, 125, 150, 200], id: \.self) { percent in Button("\(percent)%") { zoomLevel = CGFloat(percent) / 100 } }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.magnifyingglass").font(.system(size: 14, weight: .medium))
                    Text(zoomLabel).font(ZervaFonts.text(13.5, .medium))
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(WZ.text).padding(.horizontal, 8).frame(height: 30)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Zoom")
            Rectangle().fill(WZ.line.opacity(0.6)).frame(width: 1, height: 22).padding(.horizontal, 6)
            toolIcon("arrow.up.left.and.arrow.down.right", "Fit the whole card") { zoomLevel = 0 }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Capsule().fill(WZ.panel))
        .overlay(Capsule().strokeBorder(WZ.line.opacity(0.5), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
    }

    private func sendAsk() {
        let text = askText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        askText = ""
        if !handleVoice(text) { note = "I did not catch that. Try: make the name bigger, background pink, add variable." }
    }

    private var askBar: some View {
        let target = selectedSlot.flatMap { id in (draft ?? workingTemplate)?.slots.first(where: { $0.id == id })?.key } ?? "whole card"
        return HStack(spacing: 10) {
            Image(systemName: "mic.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Butter.coral)
                .frame(width: 34, height: 34).background(Circle().fill(Butter.coral.opacity(0.14)))
            TextField("Ask KeyDo to edit this card", text: $askText).textFieldStyle(.plain).font(ZervaFonts.text(14)).foregroundStyle(WZ.text)
                .onSubmit { sendAsk() }
            Text("Changes: \(target)").font(ZervaFonts.text(11.5)).foregroundStyle(WZ.muted).lineLimit(1)
            VoiceDictationButton(onTranscript: { spoken in askText = spoken; sendAsk() })
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Capsule().fill(WZ.panel))
        .overlay(Capsule().strokeBorder(WZ.line.opacity(0.5), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
        .frame(maxWidth: 560)
    }

    // The right side: Style and Content of the chosen layer, the base colour and the templates.
    private func inspectorTabButton(_ title: String, _ index: Int) -> some View {
        Button { inspectorTab = index } label: {
            Text(title).font(ZervaFonts.text(14, .semibold))
                .foregroundStyle(inspectorTab == index ? WZ.accent : WZ.text)
                .frame(maxWidth: .infinity).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(inspectorTab == index ? Butter.coral.opacity(0.16) : Color.clear))
                .contentShape(Rectangle())
        }.buttonStyle(.kdPress)
    }

    private var inspectorPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 2) { inspectorTabButton("Style", 0); inspectorTabButton("Content", 1) }
                .padding(3).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(WZ.panel2))
            if let page = template, let slot = page.slots.first(where: { $0.id == selectedSlot }) {
                let kind = WishLayerKind.of(slot, app: model.app)
                HStack(spacing: 10) {
                    Image(systemName: kind.symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(WZ.text)
                    Text(slot.key).font(ZervaFonts.text(16, .bold)).foregroundStyle(WZ.text).lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(WZ.panel2))
                WishLayerProperties(model: model, slotID: slot.id,
                                    template: Binding(get: { draft ?? workingTemplate ?? page }, set: { commit($0) }),
                                    onRemoved: { selectedSlot = nil }, part: inspectorTab == 0 ? .style : .content)
            } else {
                Text("Choose a layer on the card, or in the Layers list, to change how it looks and what it says.")
                    .font(ZervaFonts.text(12.5)).foregroundStyle(WZ.muted)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WZ.panel))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(WZ.line.opacity(0.55), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.04), radius: 8, y: 2)
    }

    private var backgroundPanel: some View {
        let colours = ["#FFF4DC", "#FFFFFF", "#F6D1D5", "#E6DCF7", "#CFEFD9", "#F2C230", "#8FC8EE", "#EC6AA8", "#F28A2E", "#1B2A5C", "#111111"]
        return panelCard("Background colour", symbol: "paintpalette") {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 30), spacing: 10)], alignment: .leading, spacing: 10) {
                    ForEach(colours, id: \.self) { item in
                        Button { setBackground(item) } label: {
                            Circle().fill(Color(wishHex: item)).frame(width: 28, height: 28)
                                .overlay(Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 1))
                                .padding(3)
                                .overlay(Circle().strokeBorder(item.caseInsensitiveCompare(backgroundHex) == .orderedSame ? Butter.coral : Color.clear, lineWidth: 2))
                        }.buttonStyle(.kdPress).help(item)
                    }
                    ZStack {
                        Circle().strokeBorder(WZ.line, lineWidth: 1).frame(width: 28, height: 28)
                        Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(WZ.text)
                        ColorPicker("", selection: $customBackground, supportsOpacity: false).labelsHidden().opacity(0.02).frame(width: 30, height: 30)
                    }
                    .frame(width: 34, height: 34).help("Choose any colour")
                    .onChange(of: customBackground) { _, picked in
                        customTask?.cancel()
                        customTask = Task {
                            try? await Task.sleep(nanoseconds: 350_000_000)
                            if !Task.isCancelled { setBackground(NSColor(picked).templateHex) }
                        }
                    }
                }
                Text("The colour around the artwork. PNGs with a transparent background take it; a flat picture keeps its own colours.")
                    .font(ZervaFonts.text(11)).foregroundStyle(WZ.muted)
            }
        }
    }

    private var templatesPanel: some View {
        panelCard("Templates", symbol: "square.grid.2x2", trailing: "\(lookFiles.count) available") {
            VStack(alignment: .leading, spacing: 10) {
                LooksStrip(files: lookFiles, selected: previewLook, row: true, tile: 76, onRename: { askRenameLook($0) }) { pickLook($0) }
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(WZ.bg.opacity(0.5)))
                defaultTemplateRow
                DisclosureGroup("More: import and filter") {
                    VStack(alignment: .leading, spacing: 8) {
                        Button { importPNGs() } label: { Label("Import PNGs", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(SimpleQuietButton())
                        filterRow
                        Text("Right-click a template to rename it.").font(ZervaFonts.text(11)).foregroundStyle(WZ.muted)
                    }
                    .padding(.top, 6)
                }
                .font(ZervaFonts.text(12, .semibold))
            }
        }
    }

    /// Page buttons for a document: previous, next, a dot per page, and one to add a page.
    private func pager(count: Int) -> some View {
        let current = min(pageIndex, count - 1)
        return HStack(spacing: 10) {
            pagerIcon("chevron.left", "Previous page", enabled: current > 0) { selectPage(current - 1) }
            ForEach(0..<min(count, 12), id: \.self) { i in
                Button { selectPage(i) } label: {
                    Text("\(i + 1)").font(ZervaFonts.text(11, .bold)).foregroundStyle(i == current ? WZ.ink : WZ.text)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(i == current ? AnyShapeStyle(WZ.gradient) : AnyShapeStyle(WZ.panel2)))
                        .overlay(Circle().stroke(WZ.goldLine, lineWidth: 1))
                }.buttonStyle(.kdPress).help("Page \(i + 1)")
            }
            pagerIcon("chevron.right", "Next page", enabled: current < count - 1) { selectPage(current + 1) }
            Divider().frame(height: 18)
            pagerIcon("plus.rectangle.on.rectangle", "Add a page", enabled: true) { addPageToDocument() }
            Spacer()
            Text("Page \(current + 1) of \(count)").font(ZervaFonts.text(11.5, .medium)).foregroundStyle(WishSimpleTheme.muted)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private func pagerIcon(_ symbol: String, _ name: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(WZ.text).frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 8).fill(WZ.panel2))
        }.buttonStyle(.kdPress).disabled(!enabled).opacity(enabled ? 1 : 0.4).help(name)
    }

    private func selectPage(_ index: Int) {
        pageIndex = max(0, index)
        draft = nil; selectedSlot = nil; undoStack = []; redoStack = []
        refreshPreview()
        model.objectWillChange.send()
    }

    private func addPageToDocument() {
        guard let id = designID, let like = template, designs.addPage(to: id, like: like) != nil else { return }
        selectPage((designs.design(id: id)?.pages.count ?? 1) - 1)
        note = "Added a page."
    }

    /// Removes every text layer so the template is only its background (and any pictures). Undo brings the text back.
    private func clearAllText() {
        guard var page = draft ?? workingTemplate else { return }
        let count = page.slots.filter { $0.kind == .text }.count
        guard count > 0 else { note = "There is no text to clear."; return }
        page.slots.removeAll { $0.kind == .text }
        selectedSlot = nil
        commit(page)
        note = "Cleared \(count) text layer\(count == 1 ? "" : "s"). Say undo to bring them back."
    }

    private func moveSlot(_ id: String, _ x: Double, _ y: Double) {
        guard var page = draft ?? workingTemplate, let index = page.slots.firstIndex(where: { $0.id == id }) else { return }
        page.slots[index].cx = min(0.98, max(0.02, x))
        page.slots[index].cy = min(0.98, max(0.02, y))
        draft = page
    }

    private func resizeSlot(_ id: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
        guard var page = draft ?? workingTemplate, let index = page.slots.firstIndex(where: { $0.id == id }) else { return }
        page.slots[index].cx = min(0.98, max(0.02, x))
        page.slots[index].cy = min(0.98, max(0.02, y))
        page.slots[index].w = min(1, w)
        page.slots[index].h = min(1, h)
        draft = page
    }

    /// The template the Use step opens with. It is offered here and in the Name the App step.
    private var defaultTemplateRow: some View {
        HStack(spacing: 8) {
            Text("Default template").font(ZervaFonts.text(12, .semibold)).fixedSize()
            Picker("", selection: Binding(get: { defaultTemplate }, set: { setDefaultTemplate($0) })) {
                ForEach(Array(lookFiles.enumerated()), id: \.offset) { index, file in Text("\(index + 1) \u{00B7} " + WishLookNames.name(file, index: index)).tag(index + 1) }
            }
            .labelsHidden().frame(maxWidth: .infinity)
        }
    }

    private var templatesCard: some View {
        SimpleCard(title: "Background & templates", trailing: "\(lookFiles.count) available") {
            VStack(alignment: .leading, spacing: 0) {
                LooksStrip(files: lookFiles, selected: previewLook, row: true, tile: 76, onRename: { askRenameLook($0) }) { pickLook($0) }
                defaultTemplateRow.padding(.horizontal, 16).padding(.bottom, 10)
                backgroundBar
            }
        }
    }

    private var backgroundBar: some View {
        let colours = ["#FFFFFF", "#FFF4DC", "#F6D1D5", "#EC6AA8", "#F28A2E", "#F2C230", "#CFEFD9", "#8FC8EE", "#E6DCF7", "#1B2A5C", "#111111"]
        return VStack(alignment: .leading, spacing: 6) {
            Text("Background colour").font(ZervaFonts.text(12, .semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 22), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(colours, id: \.self) { item in
                    Button { setBackground(item) } label: {
                        Circle().fill(Color(wishHex: item)).frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(item == backgroundHex ? WishSimpleTheme.accent : Color.white.opacity(0.3), lineWidth: item == backgroundHex ? 2 : 1))
                    }.buttonStyle(.kdPress)
                }
            }
            DisclosureGroup("More: import and filter") {
                VStack(alignment: .leading, spacing: 8) {
                    Button { importPNGs() } label: { Label("Import PNGs", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(SimpleQuietButton())
                    filterRow
                    Text("PNGs with a transparent background take the colour. Right-click a template to rename it.")
                        .font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted)
                }
                .padding(.top, 6)
            }
            .font(ZervaFonts.text(12, .semibold))
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .overlay(alignment: .top) { Divider().overlay(WishSimpleTheme.line) }
    }

    /// The picture filter lives here, with the design, so its effect is seen on the card at once.
    private var filterRow: some View {
        let selection = WishFilterStore.selection(appID)
        let name = selection?.filter.name ?? ""
        return HStack(spacing: 10) {
            Text("Filter").font(ZervaFonts.text(12, .semibold))
            Menu {
                Button("No filter") { setFilter(nil) }
                Divider()
                ForEach(PrismFilter.all) { item in Button(item.name) { setFilter(item.id) } }
            } label: { Label(name.isEmpty ? "No filter" : name, systemImage: "camera.filters").font(ZervaFonts.text(12, .medium)) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 8).fill(WishSimpleTheme.white))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(WishSimpleTheme.line, lineWidth: 1))
            if selection != nil {
                Text("Strength").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted)
                KDSlider(value: Binding(get: { filterDraft ?? (selection?.amount ?? 0) }, set: { filterDraft = $0 }), in: selection?.filter.range ?? 0...1,
                       onEditingChanged: { editing in if !editing, let value = filterDraft { setFilterAmount(value); filterDraft = nil } })
                    .frame(maxWidth: 120)
            }
            Spacer()
        }
    }

    // MARK: Buttons that stay in view

    /// Back and Continue / Activate, pinned under the page so they are never scrolled out of sight.
    @ViewBuilder private var actionBar: some View {
        if step < 3 {
            HStack(spacing: 10) {
                if step > 0 { Button { go(step - 1) } label: { Text(step == 1 ? "\u{2190} Choose Background" : "\u{2190} Canvas") }.buttonStyle(SimpleQuietButton()) }
                Spacer()
                switch step {
                case 0:
                    Button { go(1) } label: { Text("Continue to canvas \u{2192}") }.buttonStyle(SimplePrimaryButton())
                case 1:
                    Button { go(2) } label: { Text("Continue \u{2192}") }.buttonStyle(SimplePrimaryButton())
                case 2:
                    Button { go(3) } label: { Text("Continue \u{2192}") }.buttonStyle(SimplePrimaryButton())
                default:
                    EmptyView()
                }
            }
            .padding(.leading, 40).padding(.trailing, 120).padding(.vertical, 12)
            .background(WishSimpleTheme.paper.opacity(0.97))
            .overlay(alignment: .top) { Divider().overlay(WishSimpleTheme.line) }
        }
    }

    // Layers

    private var layersCard: some View {
        SimpleCard(title: "Layers", trailing: "\(template?.slots.count ?? 0) placed") {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Add to card").font(ZervaFonts.text(14, .semibold)).foregroundStyle(WZ.text)
                    HStack(spacing: 6) {
                        iconTile("Text", "textformat", "Words that stay the same") { addLayer("text") }
                        iconTile("Image", "photo", "A picture you place") { addLayer("image") }
                        iconTile("Logo", "flag", "Your logo") { addLayer("logo") }
                        Rectangle().fill(WZ.line).frame(width: 1, height: 30)
                        iconTile("Variable", "curlybraces", "Typed in each time") { addLayer("variable") }
                        iconTile("Choice", "list.bullet", "Pick from a list") { addLayer("collection") }
                        LiveDataButton(onPick: { addLayer("function", pick: $0) }) { iconFace("Live data", "function", "Date, time, weather") }
                        WishShortcutsMenu(onPick: { addLayer("shortcuts", sub: $0) }) { iconFace("Shortcuts", "text.quote", "From a subcategory") }
                            .help("Pick a subcategory. The person types a shortcut from it (SS1, SS2 ...) and its full text fills the box, shrunk to fit.")
                        Rectangle().fill(WZ.line).frame(width: 1, height: 30)
                        Button { clearAllText() } label: { iconFace("Clear all text", "text.badge.xmark", "Removes every text layer. Undo brings it back") }
                            .buttonStyle(.kdPress).disabled(!(template?.slots.contains { $0.kind == .text } ?? false))
                    }
                    // The name of the icon the pointer is on, so nothing has to be guessed.
                    Text(hoverTip.isEmpty ? "Point at an icon to see what it adds." : hoverTip)
                        .font(ZervaFonts.text(11.5, .medium)).foregroundStyle(hoverTip.isEmpty ? WishSimpleTheme.muted : WZ.accent)
                        .frame(height: 16, alignment: .leading)
                }
                VStack(spacing: 5) {
                    ForEach(template?.slots ?? []) { slot in layerRow(slot) }
                }
                if let page = template, let slot = page.slots.first(where: { $0.id == selectedSlot }) {
                    Divider().overlay(WishSimpleTheme.line)
                    WishLayerProperties(model: model, slotID: slot.id, template: Binding(get: { draft ?? workingTemplate ?? page }, set: { commit($0) }), onRemoved: { selectedSlot = nil })
                } else { Text("Choose a layer to edit it.").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted) }
            }
            .padding(16)
        }
    }

    /// One icon of the add bar. The name appears under the bar while the pointer is on it, and as a tooltip.
    private func iconFace(_ title: String, _ symbol: String, _ caption: String) -> some View {
        IconFace(title: title, symbol: symbol, caption: caption, tip: $hoverTip)
    }

    private func iconTile(_ title: String, _ symbol: String, _ caption: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { iconFace(title, symbol, caption) }.buttonStyle(.kdPress)
    }

    private func layerRow(_ slot: TemplateSlot) -> some View {
        let kind = WishLayerKind.of(slot, app: model.app)
        let dynamic = kind.isDynamic(slot)
        let must = dynamic && WishLayerOps.isRequired(key: slot.key, model: model)
        return Button { selectedSlot = slot.id } label: {
            HStack(spacing: 8) {
                Image(systemName: kind.symbol).font(ZervaFonts.text(12)).frame(width: 18).foregroundStyle(dynamic ? (kind.tint ?? WZ.accent) : WishSimpleTheme.ink)
                Text(slot.key).font(ZervaFonts.text(12)).lineLimit(1)
                Spacer()
                if must { Text("Required").font(ZervaFonts.text(10, .semibold)).foregroundStyle(WishSimpleTheme.accent) }
                Text(dynamic ? kind.kindName : "Fixed").font(ZervaFonts.text(10, .semibold))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Capsule().fill((dynamic ? (kind.tint ?? WZ.accent) : WishSimpleTheme.green).opacity(0.18)))
                    .foregroundStyle(dynamic ? (kind.tint ?? WZ.accent) : WishSimpleTheme.green)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).fill(slot.id == selectedSlot ? WZ.accent.opacity(0.14) : WishSimpleTheme.white))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(slot.id == selectedSlot ? WZ.accent.opacity(0.5) : WishSimpleTheme.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
    }

    private func addLayer(_ kind: String, pick: DesignFunction? = nil, sub: String = "") {
        guard var page = draft ?? workingTemplate else { note = "Choose a background first."; return }
        var app = model.app
        func unique(_ base: String) -> String {
            var key = base, number = 1
            while page.slots.contains(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame }) || app.field(key) != nil { number += 1; key = base + String(number) }
            return key
        }
        let aspect = Double(page.pixelWidth) / Double(max(1, page.pixelHeight))
        var slot: TemplateSlot
        switch kind {
        case "variable":
            let key = unique("variable")
            slot = TemplateSlot(key: key, kind: .text); slot.content = "{{\(key)}}"; slot.sample = "Type here"
            var field = WishField(key: key, label: WishLayerOps.label(key)); field.placeholder = "Type here"
            app.fields.append(field)
        case "collection":
            let key = unique("choice")
            slot = TemplateSlot(key: key, kind: .text); slot.content = "{{\(key)}}"; slot.sample = "Option A"
            var field = WishField(key: key, label: WishLayerOps.label(key))
            field.choices = ["Option A", "Option B", "Option C"]
            app.fields.append(field)
        case "shortcuts":
            let base = String(TemplateFill.normal(sub).prefix(14))
            let key = unique(base.isEmpty ? "shortcut" : base)
            let first = WishPick.clips(in: sub).first
            slot = TemplateSlot(key: key, kind: MediaFinder.isMediaCollection(sub) ? .image : .text); slot.content = WishShortcutLayer.token(sub, key: key); slot.sample = slot.kind == .image ? "" : (first?.text ?? "Shortcut text")
            var field = WishField(key: key, label: WishLayerOps.label(key)); field.placeholder = first.map { WishShortcutLayer.typedKey($0) } ?? "ss1"
            app.fields.append(field)
        case "function":
            let word = (pick?.title ?? "today").lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "", options: .regularExpression)
            slot = TemplateSlot(key: unique(word.isEmpty ? "today" : String(word.prefix(14))), kind: .text); slot.content = pick?.token ?? "{=Date}"
            let formatter = DateFormatter(); formatter.dateStyle = .medium
            slot.sample = pick == nil || (pick?.token ?? "").contains("TODAY") || pick?.token == "{=Date}" ? formatter.string(from: Date()) : (pick?.title ?? "")
        case "image":
            slot = TemplateSlot(key: unique("photo"), kind: .image); slot.sample = ""
            slot.w = 0.3; slot.h = 0.3 * aspect
        case "logo":
            slot = TemplateSlot(key: unique("logo"), kind: .logo); slot.w = 0.16; slot.h = 0.16 * aspect
        default:
            slot = TemplateSlot(key: unique("text"), kind: .text); slot.content = "Your text"; slot.sample = "Your text"
        }
        if slot.kind == .text {
            slot.fontName = "Georgia"; slot.fontSize = 0.06; slot.w = 0.7; slot.h = 0.09
            slot.colorHex = page.slots.first(where: { $0.kind == .text })?.colorHex ?? "#26221F"
        }
        slot.cx = 0.5; slot.cy = min(0.9, 0.34 + 0.07 * Double(page.slots.count % 6))
        if kind == "shortcuts" && slot.kind == .image { slot.w = 0.4; slot.h = 0.4 * aspect; slot.cy = 0.5 }
        else if kind == "shortcuts" { slot.w = 0.8; slot.h = 0.34; slot.fontSize = 0.045; slot.cy = 0.6 }
        page.slots.append(slot)
        model.store.updateApp(app)
        selectedSlot = slot.id
        commit(page)
    }

    // MARK: Step 3: activate

    private var activateStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                header("Activate your wish app", "Save this design and name the shortcut you will use to open it.")
                Spacer()
            }
            HStack(alignment: .top, spacing: 19) {
                ScrollView {
                    VStack(spacing: 19) {
                        outputCard
                        shortcutCard
                        voiceCard
                    }
                    .padding(.trailing, 8).padding(.bottom, 24)
                }
                .frame(width: 356)
                SimpleCard(title: "Card preview", trailing: "\(max(1, lookFiles.count)) templates") {
                    VStack(spacing: 0) {
                        ZStack {
                            WishSimpleTheme.stage
                            if let preview { Image(nsImage: preview).resizable().scaledToFit().padding(18) }
                        }
                        .frame(minHeight: 120, maxHeight: 360)
                        LooksStrip(files: lookFiles, selected: previewLook, row: true, tile: 84, onRename: { askRenameLook($0) }) { pickLook($0) }
                        HStack { Text(active ? "Active \u{00B7} version \(design?.version ?? 0)" : "Not active yet").font(ZervaFonts.text(11)).foregroundStyle(active ? WishSimpleTheme.green : WishSimpleTheme.muted); Spacer() }
                            .padding(.horizontal, 16).padding(.bottom, 10)
                    }
                }
            }
        }
    }

    // MARK: Output file

    /// The file a card is delivered as. Image (PNG) unless the person picks another.
    private var outputFormat: DesignFormat { DesignFormat.from(design?.outputFormat) ?? .png }

    private func setOutputFormat(_ format: DesignFormat) {
        guard var current = design else { return }
        current.outputFormat = format.rawValue
        current.formatPinned = true
        designs.save(current)
        note = "Cards are delivered as \(format.title)."
        model.objectWillChange.send()
    }

    private var outputCard: some View {
        SimpleCard(title: "Output file") {
            VStack(alignment: .leading, spacing: 10) {
                Text("What a finished card is saved as.").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted)
                Picker("Output", selection: Binding(get: { outputFormat }, set: { setOutputFormat($0) })) {
                    ForEach(DesignFormat.allCases) { item in Label(item.title, systemImage: item.symbol).tag(item) }
                }
                .labelsHidden().pickerStyle(.menu)
                Text(outputFormat == .png ? "Image (PNG) is the default." : "Download in the Use step gives a \(outputFormat.title) file.").font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted)
            }
            .padding(16)
        }
    }

    /// Saves the card in the chosen file type (anything but PNG).
    private func exportChosen(_ format: DesignFormat) {
        guard let id = designID else { return }
        let pages = TemplateLinks.pages(for: "design:" + id)
        let values = DesignFill.merge(TemplateLinks.variables(for: TemplateStore.wishTemplateID(appID: model.app.id)), model.context.variables.filter { !$0.value.isEmpty })
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(model.app.name) card." + format.fileExtension
        guard panel.runModal() == .OK, let url = panel.url else { model.status = "Download cancelled."; return }
        guard let spent = model.chargeUse("Download card") else { return }
        do {
            let file = try DesignOutput.write(format: format, pages: pages, values: values, clips: AppDesignContext.shared.clips,
                                              title: model.app.name, directory: FileManager.default.temporaryDirectory, stem: "keydo-" + UUID().uuidString)
            try? FileManager.default.removeItem(at: url)
            try FileManager.default.copyItem(at: file, to: url)
            try? FileManager.default.removeItem(at: file)
            model.status = "Saved \(url.lastPathComponent). \(model.useCost) credits used."
        } catch {
            model.refundUse(spent, reason: "The card could not be saved.")
            model.status = "Could not save: \(error.localizedDescription)"
        }
    }

    private var shortcutCard: some View {
        SimpleCard(title: "App shortcut") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Shortcut word").font(ZervaFonts.text(12, .semibold))
                HStack(spacing: 4) {
                    Text("\\").font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(WishSimpleTheme.accent)
                    TextField("bday", text: $shortcut).textFieldStyle(.kdField).frame(maxWidth: 180)
                }
                let ideas = DesignNameIdeas.words(for: model.app.name).filter { !WishAppLink.wordsUsed(byOthersThan: model.app.name).contains($0) }
                if !ideas.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(ideas.prefix(4), id: \.self) { word in Button("\\" + word) { shortcut = word }.buttonStyle(SimpleQuietButton()).font(.system(.caption, design: .monospaced)) }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(displayShortcut).font(.system(size: 14, design: .monospaced))
                    if lookFiles.count > 1 { Text(displayShortcut + "-3").font(.system(size: 14, design: .monospaced)) }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 9).fill(WZ.panel2))
                Text(lookFiles.count > 1 ? "Type this in any app. Add -3 at the end for the third template." : "Type this in any app to make a card with your words.")
                    .font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted)
                if lookFiles.count > 1 {
                    defaultTemplateRow
                    Text("The default is the card Use opens with.").font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted)
                }
                Divider().overlay(WishSimpleTheme.line)
                Text("What people fill in").font(ZervaFonts.text(13, .semibold))
                let asked = askedFields
                if asked.isEmpty { Text("Nothing. Every layer is fixed.").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted) }
                ForEach(asked, id: \.id) { field in
                    HStack(spacing: 6) {
                        Image(systemName: shortcutSub(field) != nil ? "text.quote" : ((field.choices ?? []).isEmpty ? "curlybraces" : "list.bullet")).font(ZervaFonts.text(11))
                        Text(field.label).font(ZervaFonts.text(12))
                        if let sub = shortcutSub(field) { Text(sub).font(ZervaFonts.text(10)).foregroundStyle(WishSimpleTheme.muted) }
                        if !(field.choices ?? []).isEmpty { Text("choose one").font(ZervaFonts.text(10)).foregroundStyle(WishSimpleTheme.muted) }
                        Spacer()
                        Text(isRequired(field.key) ? "Required" : "Optional").font(ZervaFonts.text(10, .semibold)).foregroundStyle(isRequired(field.key) ? WishSimpleTheme.accent : WishSimpleTheme.muted)
                    }
                }
            }
            .padding(16)
        }
    }

    private var voiceCard: some View {
        SimpleCard(title: "Voice commands") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Say one of these, then the details, to run the app by voice. One phrase per line.").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted)
                TextEditor(text: $phrases).scrollContentBackground(.hidden).font(ZervaFonts.text(12)).frame(height: 78).padding(6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(WishSimpleTheme.white))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(WishSimpleTheme.line, lineWidth: 1))
                    .onChange(of: phrases) { _, value in
                        UserDefaults.standard.set(value, forKey: "wishPhrases." + appID)
                        if let target = WishAppLink.builderApp(model) { BuilderPhrases.save(value.components(separatedBy: "\n"), for: target.name) }
                    }
                Button("Use suggestions") { phrases = BuilderPhrases.suggested(for: model.app.name).joined(separator: "\n") }.buttonStyle(SimpleQuietButton())
                Text(active ? "Saved with the app." : "Saved when you press Activate app.").font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted)
            }
            .padding(16)
        }
    }

    private func isRequired(_ key: String) -> Bool { WishLayerOps.isRequired(key: key, model: model) }

    private var displayShortcut: String {
        let word = DesignCommands.sanitize(shortcut)
        let example = model.app.fields.first(where: { askedKeys.contains($0.key.lowercased()) })?.placeholder ?? "Emma"
        return "\\" + (word.isEmpty ? "bday" : word) + "-" + (example.isEmpty ? "Emma" : example)
    }

    private var askedKeys: Set<String> {
        var keys = Set<String>()
        for slot in template?.slots ?? [] {
            guard let content = slot.content, let start = content.range(of: "{{"), let end = content.range(of: "}}", range: start.upperBound..<content.endIndex) else { continue }
            if WishShortcutLayer.subcategory(of: slot) != nil { keys.insert(slot.key.lowercased()); continue }
            keys.insert(String(content[start.upperBound..<end.lowerBound]).lowercased())
        }
        return keys
    }

    private func shortcutSub(_ field: WishField) -> String? {
        (template?.slots ?? []).first { $0.key.caseInsensitiveCompare(field.key) == .orderedSame }.flatMap { WishShortcutLayer.subcategory(of: $0) }
    }

    private var askedFields: [WishField] { model.app.fields.filter { askedKeys.contains($0.key.lowercased()) } }
    private var askedPictures: [TemplateSlot] { (template?.slots ?? []).filter { $0.kind == .image && ($0.content ?? "").isEmpty } }

    private func activate() {
        guard let id = designID, designs.design(id: id) != nil else { note = "Choose a background first."; return }
        let clean = DesignCommands.sanitize(shortcut)
        guard !clean.isEmpty else { note = "Use one word with letters or numbers only."; return }
        if WishAppLink.wordsUsed(byOthersThan: model.app.name).contains(clean) { note = "\\\(clean) is already used by another app. Choose a different word."; return }
        if let page = draft { TemplateStore.shared.save(page) }
        syncTemplates()
        WishDesignSync.sync(model)
        guard var current = designs.design(id: id) else { return }
        current.command = clean
        current.defaultTemplate = defaultTemplate
        designs.save(current)
        let message = designs.release(id)
        if let released = designs.design(id: id) { shortcut = DesignCommands.register(released) }
        if let target = WishAppLink.builderApp(model) {
            UserDefaults.standard.set(shortcut, forKey: "ezmeBuilderPrefix." + target.name)
            let lines = phrases.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if !lines.isEmpty { BuilderPhrases.save(lines, for: target.name) }
        }
        if designID != nil { selectTemplate(defaultTemplate) }
        model.status = "Activated. Type \\\(shortcut)- and a name in any app."
        note = message.isEmpty ? "Activated. Type \\\(shortcut)- and a name in any app to run it." : message
        model.objectWillChange.send()
    }

    // MARK: Step 4: use

    private var currentTemplateName: String {
        let index = currentTemplateNumber - 1
        return lookFiles.indices.contains(index) ? WishLookNames.name(lookFiles[index], index: index) : "Template \(currentTemplateNumber)"
    }

    private func askRenameLook(_ file: String) {
        renameDraft = WishLookNames.name(file, index: lookFiles.firstIndex(of: file) ?? 0)
        renameFile = file
    }

    private var currentTemplateNumber: Int {
        let token = TemplateLinks.token(WishAppLink.link(model)) ?? ""
        if token.hasPrefix("temp"), let number = Int(token.dropFirst(4)) { return number }
        return 1
    }

    private func selectTemplate(_ number: Int) {
        guard let id = designID, number >= 1, number <= max(1, lookFiles.count) else { note = "There is no template \(number)."; return }
        TemplateStore.setWishTemplate(number == 1 ? "design:" + id : "design:" + id + "@temp\(number)", appID: appID)
        note = "Template \(number) is the card now."
        model.objectWillChange.send()
    }

    private var missingRequired: [String] {
        var missing = askedFields.filter { isRequired($0.key) && model.card.value(for: $0.key).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.map { $0.label }
        for slot in askedPictures where isRequired(slot.key) && !(model.card.media ?? []).contains(where: { $0.placement == slot.key }) { missing.append(slot.key) }
        return missing
    }

    private func chooseMedia(_ key: String) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.message = "Choose the picture for \(key)"
        guard panel.runModal() == .OK, let url = panel.url, let imported = model.store.importMedia(from: url) else { return }
        var list = (model.card.media ?? []).filter { $0.placement != key }
        list.append(WishMedia(file: imported.file, kind: imported.kind, placement: key))
        model.card.media = list
        model.objectWillChange.send()
    }

    private func make(_ action: () -> Void) {
        let missing = missingRequired
        guard missing.isEmpty else { note = "Fill in " + missing.joined(separator: ", ") + " first."; return }
        action()
    }

    private var useStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            header("Make a \(heading) card", "Fill in the blanks and the card changes as you type. Choose the template you want.")
            HStack(alignment: .top, spacing: 19) {
                ScrollView {
                SimpleCard(title: "Fill in") {
                    VStack(alignment: .leading, spacing: 14) {
                        let asked = askedFields
                        if asked.isEmpty && askedPictures.isEmpty { Text("This card has nothing to fill in. Add a variable in Design.").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted) }
                        ForEach(asked, id: \.id) { field in
                            VStack(alignment: .leading, spacing: 2) {
                                if isRequired(field.key) { Text("Required").font(ZervaFonts.text(10, .semibold)).foregroundStyle(WishSimpleTheme.accent) }
                                WishFieldEditor(model: model, field: field)
                            }
                        }
                        ForEach(askedPictures) { slot in
                            let has = (model.card.media ?? []).contains { $0.placement == slot.key }
                            HStack {
                                Text(slot.key).font(ZervaFonts.text(12, .semibold))
                                if isRequired(slot.key) { Text("Required").font(ZervaFonts.text(10, .semibold)).foregroundStyle(WishSimpleTheme.accent) }
                                Spacer()
                                Button { chooseMedia(slot.key) } label: { Label(has ? "Change picture" : "Choose picture", systemImage: "photo") }.buttonStyle(SimpleQuietButton())
                            }
                        }
                        Divider().overlay(WishSimpleTheme.line)
                        HStack(spacing: 8) {
                            if outputFormat == .png {
                                Button { make { model.exportPNG() } } label: { Label("Download PNG", systemImage: "arrow.down.to.line") }.buttonStyle(SimplePrimaryButton())
                            } else {
                                Button { make { exportChosen(outputFormat) } } label: { Label("Download \(outputFormat.title)", systemImage: "arrow.down.to.line") }.buttonStyle(SimplePrimaryButton())
                            }
                            Button { make { model.copyImage() } } label: { Label("Copy", systemImage: "doc.on.doc") }.buttonStyle(SimpleQuietButton())
                            Button { make { model.shareImage() } } label: { Image(systemName: "square.and.arrow.up") }.buttonStyle(SimpleQuietButton())
                        }
                        if !missingRequired.isEmpty { Text("Required: " + missingRequired.joined(separator: ", ")).font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.accent) }
                        Text("\(model.useCost) credits for each card you save, copy or share.").font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted)
                        if !model.status.isEmpty { Text(model.status).font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted) }
                    }
                    .padding(16)
                }
                .padding(.trailing, 8).padding(.bottom, 24)
                }
                .frame(width: 356)
                SimpleCard(title: "Live card", trailing: "\(currentTemplateName) \u{00B7} \(currentTemplateNumber) of \(max(1, lookFiles.count))") {
                    VStack(spacing: 0) {
                        ZStack {
                            WishSimpleTheme.stage
                            if let page = model.linkedTemplate, let image = model.templateCardImage(page, maxSide: 1000) {
                                Image(nsImage: image).resizable().interpolation(.high).scaledToFit().padding(18)
                            } else if let preview {
                                Image(nsImage: preview).resizable().interpolation(.high).scaledToFit().padding(18)
                            } else {
                                WishCardCanvas(app: model.app, card: model.card, design: model.design, context: model.context, selected: nil, animated: false)
                                    .scaleEffect(0.6).frame(width: WishCardCanvas.size.width * 0.6, height: WishCardCanvas.size.height * 0.6)
                            }
                        }
                        .frame(minHeight: 120, maxHeight: 400)
                        if model.linkedTemplate == nil && preview == nil {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(model.designs) { item in
                                        Button { model.chooseDesign(item.id); model.makeCurrentDesignDefault(); note = "Saved. The shortcut for this app now makes this design."; model.objectWillChange.send() } label: {
                                            VStack(spacing: 3) {
                                                RoundedRectangle(cornerRadius: 8).fill(Color(wishHex: item.background)).frame(width: 64, height: 46)
                                                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(item.id == model.card.designID ? WishSimpleTheme.accent : WishSimpleTheme.line, lineWidth: item.id == model.card.designID ? 3 : 1))
                                                Text(item.name).font(ZervaFonts.text(9)).lineLimit(1).frame(width: 70)
                                            }
                                        }.buttonStyle(.kdPress)
                                    }
                                }.padding(.horizontal, 14).padding(.vertical, 8)
                            }
                        }
                        if lookFiles.count > 1 {
                            LooksStrip(files: lookFiles, selected: lookFiles.indices.contains(currentTemplateNumber - 1) ? lookFiles[currentTemplateNumber - 1] : nil, row: true, tile: 84, onRename: { askRenameLook($0) }) { file in
                                if let at = lookFiles.firstIndex(of: file) { selectTemplate(at + 1) }
                            }
                            HStack {
                                Text(currentTemplateNumber == defaultTemplate ? "\(currentTemplateName) is the default" : currentTemplateName).font(ZervaFonts.text(11)).foregroundStyle(WishSimpleTheme.muted)
                                Spacer()
                                if currentTemplateNumber != defaultTemplate { Button("Make default") { setDefaultTemplate(currentTemplateNumber) }.buttonStyle(SimpleQuietButton()) }
                            }.padding(.horizontal, 14).padding(.bottom, 8)
                        }
                    }
                }
            }
        }
    }

    // MARK: Voice

    private static let colourWords: [(String, String)] = [
        ("white", "#FFFFFF"), ("cream", "#FFF4DC"), ("pink", "#EC6AA8"), ("rose", "#C2415D"), ("red", "#D63B3B"), ("orange", "#F28A2E"),
        ("yellow", "#F2C230"), ("gold", "#E9B949"), ("green", "#3A9A5B"), ("mint", "#CFEFD9"), ("sky", "#8FC8EE"), ("blue", "#2F6FDB"),
        ("navy", "#1B2A5C"), ("lavender", "#E6DCF7"), ("purple", "#7B52B8"), ("brown", "#8B5A2B"), ("grey", "#8A8A8A"), ("gray", "#8A8A8A"), ("black", "#111111")
    ]
    private static let numberWords = ["one": 1, "first": 1, "two": 2, "second": 2, "three": 3, "third": 3, "four": 4, "fourth": 4, "five": 5, "fifth": 5, "six": 6, "sixth": 6]

    private func colour(in text: String) -> String? { Self.colourWords.first { text.contains($0.0) }?.1 }

    private func changeSelected(_ change: (inout TemplateSlot) -> Void) -> Bool {
        guard var page = draft ?? workingTemplate, let id = selectedSlot, let index = page.slots.firstIndex(where: { $0.id == id }) else { note = "Tap a layer first, or say select and its name."; return false }
        change(&page.slots[index])
        commit(page)
        return true
    }

    /// Spoken or typed commands for every step. Returns false only on the last step, so the usual card commands can handle the rest.
    private func handleVoice(_ raw: String) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,!?"))).lowercased()
        guard !text.isEmpty else { return true }
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }
        func after(_ words: String...) -> String? {
            for word in words { if let range = text.range(of: word + " ") { return String(text[range.upperBound...]).trimmingCharacters(in: .whitespaces) } }
            return nil
        }
        let original = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        func originalAfter(_ words: String...) -> String? {
            for word in words { if let range = original.lowercased().range(of: word + " ") { return String(original[range.upperBound...]).trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".,!?"))) } }
            return nil
        }
        // Anywhere
        if has("design with keydo", "make backgrounds", "draw backgrounds", "make the backgrounds") { step = 0; generate(); return true }
        if has("chatgpt", "chat gpt", "gemini") { step = 0; showPrompt = true; return true }
        if text == "import" || has("import png", "import backgrounds") { importPNGs(); return true }
        if has("activate") || text == "launch" || has("launch the app") { go(2); activate(); return true }
        if text == "publish" || has("publish the app", "publish app", "publish it") { publishApp(); return true }
        if let phrase = originalAfter("add voice command", "add voice phrase", "add phrase") {
            go(2)
            phrases = (phrases.isEmpty ? "" : phrases + "\n") + phrase
            note = "Voice phrase added. It is saved when you activate."
            return true
        }
        if let word = after("shortcut", "command word", "set the word", "call the app", "word") , step == 2 || has("shortcut") {
            shortcut = DesignCommands.sanitize(word)
            go(2); note = "Shortcut is \\\(shortcut)."
            return true
        }
        // Steps
        let stepWords: [(String, Int)] = [("choose background", 0), ("background", 0), ("prompt", 0), ("start", 0), ("canvas", 1), ("design", 1), ("name the app", 2), ("activate", 2), ("preview", 3), ("live card", 3), ("make a card", 3), ("use", 3)]
        if text == "next" || text == "continue" { go(min(3, step + 1)); return true }
        if text == "back" || text == "previous" { go(max(0, step - 1)); return true }
        if text.hasPrefix("go to ") || text.hasPrefix("open ") || text.hasPrefix("show ") {
            if let target = stepWords.first(where: { text.contains($0.0) }) { go(target.1); return true }
        }
        // Greeting words in step 1
        if step == 0 {
            if let value = originalAfter("heading", "title") { headingBinding.wrappedValue = value; note = "Heading saved."; return true }
            if let value = originalAfter("sign off", "signoff", "from") {
                UserDefaults.standard.set("From " + value, forKey: "wishSender." + appID); applyGreeting(); note = "Sign-off saved."; return true
            }
            if let value = originalAfter("example", "example name") { UserDefaults.standard.set(value, forKey: "wishExample." + appID); applyGreeting(); note = "Example name saved."; return true }
        }
        if step == 3 {
            if has("download", "save the card", "save card", "save png") { make { model.exportPNG() }; return true }
            if text == "copy" || has("copy the card", "copy card", "copy image") { make { model.copyImage() }; return true }
            if text == "share" || has("share the card", "share card") { make { model.shareImage() }; return true }
            if let spoken = after("template", "use", "choose", "select", "pick"), let index = WishLookNames.file(named: spoken, in: lookFiles) {
                selectTemplate(index + 1); return true
            }
            if has("template", "number") {
                if let digits = text.split(whereSeparator: { !$0.isNumber }).first, let number = Int(digits) { selectTemplate(number); return true }
                if let number = Self.numberWords.first(where: { text.contains($0.key) })?.value { selectTemplate(number); return true }
            }
            return false
        }
        if step == 2 {
            note = "Say: shortcut and a word, add voice command and a phrase, or activate the app."
            return true
        }
        if step == 0 {
            note = "Say: design with KeyDo, send to ChatGPT, import, or next."
            return true
        }
        // Design step
        if text == "undo" || has("undo that", "undo it") { undoDesign(); return true }
        if let spoken = after("template", "background"), let index = WishLookNames.file(named: spoken, in: lookFiles) { pickLook(lookFiles[index]); note = "Using \(WishLookNames.name(lookFiles[index], index: index))."; return true }
        if has("clear all text", "remove all text", "delete all text", "clear the text", "blank template") { clearAllText(); return true }
        if text == "redo" || has("redo that") { redoDesign(); return true }
        if text.hasPrefix("add ") {
            let generic: Set<String> = ["variable", "choice", "collection", "function", "text", "image", "picture", "photo", "logo", "shortcut", "shortcuts"]
            var phrase = String(text.dropFirst(4)).trimmingCharacters(in: .whitespaces)
            for lead in ["live ", "a ", "an ", "the ", "function ", "shortcut ", "category "] where phrase.hasPrefix(lead) { phrase = String(phrase.dropFirst(lead.count)) }
            // Names and words: "add variable guest name", "add text happy birthday".
            if let name = originalAfter("add variable called", "add variable named", "add variable") , !name.isEmpty, !generic.contains(name.lowercased()) {
                addLayer("variable")
                if var page = draft ?? workingTemplate, let id = selectedSlot {
                    if let error = WishLayerOps.rename(&page, slotID: id, to: name, model: model) { note = error } else { commit(page); note = "Added variable \(name)." }
                }
                return true
            }
            if let words = originalAfter("add text saying", "add text that says", "add text"), !words.isEmpty, !generic.contains(words.lowercased()) {
                addLayer("text")
                _ = changeSelected { $0.content = words; $0.sample = words }
                note = "Added the text. Drag it into place."
                return true
            }
            // Live data and functions by name: "add time", "add temperature", "add live weather".
            if phrase.count >= 3, !generic.contains(phrase) {
                if let function = DesignFunction.items.first(where: { $0.title.lowercased() == phrase }) ?? DesignFunction.items.first(where: { $0.title.lowercased().contains(phrase) }) {
                    addLayer("function", pick: function); note = "Added \(function.title). It fills in by itself each time."; return true
                }
                // A shortcut subcategory by name: "add shortcut birthday wishes".
                let subs = WishShortcutLayer.textGroups().flatMap { $0.names }
                if let sub = subs.first(where: { $0.lowercased() == phrase }) ?? subs.first(where: { $0.lowercased().contains(phrase) || phrase.contains($0.lowercased()) }) {
                    addLayer("shortcuts", sub: sub); note = "Added shortcuts from \(sub). Type a code to fill it."; return true
                }
            }
        }
        if has("add") {
            let kinds: [(String, String)] = [("variable", "variable"), ("choice", "collection"), ("collection", "collection"), ("function", "function"), ("text", "text"), ("image", "image"), ("picture", "image"), ("photo", "image"), ("logo", "logo")]
            if let kind = kinds.first(where: { text.contains($0.0) }) { addLayer(kind.1); note = "Added a \(kind.0). Drag it into place."; return true }
        }
        if text.hasPrefix("select ") || text.hasPrefix("choose layer "), let name = after("select", "choose layer"), let page = draft ?? workingTemplate,
           let slot = page.slots.first(where: { $0.key.lowercased().contains(name) || name.contains($0.key.lowercased()) }) {
            selectedSlot = slot.id; note = "Selected \(slot.key)."; return true
        }
        if has("remove layer", "delete layer", "remove it", "delete it") {
            guard var page = draft ?? workingTemplate, let id = selectedSlot else { note = "Tap a layer first."; return true }
            WishLayerOps.remove(&page, slotID: id, model: model); selectedSlot = nil; commit(page); note = "Removed."; return true
        }
        if has("make it fixed", "set fixed", "fixed") || has("make it dynamic", "set dynamic", "dynamic") {
            let toDynamic = has("dynamic")
            guard var page = draft ?? workingTemplate, let id = selectedSlot else { note = "Tap a layer first."; return true }
            if toDynamic { WishLayerOps.makeDynamic(&page, slotID: id, model: model) } else { WishLayerOps.makeFixed(&page, slotID: id, model: model) }
            commit(page); note = toDynamic ? "Dynamic: asked each time." : "Fixed: saved with the template."; return true
        }
        if has("not required", "optional") || has("required", "mandatory") {
            guard let id = selectedSlot, let key = (draft ?? workingTemplate)?.slots.first(where: { $0.id == id })?.key else { note = "Tap a layer first."; return true }
            let on = !has("not required", "optional")
            WishLayerOps.setRequired(on, key: key, model: model); model.objectWillChange.send()
            note = on ? "\(key) is required." : "\(key) is optional."; return true
        }
        if let name = originalAfter("rename to", "rename it to", "call it") {
            guard var page = draft ?? workingTemplate, let id = selectedSlot else { note = "Tap a layer first."; return true }
            if let error = WishLayerOps.rename(&page, slotID: id, to: name, model: model) { note = error } else { commit(page); note = "Renamed." }
            return true
        }
        if text.hasPrefix("background ") || has("background colour", "background color"), let hex = colour(in: text) {
            setBackground(hex); note = "Background changed."; return true
        }
        if has("bigger", "larger", "increase", "grow") { _ = changeSelected { $0.fontSize = min(0.2, ($0.fontSize > 0 ? $0.fontSize : 0.06) * 1.18) }; return true }
        if has("smaller", "decrease", "reduce", "shrink") { _ = changeSelected { $0.fontSize = max(0.015, ($0.fontSize > 0 ? $0.fontSize : 0.06) / 1.18) }; return true }
        if has("bold") { _ = changeSelected { $0.bold = !has("not bold", "unbold") }; return true }
        if has("colour", "color", "make it"), let hex = colour(in: text) { _ = changeSelected { $0.colorHex = hex }; return true }
        if has("move") || text == "center" || text == "centre" {
            let delta: Double = 0.04
            _ = changeSelected { slot in
                if text == "center" || text == "centre" { slot.cx = 0.5; return }
                if text.contains("up") { slot.cy = max(0.02, slot.cy - delta) }
                if text.contains("down") { slot.cy = min(0.98, slot.cy + delta) }
                if text.contains("left") { slot.cx = max(0.02, slot.cx - delta) }
                if text.contains("right") { slot.cx = min(0.98, slot.cx + delta) }
            }
            return true
        }
        note = "I did not catch that. Try: add variable, make it fixed, required, bigger, background pink, move up, next."
        return true
    }
}

// MARK: - Step 1: prompt

private struct PromptStep: View {
    @ObservedObject var model: WishStudioModel
    @Binding var heading: String
    @Binding var lookFiles: [String]
    @Binding var note: String
    @Binding var showPrompt: Bool
    var onPick: (String, Bool) -> Void
    var onDesign: () -> Void
    var onNext: () -> Void
    var onSkip: () -> Void
    var onBlank: () -> Void = {}
    var blank = false
    var hasDocument = false
    var onDocument: (String) -> Void = { _ in }
    var onImageMode: () -> Void = {}
    var busy = false
    var onLibrary: () -> Void
    var onPaste: () -> Void = {}
    var filterName: String = ""
    var filterRange: ClosedRange<Double> = 0...1
    var filterAmount: Double = 0
    var onFilter: (String?) -> Void = { _ in }
    var onAmount: (Double) -> Void = { _ in }
    @State private var amountDraft: Double?
    var onImport: () -> Void
    var onGreeting: () -> Void
    var onCrop: () -> Void = {}
    var preview: NSImage? = nil
    var onRename: (String) -> Void = { _ in }
    @State private var example = ""
    @State private var sender = ""
    @State private var brief = ""
    @State private var styleTick = 0
    @State private var mode = 0
    @State private var showKeyDoPrompt = false
    @State private var showChatPrompt = false

    private var artworkPrompt: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Artwork prompt").font(ZervaFonts.text(12, .semibold)).foregroundStyle(WishSimpleTheme.muted)
            TextEditor(text: $brief).font(ZervaFonts.text(13)).frame(height: 72).padding(6)
                .scrollContentBackground(.hidden)
                .background(RoundedRectangle(cornerRadius: 8).fill(WishSimpleTheme.white))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(WishSimpleTheme.line, lineWidth: 1))
                .onChange(of: brief) { _, value in UserDefaults.standard.set(value, forKey: "wishBrief." + appID) }
        }
    }

    private func optionBox<Content: View>(_ title: String, _ detail: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(ZervaFonts.text(13, .semibold))
                Text(detail).font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted)
            }
            content()
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(WZ.panel2))
    }

    private var appID: String { model.appID }

    private func labelled(_ label: String, _ prompt: String, _ text: Binding<String>, lead: String = "") -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(ZervaFonts.text(12, .semibold)).foregroundStyle(WishSimpleTheme.muted)
            HStack(spacing: 6) {
                if !lead.isEmpty { Text(lead).font(ZervaFonts.text(14)).foregroundStyle(WishSimpleTheme.ink) }
                TextField(prompt, text: text).textFieldStyle(.kdField).font(ZervaFonts.text(14))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toolLabel(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol).lineLimit(1).frame(maxWidth: .infinity)
    }

    private var sourceButtons: some View {
        HStack(spacing: 8) {
            Button { onBlank() } label: { Label("Blank", systemImage: "square") }.buttonStyle(SimpleQuietButton()).disabled(busy)
                .help("A plain card with only a background. Add the lines you want below.")
            Button { showKeyDoPrompt = true } label: { Label(busy ? "Drawing\u{2026}" : "Design with KeyDo", systemImage: "wand.and.stars") }
                .buttonStyle(SimplePrimaryButton()).disabled(busy)
                .popover(isPresented: $showKeyDoPrompt, arrowEdge: .bottom) { Group {
                    VStack(alignment: .leading, spacing: 10) {
                        artworkPrompt
                        Button { showKeyDoPrompt = false; onDesign() } label: { Label("Draw \(WishPaperLooks.count) backgrounds", systemImage: "wand.and.stars") }.buttonStyle(SimplePrimaryButton())
                    }
                    .padding(14).frame(width: 340)
                }.background(WZ.bg) }
            Menu {
                Button("Library\u{2026}") { onLibrary() }
                Button("Import PNG\u{2026}") { onImport() }
                Button("Paste picture") { onPaste() }.onKeyDoPasteMedia { _ in onPaste(); return true }
                Divider()
                Button("Crop & resize\u{2026}") { onCrop() }.disabled(lookFiles.isEmpty)
            } label: { Label("My pictures", systemImage: "photo.stack").font(ZervaFonts.text(13, .medium)) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(WishSimpleTheme.white))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(WishSimpleTheme.line, lineWidth: 1))
            Button { showChatPrompt = true } label: { Label("ChatGPT", systemImage: "paperplane") }.buttonStyle(SimpleQuietButton())
                .popover(isPresented: $showChatPrompt, arrowEdge: .bottom) { Group {
                    VStack(alignment: .leading, spacing: 10) {
                        artworkPrompt
                        Text("Paste the pictures it makes with My pictures > Paste.").font(ZervaFonts.text(11.5)).foregroundStyle(WishSimpleTheme.muted)
                        Button { showChatPrompt = false; showPrompt = true } label: { Label("Send to ChatGPT", systemImage: "paperplane") }.buttonStyle(SimplePrimaryButton())
                    }
                    .padding(14).frame(width: 340)
                }.background(WZ.bg) }
            Spacer(minLength: 0)
        }
    }

    private var imageContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            sourceButtons
            SimpleCard(title: "Backgrounds", trailing: "\(lookFiles.count) available") {
                if lookFiles.isEmpty {
                    Text("Nothing yet. Press Design with KeyDo, start with Blank, or add your own pictures.")
                        .font(ZervaFonts.text(13)).foregroundStyle(WishSimpleTheme.muted).padding(16)
                } else {
                    LooksStrip(files: lookFiles, selected: WishLookStore.selectedFile(appID), row: true, tile: 92, onRename: { onRename($0) }) { onPick($0, false) }
                }
            }
            WishWordsCard(appID: appID, heading: $heading, blank: blank, onChange: { onGreeting() })
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Start with a wish").font(ZervaFonts.text(22, .semibold)).tracking(-0.4)
                Text("Wish Studio / \(model.app.name)").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted)
                Button { model.askRename(model.app) } label: { Image(systemName: "pencil").font(ZervaFonts.text(11, .semibold)) }
                    .buttonStyle(.kdPress).foregroundStyle(WishSimpleTheme.accent).help("Rename this app")
                if let word = WishAppLink.commandWord(for: model.app) { Text("\\" + word + "-").font(.system(size: 12, design: .monospaced)).foregroundStyle(WishSimpleTheme.accent) }
                Spacer()
                Text("Step 1 of 4").font(ZervaFonts.text(11.5, .medium)).foregroundStyle(WishSimpleTheme.muted)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(WishSimpleTheme.white))
                    .overlay(Capsule().strokeBorder(WishSimpleTheme.line, lineWidth: 0.5))
            }
            HStack(alignment: .top, spacing: 16) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        KDSegmentedPicker(selection: $mode, options: [KDSegmentOption(value: 0, title: "Image background", icon: nil), KDSegmentOption(value: 1, title: "Text document (letter, agreement)", icon: nil)]).labelsHidden().frame(maxWidth: 460)
                            .onChange(of: mode) { _, value in if value == 0 { onImageMode() } }
                        if mode == 0 { imageContent } else { WishLetterEditor(appID: appID, hasDocument: hasDocument, onUse: { onDocument($0) }) }
                    }
                    .padding(.trailing, 6).padding(.bottom, 12)
                }
                SimpleCard(title: "Live preview", trailing: hasDocument && mode == 1 ? "your document" : "updates as you change things") {
                    ZStack {
                        WishSimpleTheme.stage
                        if let preview { Image(nsImage: preview).resizable().interpolation(.high).scaledToFit().padding(14) }
                        else { Text("Your card appears here.").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted) }
                    }
                    .frame(minHeight: 120, maxHeight: 380)
                }
                .frame(width: 340)
            }
        }
        .onAppear {
            example = UserDefaults.standard.string(forKey: "wishExample." + appID) ?? "Emma"
            sender = UserDefaults.standard.string(forKey: "wishSender." + appID) ?? "From Jay Jain & Family"
            brief = UserDefaults.standard.string(forKey: "wishBrief." + appID) ?? "Elegant artwork with celebratory details around the edges. Leave the centre clear for the recipient's name."
            mode = hasDocument ? 1 : 0
        }
    }
}

// MARK: - Looks strip

/// Names for templates, so a template is picked by what it is called ("Blank", "Stars") and not only by its number.
enum WishLookNames {
    static func name(_ file: String, index: Int) -> String {
        let saved = UserDefaults.standard.string(forKey: "wishLookName." + file) ?? ""
        return saved.isEmpty ? "Template \(index + 1)" : saved
    }
    static func set(_ name: String, for file: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { UserDefaults.standard.removeObject(forKey: "wishLookName." + file) } else { UserDefaults.standard.set(clean, forKey: "wishLookName." + file) }
    }
    /// The template a spoken or typed name means: an exact name first, then a name that contains the words.
    static func file(named words: String, in files: [String]) -> Int? {
        let wanted = words.lowercased().trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return nil }
        let names = files.enumerated().map { WishLookNames.name($0.element, index: $0.offset).lowercased() }
        return names.firstIndex(of: wanted) ?? names.firstIndex(where: { $0.contains(wanted) || wanted.contains($0) })
    }
}

struct LooksStrip: View {
    var files: [String]
    var selected: String?
    var columns = 4
    /// One sideways row instead of a grid: every template stays in view in a small space.
    var row = false
    var tile: CGFloat = 84
    var onRename: ((String) -> Void)? = nil
    var onSelect: (String) -> Void

    @ViewBuilder private func item(_ index: Int, _ file: String) -> some View {
        Button { onSelect(file) } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 5).fill(WZ.accent.opacity(0.22))
                    if let image = WishLookStore.image(file) { Image(nsImage: image).resizable().scaledToFit().padding(3) }
                    if file == selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(WishSimpleTheme.accent).background(Circle().fill(Butter.surface)).padding(4) }
                }
                .aspectRatio(1, contentMode: .fit)
                Text(WishLookNames.name(file, index: index)).font(ZervaFonts.text(11.5, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(5)
            .background(RoundedRectangle(cornerRadius: 8).fill(WishSimpleTheme.white))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(file == selected ? WishSimpleTheme.accent : WishSimpleTheme.line, lineWidth: file == selected ? 2 : 1))
        }
        .buttonStyle(.kdPress)
        .contextMenu { if let onRename { Button("Rename template\u{2026}") { onRename(file) } } }
    }

    var body: some View {
        if row {
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(files.enumerated()), id: \.element) { index, file in item(index, file).frame(width: tile) }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
            }
            .frame(height: tile + 50)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84, maximum: 112), spacing: 8)], spacing: 8) {
                    ForEach(Array(files.enumerated()), id: \.element) { index, file in item(index, file) }
                }
                .padding(12)
            }
            .frame(maxHeight: 190)
        }
    }
}

// MARK: - The prompt for ChatGPT

struct WishPromptSheet: View {
    let prompt: String
    @Environment(\.dismiss) private var dismiss
    @State private var status = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Send to ChatGPT").font(ZervaFonts.text(16, .bold)); Spacer(); Button("Close") { dismiss() } }
            TextEditor(text: .constant(prompt)).scrollContentBackground(.hidden).font(ZervaFonts.text(12)).frame(minHeight: 200).padding(6)
                .background(RoundedRectangle(cornerRadius: 8).fill(WZ.panel2))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(WishSimpleTheme.line, lineWidth: 1))
            HStack(spacing: 8) {
                Button { send("ChatGPT") } label: { Label("Send to ChatGPT", systemImage: "paperplane.fill") }.buttonStyle(SimplePrimaryButton())
                Button { send("Gemini") } label: { Text("Send to Gemini") }.buttonStyle(SimpleQuietButton())
                Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(prompt, forType: .string); status = "Prompt copied." } label: { Text("Copy prompt") }.buttonStyle(SimpleQuietButton())
            }
            if !status.isEmpty { Text(status).font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted) }
            Text("After ChatGPT makes the PNGs, download them and choose Import PNGs here.").font(ZervaFonts.text(12)).foregroundStyle(WishSimpleTheme.muted)
        }
        .padding(18).frame(width: 560, height: 400)
    }

    private func send(_ site: String) {
        guard let target = PromptTargets.load().first(where: { $0.name == site }) else { status = "\(site) is not in your Prompt Builder sites. Add it there first."; return }
        NotificationCenter.default.post(name: .keydoSendPrompt, object: PromptDispatchRequest(target: target, prompt: prompt, files: []))
        status = "Opening \(site) in the side panel with your request\u{2026}"
    }
}


/// A square icon that lights up in gold on hover and reports its name.
private struct IconFace: View {
    let title: String
    let symbol: String
    let caption: String
    @Binding var tip: String
    @State private var hover = false
    var body: some View {
        Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
            .foregroundStyle(hover ? WZ.ink : WZ.accent)
            .frame(width: 38, height: 38)
            .background(RoundedRectangle(cornerRadius: 11).fill(hover ? AnyShapeStyle(WZ.gradient) : AnyShapeStyle(WZ.accent.opacity(0.12))))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(WZ.goldLine, lineWidth: 1))
            .scaleEffect(hover ? 1.06 : 1)
            .animation(.easeOut(duration: 0.12), value: hover)
            .contentShape(Rectangle())
            .onHover { inside in hover = inside; tip = inside ? "\(title) \u{00B7} \(caption)" : (tip.hasPrefix(title) ? "" : tip) }
            .help(title + ": " + caption)
    }
}
