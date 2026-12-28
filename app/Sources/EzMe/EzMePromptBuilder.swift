// Prompt Builder: a built-in AppBuilder app (like Collection Builder and MyDatabase) that can't be deleted.
//
// Type or speak a prompt. Shortcut codes in it are resolved as you go:
//   #photo.media       a shortcut or collection record: media becomes an attachment, text expands to its text
//   @liam             a person (collection record) or an app shortcut
//   =date  =2+5        a function, written out (see EzMePromptTokens.swift; spoken commands are there too)
//   /photo or \photo   the older marks still work; a word without a mark is never turned into a shortcut
// The second box shows the prompt live with spelling and capital-letter fixes and the shortcuts written out.
// The buttons (ChatGPT, Grok, Claude, Gemini and any site added later) open the site in the browser side
// panel, type the prompt, attach the media and press send.
import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

extension Notification.Name {
    static let keydoSendPrompt = Notification.Name("KeyDoSendPrompt")
    static let keydoPromptTargetsChanged = Notification.Name("KeyDoPromptTargetsChanged")
}

// MARK: - Sites the prompt can be sent to

/// What KeyDo found when it read an AI page: the prompt box, the upload slots and the button that starts the work.
struct LearnedPage: Codable, Equatable {
    var summary: String
    var promptHint: String
    var uploadSlots: Int
    var kind: String          // "video", "image" or "chat"
    var generateLabel: String
}

struct PromptTarget: Codable, Identifiable, Equatable {
    var name: String
    var url: String
    var editor: [String]
    var send: [String]
    var builtIn: Bool = false
    var learned: LearnedPage? = nil
    /// What the person says to send to this site, such as "story bot". Up to three words.
    var voice: String? = nil
    var id: String { name }
}

enum PromptTargets {
    static let defaults: [PromptTarget] = [
        PromptTarget(name: "ChatGPT", url: "https://chatgpt.com/",
                     editor: ["#prompt-textarea", "div.ProseMirror[contenteditable='true']", "textarea"],
                     send: ["button[data-testid='send-button']", "button[aria-label='Send prompt']", "button[aria-label*='Send' i]"], builtIn: true),
        PromptTarget(name: "Grok", url: "https://grok.com/",
                     editor: ["textarea", "div.ProseMirror[contenteditable='true']", "[contenteditable='true']"],
                     send: ["button[type='submit']", "button[aria-label='Submit']", "button[aria-label*='Send' i]"], builtIn: true),
        PromptTarget(name: "Claude", url: "https://claude.ai/new",
                     editor: ["div.ProseMirror[contenteditable='true']", "[contenteditable='true']"],
                     send: ["button[aria-label='Send message']", "button[aria-label*='Send' i]"], builtIn: true),
        PromptTarget(name: "Gemini", url: "https://gemini.google.com/app",
                     editor: ["rich-textarea .ql-editor", "div.ql-editor[contenteditable='true']", "[contenteditable='true']"],
                     send: ["button.send-button", "button[aria-label*='Send' i]"], builtIn: true),
        PromptTarget(name: "Perplexity", url: "https://www.perplexity.ai/",
                     editor: ["textarea", "[contenteditable='true']"],
                     send: ["button[aria-label*='Submit' i]", "button[type='submit']", "button[aria-label*='Send' i]"], builtIn: true),
    ]

    private static let customKey = "keydoPromptTargetsCustom"

    static func custom() -> [PromptTarget] {
        guard let data = UserDefaults.standard.data(forKey: customKey),
              let items = try? JSONDecoder().decode([PromptTarget].self, from: data) else { return [] }
        return items
    }

    private static let hiddenKey = "keydoPromptTargetsHidden"
    private static let overrideKey = "keydoPromptTargetsURLOverrides"

    static func hidden() -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: hiddenKey) ?? []) }
    private static func overrides() -> [String: String] { UserDefaults.standard.dictionary(forKey: overrideKey) as? [String: String] ?? [:] }

    static func load() -> [PromptTarget] {
        let hiddenNames = hidden()
        let changed = overrides()
        let shown = defaults.filter { !hiddenNames.contains($0.name) }.map { target -> PromptTarget in
            var copy = target
            if let url = changed[target.name], !url.isEmpty { copy.url = url }
            return copy
        }
        return ordered(shown + custom())
    }

    // MARK: Order and how many are shown

    static let maxShown = 10
    private static let orderKey = "keydoPromptTargetsOrder"
    static func order() -> [String] { UserDefaults.standard.stringArray(forKey: orderKey) ?? [] }
    /// Sites in the person's own ranking; any site not ranked yet follows in its normal place.
    static func ordered(_ items: [PromptTarget]) -> [PromptTarget] {
        let ranking = order()
        guard !ranking.isEmpty else { return items }
        let ranked = ranking.compactMap { name in items.first { $0.name == name } }
        return ranked + items.filter { item in !ranking.contains(item.name) }
    }
    static func move(_ name: String, by step: Int) {
        var names = load().map { $0.name }
        guard let index = names.firstIndex(of: name) else { return }
        let to = max(0, min(names.count - 1, index + step))
        guard to != index else { return }
        names.remove(at: index); names.insert(name, at: to)
        UserDefaults.standard.set(names, forKey: orderKey)
    }
    /// The favourites, in ranking order, up to the page limit.
    static func shown(_ items: [PromptTarget]) -> [PromptTarget] { Array(items.filter { isFavorite($0.name) }.prefix(maxShown)) }

    // MARK: Favourites and unique names

    private static let unfavKey = "keydoPromptTargetsNotFavorite"
    static func notFavorites() -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: unfavKey) ?? []) }
    static func isFavorite(_ name: String) -> Bool { !notFavorites().contains(name) }
    static func setFavorite(_ name: String, _ on: Bool) {
        var set = notFavorites()
        if on { set.remove(name) } else { set.insert(name) }
        UserDefaults.standard.set(Array(set), forKey: unfavKey)
    }

    private static func squash(_ value: String) -> String { String(value.lowercased().filter { $0.isLetter || $0.isNumber }) }

    /// Every site name is unique across built-in and added sites, ignoring capitals, spaces and punctuation.
    static func nameTaken(_ name: String, except: String? = nil) -> Bool {
        let wanted = squash(name)
        let all = defaults.map { $0.name } + custom().map { $0.name }
        return all.contains { squash($0) == wanted && $0 != except }
    }

    /// A spoken command may not match another site's name or command.
    static func voiceTaken(_ voice: String, except: String? = nil) -> Bool {
        let wanted = squash(voice)
        guard !wanted.isEmpty else { return false }
        let all = defaults + custom()
        return all.contains { $0.name != except && (squash($0.name) == wanted || squash($0.voice ?? "") == wanted) }
    }

    /// Takes a link away. The built-in sites are hidden (they can be brought back); added sites are deleted.
    static func delete(_ target: PromptTarget) {
        if target.builtIn {
            UserDefaults.standard.set(Array(hidden().union([target.name])), forKey: hiddenKey)
        } else {
            removeCustom(target.name)
        }
    }

    static func restoreBuiltIns() {
        UserDefaults.standard.removeObject(forKey: hiddenKey)
        UserDefaults.standard.removeObject(forKey: overrideKey)
    }

    /// Changes the address (and for an added site, the name). An added site keeps what was learned only if its address is the same.
    @discardableResult
    static func edit(_ target: PromptTarget, name: String, url: String, voice: String? = nil) -> String? {
        var cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanURL.isEmpty else { return nil }
        if !cleanURL.lowercased().hasPrefix("http") { cleanURL = "https://" + cleanURL }
        if target.builtIn {
            var changed = overrides()
            changed[target.name] = cleanURL
            UserDefaults.standard.set(changed, forKey: overrideKey)
            return nil
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return nil }
        if nameTaken(cleanName, except: target.name) { return "There is already a site called “\(cleanName)”. Site names must be different." }
        let cleanVoice = (voice ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanVoice.isEmpty, voiceTaken(cleanVoice, except: target.name) || nameTaken(cleanVoice, except: target.name) { return "“\(cleanVoice)” is already the name or voice command of another site." }
        var items = custom()
        guard let index = items.firstIndex(where: { $0.name == target.name }) else { return nil }
        if cleanName != target.name, !isFavorite(target.name) { setFavorite(target.name, true); setFavorite(cleanName, false) }
        items[index].voice = cleanVoice.isEmpty ? nil : cleanVoice
        if cleanURL != items[index].url { items[index].learned = nil }
        items[index].name = cleanName
        items[index].url = cleanURL
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: customKey) }
        return nil
    }

    /// Adds a site of the person's choice. It uses general-purpose selectors for the prompt box and send button.
    @discardableResult
    static func addCustom(name: String, url: String, voice: String = "") -> String? {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanURL.isEmpty else { return nil }
        if nameTaken(cleanName) { return "There is already a site called “\(cleanName)”. Site names must be different." }
        let cleanVoice = voice.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanVoice.isEmpty, voiceTaken(cleanVoice) || nameTaken(cleanVoice) { return "“\(cleanVoice)” is already the name or voice command of another site." }
        if !cleanURL.lowercased().hasPrefix("http") { cleanURL = "https://" + cleanURL }
        var items = custom()
        items.append(PromptTarget(name: cleanName, url: cleanURL,
                                  editor: ["textarea", "div.rich-editor[contenteditable]", "div.ProseMirror[contenteditable='true']", "[contenteditable='true']", "div[role='textbox']"],
                                  send: ["button[type='submit']", "button[aria-label*='Send' i]", "button[aria-label*='Submit' i]"], voice: cleanVoice.isEmpty ? nil : cleanVoice))
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: customKey) }
        return nil
    }

    static func setLearned(_ learned: LearnedPage, for name: String) {
        var items = custom()
        guard let index = items.firstIndex(where: { $0.name == name }) else { return }
        items[index].learned = learned
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: customKey) }
    }

    static func removeCustom(_ name: String) {
        let items = custom().filter { $0.name != name }
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: customKey) }
    }
}

// MARK: - Turning the typed text into the live prompt

struct PromptAttachment: Identifiable, Equatable {
    var id: String
    var name: String
    var kind: String
    var paths: [String]
}

struct PromptComposition: Equatable {
    var text: String
    var attachments: [PromptAttachment]
    var fixes: [String]
}

enum PromptComposer {
    private static let imageTypes: Set<String> = ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff", "bmp"]
    private static let videoTypes: Set<String> = ["mp4", "mov", "m4v", "avi", "mkv", "webm"]

    static func existingFiles(_ clip: Clip) -> [String] {
        clip.files.filter { FileManager.default.fileExists(atPath: $0) }
    }

    static func kind(of path: String) -> String {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        if imageTypes.contains(ext) { return "Image" }
        if videoTypes.contains(ext) { return "Video" }
        return "File"
    }

    private static func cleanKey(_ key: String) -> String {
        key.trimmingCharacters(in: CharacterSet(charactersIn: "/\\")).lowercased()
    }

    /// Words that are names or codes in the person's own data. They are never auto-corrected.
    static func vocabulary(clips: [Clip], records: [CollectionRecord]) -> Set<String> {
        var words = Set<String>()
        func add(_ text: String) {
            for piece in text.lowercased().components(separatedBy: CharacterSet.letters.inverted) where piece.count > 1 { words.insert(piece) }
        }
        for clip in clips { add(clip.key); add(clip.name) }
        for record in records.prefix(5000) {
            add(record.alias); add(record.name)
            for value in record.values.values.prefix(20) { add(String(value.prefix(80))) }
        }
        return words
    }

    private struct Segment {
        var text: String
        var isWord: Bool
    }

    private static func segments(_ raw: String) -> [Segment] {
        var result: [Segment] = []
        var current = ""
        var currentIsWord = false
        for ch in raw {
            let isSeparator = ch == " " || ch == "\n" || ch == "\t"
            if current.isEmpty {
                current = String(ch)
                currentIsWord = !isSeparator
            } else if isSeparator == !currentIsWord {
                current.append(ch)
            } else {
                result.append(Segment(text: current, isWord: currentIsWord))
                current = String(ch)
                currentIsWord = !isSeparator
            }
        }
        if !current.isEmpty { result.append(Segment(text: current, isWord: currentIsWord)) }
        return result
    }

    static func compose(_ raw: String, clips: [Clip], records: [CollectionRecord], apps: [PromptAppEntry] = [], vocabulary: Set<String>, autocorrect: Bool) -> PromptComposition {
        let leadSet = CharacterSet(charactersIn: "(\"'“‘[")
        let trailSet = CharacterSet(charactersIn: ",.;:!?)\"'”’]")
        var output = ""
        var attachments: [PromptAttachment] = []
        var fixes: [String] = []
        var startOfSentence = true
        let checker = NSSpellChecker.shared
        var checked = 0

        for segment in segments(raw) {
            if !segment.isWord {
                if segment.text.contains("\n") { output += segment.text; startOfSentence = true }
                else { output += segment.text.count > 1 ? " " : segment.text }
                continue
            }
            var lead = ""
            var core = segment.text
            var trail = ""
            while let first = core.unicodeScalars.first, leadSet.contains(first) { lead.unicodeScalars.append(first); core.unicodeScalars.removeFirst() }
            while let last = core.unicodeScalars.last, trailSet.contains(last) { trail = String(last) + trail; core.unicodeScalars.removeLast() }
            let endsSentence = trail.contains(".") || trail.contains("!") || trail.contains("?")

            if core.hasPrefix("=") {
                var value = PromptFunctions.evaluate(core)
                var rest = trail
                if value == nil, trail.hasPrefix(")"), let whole = PromptFunctions.evaluate(core + ")") {
                    value = whole
                    rest = String(trail.dropFirst())
                }
                if let value = value {
                    output += lead + value + rest
                    startOfSentence = endsSentence
                    continue
                }
            }

            if let replacement = resolve(core, clips: clips, records: records, apps: apps, attachments: &attachments) {
                output += lead + replacement + trail
                startOfSentence = endsSentence
                continue
            }

            var word = core
            if autocorrect, !word.isEmpty {
                let lower = word.lowercased()
                let contractions = ["i": "I", "i'm": "I'm", "i'll": "I'll", "i've": "I've", "i'd": "I'd", "im": "I'm", "dont": "don't", "cant": "can't", "wont": "won't", "didnt": "didn't", "doesnt": "doesn't", "isnt": "isn't", "thats": "that's"]
                if let fixed = contractions[lower], word != fixed {
                    fixes.append("\(word) → \(fixed)")
                    word = fixed
                } else if word.count >= 4, checked < 300, word.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) }),
                          word == lower, !vocabulary.contains(lower) {
                    checked += 1
                    let miss = checker.checkSpelling(of: word, startingAt: 0)
                    if miss.location != NSNotFound, miss.length == (word as NSString).length,
                       let guess = checker.correction(forWordRange: miss, in: word, language: checker.language(), inSpellDocumentWithTag: 0),
                       !guess.isEmpty, guess.lowercased() != lower, !guess.contains(" "), abs(guess.count - word.count) <= 2 {
                        fixes.append("\(word) → \(guess)")
                        word = guess
                    }
                }
                if startOfSentence, let first = word.first, first.isLowercase, word.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) || $0 == "'" }) {
                    let capitalised = first.uppercased() + word.dropFirst()
                    if capitalised != word {
                        if fixes.last != "\(word) → \(capitalised)" { fixes.append("\(word) → \(capitalised)") }
                        word = capitalised
                    }
                }
            }
            output += lead + word + trail
            startOfSentence = endsSentence
        }
        var finished = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if autocorrect {
            let collapsed = PromptDedupe.collapse(finished)
            if !collapsed.removed.isEmpty {
                finished = collapsed.text
                for phrase in collapsed.removed.prefix(3) { fixes.append("said twice: \(phrase)") }
            }
        }
        return PromptComposition(text: finished, attachments: attachments, fixes: Array(fixes.prefix(12)))
    }

    private static func matchClip(_ name: String, _ clips: [Clip]) -> Clip? {
        if let exact = clips.first(where: { cleanKey($0.key) == name }) { return exact }
        return clips.first(where: { cleanKey($0.key).hasPrefix(name + ".") })
    }

    private static func recordText(_ name: String, records: [CollectionRecord], attachments: inout [PromptAttachment]) -> String? {
        guard let record = records.first(where: { $0.alias.lowercased() == name }) else { return nil }
        let details = record.values.sorted { $0.key < $1.key }.filter { !$0.value.isEmpty }.map { "\($0.key): \($0.value)" }.joined(separator: "; ")
        let title = record.name.isEmpty ? record.alias : record.name
        for path in record.files where FileManager.default.fileExists(atPath: path) {
            let id = record.id + path
            if !attachments.contains(where: { $0.id == id }) {
                attachments.append(PromptAttachment(id: id, name: title, kind: kind(of: path), paths: [path]))
            }
        }
        return details.isEmpty ? title : "\(title) (\(details))"
    }

    /// #shortcut, #record, @person or app, /shortcut and \\shortcut, written out. Nil for an ordinary word.
    /// A word without one of these marks is never touched, so ordinary words cannot turn into shortcuts by accident.
    private static func resolve(_ core: String, clips: [Clip], records: [CollectionRecord], apps: [PromptAppEntry], attachments: inout [PromptAttachment]) -> String? {
        guard core.count >= 2, let marker = core.first, "/\\@#".contains(marker) else { return nil }
        let name = String(core.dropFirst()).lowercased()
        guard !name.isEmpty else { return nil }

        if marker == "@" {
            if let person = recordText(name, records: records, attachments: &attachments) { return person }
            if let app = apps.first(where: { $0.compact.lowercased() == name }) { return "[App: \(app.name)]" }
        }
        if let clip = matchClip(name, clips) {
            let label = clip.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? name : clip.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let isApp = clip.appBundleIdentifier != nil || clip.webURL != nil
            if marker == "@", isApp { return label }
            let files = existingFiles(clip)
            if !files.isEmpty {
                let first = kind(of: files[0])
                if !attachments.contains(where: { $0.id == clip.id.uuidString }) {
                    attachments.append(PromptAttachment(id: clip.id.uuidString, name: label, kind: first, paths: files))
                }
                return "[\(first): \(label)]"
            }
            if !clip.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return clip.text }
            if isApp { return label }
        }
        return recordText(name, records: records, attachments: &attachments)
    }
}

// MARK: - The app

struct PromptAutoMark: Identifiable, Equatable {
    var word: String
    var token: String
    var key: String
    var id: String { token + "|" + word }
}

struct PromptBuilderView: View {
    let clips: [Clip]
    let records: [CollectionRecord]
    var builderApps: [String] = []
    var dataDirectory: URL? = nil
    /// On the Home page: the prompt is cleared when the box is closed or the page is left, so an old prompt never greets you.
    var clearsWhenOff = false

    @AppStorage("keydoPromptBuilderText") private var text = ""
    @AppStorage("keydoPromptAutoCorrect") private var autoCorrect = true
    @State private var vocabulary = Set<String>()
    @State private var composition = PromptComposition(text: "", attachments: [], fixes: [])
    @State private var aiText: String?
    @AppStorage("keydoRewriteTone") private var rewriteTone = "Clear"
    @AppStorage("keydoAboutMe") private var aboutMe = ""
    @State private var showAboutMe = false
    @State private var aiBusy = false
    @State private var notice = ""
    @State private var voiceBase = ""
    @State private var hovered: String?
    @State private var targets = PromptTargets.load()
    @State private var voiceSent = 0
    @State private var markIndex = PromptMarkIndex()
    @State private var apps = [PromptAppEntry]()
    @State private var autoMarks = [PromptAutoMark]()
    @AppStorage("keydoPromptLastSite") private var lastSite = ""
    @State private var manualFiles = [PromptAttachment]()
    /// A temporary link: used for sends only, never saved as a site, gone when cleared.
    @State private var tempLink = ""
    @State private var lastPartialApply = Date.distantPast
    @State private var mediaList = [Clip]()
    @State private var plainList = [Clip]()
    @State private var dismissed = Set<String>()
    @State private var heard = ""
    @State private var dictating = false
    @State private var lastText = ""
    @State private var programmatic: String?
    @State private var flashTarget: String?
    @State private var recomputeTask: Task<Void, Never>?
    @FocusState private var editorFocused: Bool
    @State private var voiceHint = ""
    @State private var showVoiceHelp = false
    @State private var showAsk = false
    @State private var pendingSend: Task<Void, Never>?
    @State private var lastSpeechAt = Date()
    @State private var lastFinalKey = ""
    @State private var lastFinalAt = Date.distantPast
    @State private var showAddSite = false
    @State private var editingSites = false
    @State private var siteBeingEdited: PromptTarget?
    @State private var editSiteName = ""
    @State private var editSiteURL = ""
    @State private var editSiteVoice = ""
    @State private var editSiteError = ""
    @State private var newSiteVoice = ""
    @State private var newSiteError = ""
    @State private var showAllSites = false
    @State private var newSiteName = ""
    @State private var newSiteURL = ""

    private var finalPrompt: String { aiText ?? composition.text }
    private var canSend: Bool { !finalPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !composition.attachments.isEmpty || !manualFiles.isEmpty }

    private var suggestions: [PromptSuggestion] {
        guard let token = PromptSuggestions.lastToken(in: text) else { return [] }
        return PromptSuggestions.suggestions(for: token, clips: clips, records: records, apps: apps)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                askTab
                if showAsk { KeyDoAskCard() }
                header
                DisclosureGroup("Send to one particular page (optional)") { tempLinkRow }.font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.inkMuted)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(spacing: 8) { typingBox; subscriptionCard }.frame(minWidth: 340, maxWidth: .infinity)
                        VStack(spacing: 8) { liveBox }.frame(minWidth: 280, maxWidth: .infinity)
                    }
                    VStack(spacing: 8) { typingBox; liveBox; subscriptionCard }
                }
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { starters }
                if !notice.isEmpty {
                    Label(notice, systemImage: "info.circle.fill").font(ZervaFonts.text(13.5)).foregroundStyle(Butter.cocoa)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Butter.honey.opacity(0.35), in: RoundedRectangle(cornerRadius: 11))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .onAppear { if clearsWhenOff { text = ""; programmatic = nil }; takePrefill(); recompute(); lastText = text }
        .onReceive(NotificationCenter.default.publisher(for: .keydoPromptFill)) { _ in takePrefill(); recompute() }
        .onDisappear { if clearsWhenOff { text = "" } }
        .task(id: clips.count + records.count + builderApps.count) {
            vocabulary = PromptComposer.vocabulary(clips: clips, records: records)
            let catalog = await MainActor.run { PromptAppCatalog.load(builderApps: builderApps, wishDirectory: dataDirectory) }
            apps = catalog
            markIndex = PromptMarkIndex.build(clips: clips, records: records, apps: catalog)
            mediaList = clips.filter { !PromptComposer.existingFiles($0).isEmpty }
            let mediaIDs = Set(mediaList.map { $0.id })
            plainList = clips.filter { !mediaIDs.contains($0.id) }
            EzMeSpeechDictation.contextualHints = PromptVoice.contextualHints(targets: targets, clips: clips, records: records)
            recompute()
        }
        .onChange(of: text) { value in textChanged(value) }
        .onChange(of: autoCorrect) { _ in recompute() }
        .sheet(isPresented: $showAddSite) { addSiteSheet }
        .sheet(item: $siteBeingEdited) { _ in editSiteSheet }
        .onReceive(NotificationCenter.default.publisher(for: .keydoPromptTargetsChanged)) { _ in targets = PromptTargets.load() }
        .onReceive(NotificationCenter.default.publisher(for: .keydoPromptSpoken)) { note in
            guard let spoken = note.object as? String else { return }
            let wanted = String(spoken.lowercased().filter { $0.isLetter || $0.isNumber })
            if ["clear", "clearlink", "clearthelink", "clearlinks", "cleartemporarylink"].contains(wanted) { tempLink = ""; notice = "Temporary link cleared."; return }
            if wanted == "copymedia" || wanted == "copythemedia" { copyMedia(); return }
            if wanted == "copyprompt" || wanted == "copytheprompt" { copyPrompt(); return }
            if ["here", "thispage", "thepage", "openpage", "currentpage", "thebrowser", "browser", "thecursor", "cursor", "mycursor", "browserpage"].contains(wanted) {
                if canSend { sendHere() } else { notice = "Write a prompt or attach media first, then say “send here”." }
                return
            }
            if let target = PromptVoice.bestTarget(wanted, targets) {
                if canSend { send(to: target) } else { notice = "Write a prompt or attach media first, then say “send to \(target.name.lowercased())”." }
            } else {
                notice = "No site is called “\(spoken)”. Add it with Add site, or say one of your sites."
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            BuilderHeader(symbol: "text.bubble.fill", title: "Big ideas. Better prompts.", subtitle: canSend ? "Ready: say “send to \(quickTarget?.name.lowercased() ?? "chatgpt")” or press Send." : "Write or speak one prompt, add media with # and @, then send it to any AI site.") {
                HStack(spacing: 6) {
                    Button { showVoiceHelp.toggle() } label: { Image(systemName: "waveform") }
                        .buttonStyle(.kdBordered).controlSize(.small).help("Voice commands")
                        .popover(isPresented: $showVoiceHelp, arrowEdge: .bottom) { voiceHelp }
                    Button { copyPrompt() } label: { Image(systemName: "doc.on.doc") }
                        .buttonStyle(.kdBordered).controlSize(.small).disabled(finalPrompt.isEmpty).help("Copy the prompt")
                    Button { copyMedia() } label: { Image(systemName: "photo.on.rectangle") }
                        .buttonStyle(.kdBordered).controlSize(.small).disabled(fileCount == 0).help("Copy the attached media, then paste it with Command V")
                    Button { sendHere() } label: { Label("Send here", systemImage: "scope") }
                        .buttonStyle(.kdBordered).tint(Butter.coral).controlSize(.small).disabled(!canSend)
                        .keyboardShortcut(.return, modifiers: [.command, .option])
                        .help(Self.sendHereHelp)
                    if let target = quickTarget {
                        Button { send(to: target) } label: { Label("Send to \(target.name)", systemImage: "paperplane.fill") }
                            .buttonStyle(.kdProminent).tint(Butter.coral).controlSize(.small).disabled(!canSend)
                            .keyboardShortcut(.return, modifiers: .command)
                            .help("Opens \(target.name) in the side panel, pastes your prompt and files, and sends. Shortcut: Command Return.")
                    }
                }
            }
        }
    }

    /// A small tab in the top left corner that opens the Ask KeyDo chat.
    private var askTab: some View {
        HStack {
            Button { withAnimation(.easeInOut(duration: 0.18)) { showAsk.toggle() } } label: {
                Label("Ask KeyDo", systemImage: "bubble.left.and.text.bubble.right")
                    .font(ZervaFonts.text(12, .semibold)).foregroundStyle(showAsk ? Color.white : Butter.cocoa)
                    .padding(.horizontal, 11).padding(.vertical, 5)
                    .background(showAsk ? Butter.coral : Butter.honey.opacity(0.5), in: Capsule())
            }
            .buttonStyle(.kdPress).help("Ask which KeyDo app can help, and open it")
            Spacer()
        }
    }

    private var quickTarget: PromptTarget? { targets.first(where: { $0.name == lastSite }) ?? targets.first }

    private var fileCount: Int { composition.attachments.count + manualFiles.count }

    /// One line that says what is ready, and one button that sends it to the site used last.
    private var readyBar: some View {
        let hasPrompt = !finalPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 12) {
            Image(systemName: canSend ? "checkmark.circle.fill" : "circle.dashed").font(.title2).foregroundStyle(canSend ? Butter.coral : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(canSend ? "Ready to send" : "Start by writing your prompt").font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
                Text((hasPrompt ? "Prompt written" : "No prompt yet") + " · " + (fileCount == 0 ? "no media or files" : "\(fileCount) media or file\(fileCount == 1 ? "" : "s")") + " · say “send to \(quickTarget?.name.lowercased() ?? "chatgpt")” to send by voice")
                    .font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { copyPrompt() } label: { Label("Copy prompt", systemImage: "doc.on.doc") }.buttonStyle(.kdBordered).disabled(!hasPrompt)
            Button { copyMedia() } label: { Label("Copy media", systemImage: "photo.on.rectangle") }.buttonStyle(.kdBordered).disabled(fileCount == 0)
            Button { sendHere() } label: { Label("Send here", systemImage: "scope") }
                .buttonStyle(.kdBordered).tint(Butter.coral).controlSize(.large).disabled(!canSend)
                .keyboardShortcut(.return, modifiers: [.command, .option])
                .help(Self.sendHereHelp)
            if let target = quickTarget {
                Button { send(to: target) } label: { Label("Send to \(target.name)", systemImage: "paperplane.fill") }
                    .buttonStyle(.kdProminent).tint(Butter.coral).controlSize(.large).disabled(!canSend)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Opens \(target.name) in the side panel, pastes your prompt and files, and sends. Shortcut: Command Return.")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Butter.coral.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.coral.opacity(0.2)))
    }

    private var tokenGuide: some View {
        HStack(spacing: 10) {
            guideCard("#", "Shortcuts and collections", "#noah.media", Butter.coral)
            guideCard("@", "People and apps", "@emma", Color(red: 0.30, green: 0.55, blue: 0.62))
            guideCard("=", "Functions", "=date  =2+5", Color(red: 0.80, green: 0.55, blue: 0.15))
            Spacer(minLength: 0)
        }
    }

    private func guideCard(_ mark: String, _ title: String, _ example: String, _ tint: Color) -> some View {
        Button { startToken(mark) } label: {
            HStack(spacing: 8) {
                Text(mark).font(KeyDoType.section).foregroundStyle(tint)
                    .frame(width: 30, height: 30).background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(ZervaFonts.text(11.5, .semibold))
                    Text(example).font(.caption2.monospaced()).foregroundStyle(Butter.inkMuted)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.kdPress)
        .help("Click to start typing \(mark)")
    }

    private var voiceHelp: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Say these while listening").font(ZervaFonts.text(14, .semibold))
            ForEach(Array(PromptVoice.helpRows.enumerated()), id: \.offset) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("“\(entry.element.say)”").font(ZervaFonts.text(13.5, .semibold))
                    Text(entry.element.result).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted)
                }
            }
        }
        .padding(16)
        .frame(width: 460, alignment: .leading)
    }

    // MARK: Typing

    /// "Skip the blank page": three ways to begin, shown only while the prompt is empty.
    private var starters: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Skip the blank page").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
            HStack(spacing: 8) {
                starter("pencil", "Write something", "Draft a message, intro or overview.", "Write a friendly, clear message to  about ")
                starter("calendar", "Make a plan", "Turn ideas into a clear next step.", "Make a simple step-by-step plan for ")
                starter("lightbulb", "Brainstorm ideas", "Explore fresh angles and possibilities.", "Give me 10 fresh ideas for ")
            }
        }
    }

    private func starter(_ symbol: String, _ title: String, _ line: String, _ start: String) -> some View {
        Button { text = start; editorFocused = true } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.title3).foregroundStyle(Butter.coral).frame(width: 36, height: 36).background(Butter.honey.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(ZervaFonts.text(13, .semibold))
                    Text(line).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Butter.inkMuted)
            }
            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
            .background(Butter.cream, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Butter.coral.opacity(0.15)))
        }.buttonStyle(.kdPress)
    }

    /// Both prompt boxes, the one you write in and the checked one, are exactly this tall.
    private static let paneHeight: CGFloat = 140

    private var typingBox: some View {
        BuilderCard(step: nil, title: "Your prompt", symbol: "pencil", collapsible: true) {
            typingContent
        }
    }

    /// True once there is a prompt or something attached; before that the page shows only the essentials.
    private var hasStarted: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !composition.attachments.isEmpty || !manualFiles.isEmpty
    }

    private var typingContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextEditor(text: $text)
                .font(ZervaFonts.text(15))
                .frame(height: Self.paneHeight)
                .padding(6)
                .scrollContentBackground(.hidden)
                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(editorFocused ? Butter.coral : Butter.coral.opacity(0.2), lineWidth: editorFocused ? 2 : 1))
                .focused($editorFocused)
            HStack(spacing: 8) {
                PromptMicButton(
                    onStart: { voiceBase = text; voiceSent = 0; dictating = false; voiceHint = "Listening… try “hash”, “equals date”, “accept suggestion 1” or “enter chatgpt”" },
                    onStop: { heard = ""; if voiceHint.hasPrefix("Listening") { voiceHint = "" } },
                    onText: { spoken, final in heardSpeech(spoken, final: final) }
                )
                Button { text = PromptIdeas.next(avoiding: text); editorFocused = true } label: {
                    Label("Random prompt", systemImage: "dice").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.coral)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Butter.honey.opacity(0.55), in: Capsule())
                }
                .buttonStyle(.kdPress).help("Fill the box with a random prompt idea. Press again for another.")
                if hasStarted {
                    PromptSmartToggle()
                    attachMenu
                }
                Spacer(minLength: 4)
                if hasStarted { Text("\(text.split(whereSeparator: { $0.isWhitespace }).count)w").font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted).help("Words in the prompt") }
                Menu {
                    Menu("Collections and shortcuts") { collectionsMenu }
                    Menu("Media") { mediaMenu }
                    Button("Attach files from your Mac") { chooseFiles() }
                    Menu("People and apps") { appsMenu }
                    Menu("Functions") { functionsMenu }
                } label: {
                    Label("Add context", systemImage: "plus").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.coral)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Butter.honey.opacity(0.55), in: Capsule())
                }
                .help("Collections, media, files, people, apps and functions: everything that goes along with your prompt")
                if hasStarted { Button { text = ""; notice = ""; heard = ""; voiceHint = ""; dismissed = [] } label: { iconChip("xmark.circle", "Clear the prompt") }.buttonStyle(.kdPress).disabled(text.isEmpty) }
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden)
            statusRow
            // Calm start: until there is a prompt (or an attachment) the page is just the box, the mic and Add context.
            // Everything else (editing, suggestions, where to send) appears as soon as the first words are in.
            if hasStarted {
                Group {
                    PromptSmartEditPanel(text: $text, attachPicture: { chooseFiles() })
                    attachmentChips
                    VStack(alignment: .leading, spacing: 6) {
                        markStrip
                        suggestionStrip
                    }
                    sendStrip
                    HStack(spacing: 8) {
                        WhatsAppSendBox(message: { whatsAppMessage() }, files: { whatsAppFiles() }, onNotice: { notice = $0 })
                        WebDetailsChip(text: $text, onNotice: { notice = $0 })
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeOut(duration: 0.18), value: hasStarted)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onDrop(of: ["public.file-url"], isTargeted: nil) { dropFiles($0) }
        .onKeyDoPasteMedia { urls in addFiles(urls); return true }
    }

    /// One line that always takes the same space, so what you hear and see never makes the page jump.
    private var statusRow: some View {
        let line = !heard.isEmpty ? "Heard: " + heard : voiceHint
        return HStack(spacing: 6) {
            Image(systemName: heard.isEmpty ? "mic.fill" : "waveform").font(.caption).foregroundStyle(line.isEmpty ? Color.clear : Butter.coral)
            Text(line.isEmpty ? " " : line).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).lineLimit(1).truncationMode(heard.isEmpty ? .tail : .head)
            Spacer(minLength: 0)
        }
        .frame(height: 16)
        .transaction { $0.animation = nil }
    }

    /// A small round icon used in the corner of the prompt box.
    private func iconChip(_ symbol: String, _ help: String) -> some View {
        Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.coral)
            .frame(width: 26, height: 26).background(Butter.honey.opacity(0.55), in: Circle()).help(help)
    }

    private var contextBox: some View {
        BuilderCard(step: 2, title: "Add context", symbol: "paperclip", hint: "Collections, media and files go along with your prompt. You can also drop files here.", collapsible: true) {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading, spacing: 8) {
                    Menu { collectionsMenu } label: { BuilderChipLabel(text: "Collections", symbol: "number") }
                    Menu { mediaMenu } label: { BuilderChipLabel(text: "Media", symbol: "photo") }
                    Button { chooseFiles() } label: { BuilderChipLabel(text: "Attach files", symbol: "paperclip") }
                        .help("Attach pictures, videos, PDFs or any other file from your Mac.")
                    Menu { appsMenu } label: { BuilderChipLabel(text: "Apps", symbol: "at") }
                    Menu { functionsMenu } label: { BuilderChipLabel(text: "Functions", symbol: "function") }
                }
                .menuStyle(.borderlessButton)
                .buttonStyle(.kdPress)
                attachmentChips
                if composition.attachments.isEmpty && manualFiles.isEmpty {
                    Text("Nothing attached yet. Type # for a shortcut or collection, @ for a person or app.").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .onDrop(of: ["public.file-url"], isTargeted: nil) { dropFiles($0) }
        }
    }

    @ViewBuilder private var suggestionStrip: some View {
        let items = suggestions
        if !items.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(items) { item in
                        Button { accept(item) } label: {
                            HStack(spacing: 5) {
                                Image(systemName: item.symbol).font(.caption)
                                Text(item.title).font(ZervaFonts.text(11.5, .semibold))
                                if !item.detail.isEmpty { Text(item.detail).font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted).lineLimit(1) }
                            }
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.kdPress)
                    }
                }
            }
        }
    }

    @ViewBuilder private var functionsMenu: some View {
        ForEach(Array(PromptFunctions.names.enumerated()), id: \.offset) { entry in
            Button("=\(entry.element.name) · \(entry.element.detail)") { insert("=" + entry.element.name) }
        }
        Button("=2+5 · a sum") { insert("=2+5") }
    }

    private var shownMarks: [PromptAutoMark] { autoMarks.filter { text.contains($0.token) } }

    @ViewBuilder private var markStrip: some View {
        let items = shownMarks
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Label("Marked for you · tap ✕ to undo", systemImage: "sparkles").font(ZervaFonts.text(11.5, .bold)).foregroundStyle(Butter.burnt)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(items) { item in
                        HStack(spacing: 6) {
                            Text(item.word).font(ZervaFonts.text(11.5)).strikethrough().lineLimit(1)
                            Image(systemName: "arrow.right").font(.caption2).foregroundStyle(Butter.inkMuted)
                            Text(item.token).font(.caption.monospaced().weight(.semibold)).lineLimit(1)
                            Button { reject(item) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Butter.inkMuted) }
                                .buttonStyle(.kdPress).help("Not this one: put back \(item.word)")
                        }
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Butter.coral.opacity(0.12), in: Capsule())
                    }
                }
            }
        }
    }

    private func reject(_ mark: PromptAutoMark) {
        dismissed.insert(mark.key)
        autoMarks.removeAll { $0.id == mark.id }
        let restored = text.replacingOccurrences(of: mark.token, with: mark.word)
        programmatic = restored
        text = restored
    }

    /// Plain words that match a shortcut, collection record, person or app get their # or @ on their own.
    /// The word still being typed or heard is left alone until it is finished.
    private func autoMarked(_ source: String, final: Bool) -> String {
        let list = PromptFixes.fixes(in: source, index: markIndex, dismissed: dismissed, limit: 200)
        var chosen = list
        if !final {
            let end = (source as NSString).length
            chosen = list.filter { $0.range.location + $0.range.length < end }
        }
        guard !chosen.isEmpty else { return source }
        for fix in chosen {
            let item = PromptAutoMark(word: fix.word, token: fix.token, key: fix.key)
            if !autoMarks.contains(where: { $0.id == item.id }) { autoMarks.append(item) }
        }
        if autoMarks.count > 8 { autoMarks.removeFirst(autoMarks.count - 8) }
        return PromptFixes.applyAll(chosen, to: source)
    }

    // MARK: Voice

    private func heardSpeech(_ spokenIn: String, final: Bool) {
        // "send to WhatsApp Jay" (a saved chat): the words are not part of the prompt; the message goes there once the sentence is final.
        let whatsApp = WhatsAppCommand.parse(spokenIn)
        let rawSpoken = whatsApp?.rest ?? spokenIn
        lastSpeechAt = Date()
        if final { pendingSend?.cancel() }
        // The same finished sentence arriving twice is one sentence.
        if final {
            let sentenceKey = PromptDedupe.key(rawSpoken)
            if !sentenceKey.isEmpty, sentenceKey == lastFinalKey, Date().timeIntervalSince(lastFinalAt) < 3 { heard = ""; return }
            lastFinalKey = sentenceKey
            lastFinalAt = Date()
        }
        // A new round of listening sometimes repeats the last words of the one before.
        let spoken = PromptDedupe.dropEcho(base: voiceBase, spoken: rawSpoken)
        heard = spoken
        // Partial results arrive many times a second. Show them in the status line and write to the prompt a few times a second at most,
        // so the box does not flicker; the final result always lands.
        let lowered = spoken.lowercased()
        let hasSendCommand = ["send to", "send this to", "send it to", "share with", "share this with", "paste in", "paste into", "enter ", "post to", "submit to"].contains { lowered.contains($0) }
        if !final && !hasSendCommand {
            let now = Date()
            if now.timeIntervalSince(lastPartialApply) < 0.45 { return }
            lastPartialApply = now
        }
        let result = PromptVoice.apply(base: voiceBase, spoken: spoken, targets: targets, index: markIndex, dismissed: dismissed)
        dismissed.formUnion(result.dismissed)
        let marked = autoMarked(result.text, final: final)
        programmatic = marked
        text = marked
        if !result.notice.isEmpty { voiceHint = result.notice }
        if result.sends.count > voiceSent, let target = result.sends.last {
            let wanted = result.sends.count
            if final {
                voiceSent = wanted
                pendingSend?.cancel()
                sendByVoice(target)
            } else {
                // Sent once you stop speaking, so a word the engine is still changing cannot send half a prompt.
                pendingSend?.cancel()
                pendingSend = Task { @MainActor in
                    while Date().timeIntervalSince(lastSpeechAt) < 0.5 {
                        try? await Task.sleep(nanoseconds: 200_000_000)
                        if Task.isCancelled { return }
                    }
                    if Task.isCancelled || voiceSent >= wanted { return }
                    voiceSent = wanted
                    sendByVoice(target)
                }
            }
        }
        if final {
            voiceBase = marked
            voiceSent = 0
            heard = ""
            if let whatsApp { let message = whatsAppMessage(marked), attached = whatsAppFiles(), contact = whatsApp.contact; Task { await WhatsAppLauncher.send(contact: contact, message: message, files: attached, progress: { notice = $0 }) }; voiceHint = "WhatsApp: " + (whatsApp.contact.name.isEmpty ? "wa-" + whatsApp.contact.code : whatsApp.contact.name) }
        }
    }

    /// Text sent here from the Clipboard page ("Summarize this", "Translate this" and so on).
    private func takePrefill() {
        guard let incoming = PromptPrefill.pending else { return }
        PromptPrefill.pending = nil
        text = incoming
        editorFocused = true
    }

    /// Pictures and files in the prompt (shortcuts that carry them), to go to WhatsApp with the text.
    private func whatsAppFiles() -> [URL] {
        let fresh = PromptComposer.compose(text, clips: clips, records: records, apps: apps, vocabulary: vocabulary, autocorrect: autoCorrect)
        var seen = Set<String>()
        return fresh.attachments.flatMap { $0.paths }.filter { FileManager.default.fileExists(atPath: $0) && seen.insert($0).inserted }.map { URL(fileURLWithPath: $0) }
    }

    /// The message for WhatsApp: the prompt as it reads once shortcuts and media markers are worked out.
    private func whatsAppMessage(_ source: String? = nil) -> String {
        let written = source ?? text
        let fresh = PromptComposer.compose(written, clips: clips, records: records, apps: apps, vocabulary: vocabulary, autocorrect: autoCorrect)
        var message = plainPrompt(source == nil ? (aiText ?? fresh.text) : fresh.text, fresh.attachments)
        if message.isEmpty { message = plainPrompt(written, fresh.attachments) }
        return message
    }

    private func sendByVoice(_ target: PromptTarget) {
        voiceHint = "Sending to \(target.name)…"
        // Finish marking the last word first, so a shortcut said just before "enter chatgpt" is attached too.
        let ready = autoMarked(text, final: true)
        if ready != text {
            programmatic = ready
            text = ready
        }
        send(to: target, raw: ready)
    }

    /// The Mac's own keyboard dictation types into the box. Command words in what it types are still understood.
    private func toggleDictation() {
        dictating.toggle()
        if dictating {
            editorFocused = true
            lastText = text
            voiceHint = "macOS dictation is on. Speak; “hashtag”, “equals date” and “enter chatgpt” still work. If nothing happens, turn on Dictation in System Settings → Keyboard."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                _ = NSApp.sendAction(Selector(("startDictation:")), to: nil, from: nil)
            }
        } else {
            _ = NSApp.sendAction(Selector(("stopDictation:")), to: nil, from: nil)
            voiceHint = ""
        }
    }

    private func textChanged(_ value: String) {
        defer { lastText = value }
        if value == programmatic { scheduleRecompute(); return }
        var current = value
        var target: PromptTarget?
        if dictating, value.count >= lastText.count + 2, value.hasPrefix(lastText) {
            let chunk = String(value.dropFirst(lastText.count))
            let result = PromptVoice.apply(base: lastText, spoken: chunk, targets: targets, index: markIndex, dismissed: dismissed)
            dismissed.formUnion(result.dismissed)
            current = result.text
            target = result.sends.last
            if !result.notice.isEmpty { voiceHint = result.notice }
        }
        // Typing or dictating at the end: finished words that match a shortcut get their mark.
        if current.count > lastText.count, current.count - lastText.count <= 80, current.hasPrefix(lastText) {
            current = autoMarked(current, final: false)
        }
        if current != value {
            programmatic = current
            text = current
        }
        if let target = target { sendByVoice(target) }
        scheduleRecompute()
    }

    private func scheduleRecompute() {
        recomputeTask?.cancel()
        recomputeTask = Task {
            try? await Task.sleep(nanoseconds: 140_000_000)
            if !Task.isCancelled { recompute() }
        }
    }

    private func accept(_ item: PromptSuggestion) {
        guard let token = PromptSuggestions.lastToken(in: text), text.hasSuffix(token) else { return }
        text = String(text.dropLast(token.count)) + item.insert + " "
    }

    private func byKey(_ a: Clip, _ b: Clip) -> Bool {
        PromptSuggestions.trimmedKey(a.key).localizedStandardCompare(PromptSuggestions.trimmedKey(b.key)) == .orderedAscending
    }

    private func shortcutButton(_ clip: Clip) -> some View {
        let key = PromptSuggestions.trimmedKey(clip.key)
        return Button("\(clip.name.isEmpty ? key : clip.name) · \(key)") { insert("#" + key) }
    }

    /// Every collection, A to Z. The first three entries are the shortcuts made most recently.
    /// Media shortcuts are not here: they are in the # Media menu.
    @ViewBuilder private var collectionsMenu: some View {
        let recent = Array(plainList.prefix(3))
        let names = groupNames
        if plainList.isEmpty && names.isEmpty {
            Text("Nothing here yet")
        } else {
            if !recent.isEmpty {
                Section("Recent") {
                    ForEach(recent) { clip in shortcutButton(clip) }
                }
            }
            ForEach(names, id: \.self) { name in
                Menu(name) { groupItems(name) }
            }
        }
    }

    private var groupNames: [String] {
        var names = Set<String>()
        for clip in plainList { for group in clip.allGroups { names.insert(group) } }
        for record in records where !record.alias.isEmpty { names.insert(record.collection) }
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    @ViewBuilder private func groupItems(_ name: String) -> some View {
        let shortcuts = Array(plainList.filter { clip in clip.allGroups.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) }.sorted(by: byKey).prefix(80))
        let people = Array(records.filter { $0.collection == name && !$0.alias.isEmpty }.sorted { $0.alias.localizedStandardCompare($1.alias) == .orderedAscending }.prefix(80))
        ForEach(shortcuts) { clip in shortcutButton(clip) }
        if !shortcuts.isEmpty && !people.isEmpty { Divider() }
        ForEach(people) { record in
            Button(record.name.isEmpty ? record.alias : "\(record.name) · \(record.alias)") { insert("#" + record.alias) }
        }
    }

    @ViewBuilder private var mediaMenu: some View {
        if mediaList.isEmpty {
            Text("No media shortcuts yet")
        } else {
            Section("Recent") {
                ForEach(Array(mediaList.prefix(3))) { clip in shortcutButton(clip) }
            }
            Divider()
            ForEach(Array(mediaList.sorted(by: byKey).prefix(150))) { clip in shortcutButton(clip) }
        }
    }

    /// Apps made in KeyDo: AppBuilder, WishStudio and Ezyourlife apps.
    @ViewBuilder private var appsMenu: some View {
        if apps.isEmpty {
            Text("No apps yet")
        } else {
            ForEach(["AppBuilder", "WishStudio", "Ezyourlife"], id: \.self) { source in
                let items = Array(apps.filter { $0.source == source }.prefix(150))
                if !items.isEmpty {
                    Menu(source) {
                        ForEach(items, id: \.name) { app in
                            Button(app.name) { insert("@" + app.compact) }
                        }
                    }
                }
            }
        }
    }

    private func joined(_ base: String, _ spoken: String) -> String {
        let piece = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        if piece.isEmpty { return base }
        return base + (base.isEmpty || base.hasSuffix(" ") || base.hasSuffix("\n") ? "" : " ") + piece
    }

    /// Writes just the mark (no space after it), so the suggestions for it appear right away.
    private func startToken(_ mark: String) {
        text += (text.isEmpty || text.hasSuffix(" ") || text.hasSuffix("\n") ? "" : " ") + mark
    }

    private func insert(_ token: String) {
        text += (text.isEmpty || text.hasSuffix(" ") || text.hasSuffix("\n") ? "" : " ") + token + " "
    }

    // MARK: Attachments with hover preview

    private func addFiles(_ urls: [URL]) {
        for url in urls {
            let path = url.path
            guard !manualFiles.contains(where: { $0.paths == [path] }) else { continue }
            manualFiles.append(PromptAttachment(id: "file:" + path, name: url.lastPathComponent, kind: PromptComposer.kind(of: path), paths: [path]))
        }
        if !urls.isEmpty { notice = "Attached \(urls.count) file\(urls.count == 1 ? "" : "s"). They go to the AI site with your prompt." }
    }

    /// The Attach button next to the prompt box: pictures, videos and audio, documents, any file, or what is on the clipboard.
    private var attachMenu: some View {
        Menu {
            Button("Pictures and images\u{2026}") { chooseFiles("images") }
            Button("Videos and audio\u{2026}") { chooseFiles("media") }
            Button("Documents: PDF, Word, Excel, text\u{2026}") { chooseFiles("documents") }
            Button("Any file\u{2026}") { chooseFiles("any") }
            Divider()
            Button("Paste the picture or file on the clipboard") { attachFromClipboard() }
        } label: {
            Label("Attach", systemImage: "paperclip").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.coral)
                .padding(.horizontal, 10).padding(.vertical, 5).background(Butter.honey.opacity(0.55), in: Capsule())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("Attach pictures, images, videos, documents or any file. You can also drop files on the prompt box.")
    }

    private func chooseFiles(_ kind: String = "any") {
        let panel = NSOpenPanel()
        panel.title = "Attach pictures, videos, documents or other files"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        switch kind {
        case "images": panel.allowedContentTypes = [.image]
        case "media": panel.allowedContentTypes = [.movie, .audio]
        case "documents":
            var types: [UTType] = [.pdf, .plainText, .rtf, .html, .commaSeparatedText, .spreadsheet, .presentation]
            for ext in ["docx", "doc", "xlsx", "xls", "pptx", "ppt", "pages", "numbers", "key", "md", "epub"] { if let type = UTType(filenameExtension: ext) { types.append(type) } }
            panel.allowedContentTypes = types
        default: break
        }
        guard panel.runModal() == .OK else { return }
        addFiles(panel.urls)
    }

    /// A file copied in Finder, or a picture copied anywhere, is attached. A picture is saved as a PNG first.
    private func attachFromClipboard() {
        let board = NSPasteboard.general
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty { addFiles(urls); return }
        if let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDoAttachmentsDev", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent("Pasted picture \(Int(Date().timeIntervalSince1970)).png")
            if (try? png.write(to: file)) != nil { addFiles([file]); return }
        }
        notice = "The clipboard has no picture or file to attach."
    }

    private func dropFiles(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier("public.file-url") {
            accepted = true
            provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, _ in
                var found: URL?
                if let data = item as? Data { found = URL(dataRepresentation: data, relativeTo: nil) } else if let url = item as? URL { found = url }
                if let found { DispatchQueue.main.async { addFiles([found]) } }
            }
        }
        return accepted
    }

    @ViewBuilder private var attachmentChips: some View {
        if !manualFiles.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("YOUR FILES").font(ZervaFonts.text(11, .bold)).foregroundStyle(Butter.inkMuted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(manualFiles) { item in
                        HStack(spacing: 4) {
                            chip(item).contextMenu {
                                Button("Copy", systemImage: "doc.on.doc") { if let path = item.paths.first { KeyDoPaste.copy(path: path); notice = "Copied \(item.name)" } }
                                Button("Remove", systemImage: "xmark") { manualFiles.removeAll { $0.id == item.id } }
                            }
                            Button { manualFiles.removeAll { $0.id == item.id } } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Remove this file")
                        }
                    }
                }
            }
        }
        if !composition.attachments.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("REFERENCED ITEMS · AUTO-DETECTED · HOVER TO PREVIEW").font(ZervaFonts.text(11, .bold)).foregroundStyle(Butter.inkMuted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(composition.attachments) { item in chip(item) }
                }
            }
        }
    }

    private func chip(_ item: PromptAttachment) -> some View {
        HStack(spacing: 6) {
            thumbnail(item, size: 26)
            Text(item.name).font(ZervaFonts.text(11.5, .semibold)).lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Butter.plum.opacity(0.10), in: Capsule())
        .onHover { inside in
            if inside { hovered = item.id } else if hovered == item.id { hovered = nil }
        }
        .popover(isPresented: Binding(get: { hovered == item.id }, set: { if !$0 && hovered == item.id { hovered = nil } }), arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(item.paths.prefix(3), id: \.self) { path in
                    if item.kind == "Image" {
                        KDFileImage(path: path, maxPixel: 600, fill: false) {
                            Label(URL(fileURLWithPath: path).lastPathComponent, systemImage: "photo")
                        }
                        .frame(maxWidth: 280, maxHeight: 280)
                    } else {
                        Label(URL(fileURLWithPath: path).lastPathComponent, systemImage: item.kind == "Video" ? "film" : "doc")
                    }
                }
                if item.paths.count > 3 { Text("+ \(item.paths.count - 3) more").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted) }
            }
            .padding(12)
        }
    }

    @ViewBuilder private func thumbnail(_ item: PromptAttachment, size: CGFloat) -> some View {
        if item.kind == "Image", let path = item.paths.first {
            KDFileImage(path: path, maxPixel: max(96, size * 3)) {
                Image(systemName: "photo").foregroundStyle(Butter.plum)
            }
            .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 5))
        } else {
            Image(systemName: item.kind == "Video" ? "film" : "doc.fill").frame(width: size, height: size).foregroundStyle(Butter.plum)
        }
    }

    // MARK: Live prompt

    private var liveBox: some View {
        BuilderCard(step: nil, title: aiText == nil ? "Check the prompt" : "Polished by AI", symbol: "checkmark.seal", collapsible: true, accessory: {
            Toggle("Auto-correct", isOn: $autoCorrect).toggleStyle(.kdSwitch).controlSize(.mini)
        }) {
            liveContent
        }
    }

    private var liveContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView {
                Text(finalPrompt.isEmpty ? "Your corrected prompt appears here as you type." : finalPrompt)
                    .font(ZervaFonts.text(15))
                    .foregroundStyle(finalPrompt.isEmpty ? .secondary : .primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(height: Self.paneHeight + 12)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.coral.opacity(0.2)))
            if aiText == nil && !composition.fixes.isEmpty {
                Text("Fixed: " + composition.fixes.joined(separator: " · ")).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).lineLimit(3)
            }
            HStack(spacing: 8) {
                Button { polishWithAI() } label: { Label(aiBusy ? "Writing…" : "Rewrite with AI", systemImage: "wand.and.stars") }
                    .disabled(aiBusy || composition.text.isEmpty)
                Picker("Tone", selection: $rewriteTone) { ForEach(RewriteTone.all, id: \.self) { Text($0).tag($0) } }
                    .labelsHidden().pickerStyle(.menu).frame(width: 150).help("The tone the rewrite or rephrase is written in")
                Button { showAboutMe.toggle() } label: { Image(systemName: aboutMe.isEmpty ? "person.crop.circle.badge.plus" : "person.crop.circle.fill") }
                    .buttonStyle(.kdPress).foregroundStyle(Butter.coral).help("Tell KeyDo about you so rewrites sound like you")
                    .popover(isPresented: $showAboutMe) { aboutMePopover }
                if aiText != nil { Button("Use my words") { aiText = nil } }
                Spacer()
                Button { copyPrompt() } label: { Label("Copy", systemImage: "doc.on.doc") }.disabled(finalPrompt.isEmpty)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func recompute() {
        composition = PromptComposer.compose(text, clips: clips, records: records, apps: apps, vocabulary: vocabulary, autocorrect: autoCorrect)
        aiText = nil
    }

    /// The words without the "[image: name]" markers, because the media travels as real files.
    private func plainPrompt(_ base: String, _ attachments: [PromptAttachment]) -> String {
        var prompt = base
        for item in attachments { prompt = prompt.replacingOccurrences(of: "[\(item.kind): \(item.name)]", with: "") }
        return prompt.replacingOccurrences(of: "[ \t]{2,}", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " +([,.;:!?])", with: "$1", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func copyPrompt() {
        let fresh = PromptComposer.compose(text, clips: clips, records: records, apps: apps, vocabulary: vocabulary, autocorrect: autoCorrect)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(plainPrompt(aiText ?? fresh.text, fresh.attachments), forType: .string)
        notice = "Prompt copied. Click the box where it goes and press \u{2318}V."
    }

    /// Puts the attached media on the clipboard: one picture as a picture, anything else as files, ready to paste with Command V.
    private func copyMedia() {
        let fresh = PromptComposer.compose(text, clips: clips, records: records, apps: apps, vocabulary: vocabulary, autocorrect: autoCorrect)
        let files = (fresh.attachments.flatMap { $0.paths } + manualFiles.flatMap { $0.paths }).filter { FileManager.default.fileExists(atPath: $0) }
        guard !files.isEmpty else { notice = "No media is attached yet. Add some with # or @."; return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if files.count == 1, ["png", "jpg", "jpeg", "heic", "tiff", "bmp", "gif", "webp"].contains(URL(fileURLWithPath: files[0]).pathExtension.lowercased()), let image = NSImage(contentsOfFile: files[0]) {
            pasteboard.writeObjects([image])
        } else {
            pasteboard.writeObjects(files.map { URL(fileURLWithPath: $0) as NSURL })
        }
        notice = files.count == 1 ? "Media copied. Click the box where it goes and press \u{2318}V." : "\(files.count) media files copied. Click the box where they go and press \u{2318}V."
    }

    private var aboutMePopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("About you").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            Text("Your role, business, how you speak, who you write to. It stays on this Mac and goes to your AI only when you rewrite.")
                .font(KeyDoType.small).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $aboutMe).font(KeyDoType.body).foregroundStyle(Butter.cocoa).scrollContentBackground(.hidden)
                .padding(6).frame(width: 340, height: 140)
                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(14).background(Butter.cream).environment(\.colorScheme, Butter.scheme)
    }

    private func polishWithAI() {
        let profiles = AIModelProfileStore.load()
        let selectedID = UserDefaults.standard.string(forKey: "ezmeSelectedAIModelProfile") ?? UserDefaults.standard.string(forKey: "ezmeCollectionSelectedProfile") ?? CollectionAIModelProfile.starter.id
        let profile = profiles.first(where: { $0.id == selectedID }) ?? .starter
        let key = KeyStore.load(account: profile.keyAccount) ?? ""
        guard !key.isEmpty else { notice = "Add an API key in API configuration to polish with AI."; return }
        let source = composition.text
        let snapshot = text
        aiBusy = true
        notice = ""
        Task { @MainActor in
            do {
                let me = aboutMe.trimmingCharacters(in: .whitespacesAndNewlines)
                let known = me.isEmpty ? "" : "What you know about the person writing (use it to choose words, examples and level of detail, never to invent facts): \(me)\n\n"
                let instruction = known + RewriteTone.guidance(rewriteTone) + "\n\nRewrite the text below as one clear, well-structured prompt for an AI assistant. Keep every name, number, date and bracketed attachment label such as [Image: Name] exactly as written. Remove any word, phrase or sentence that is said twice. Do not add facts or ask questions. Return only the prompt.\n\n" + source
                let result = try await SharedAIClient.generate(profile: profile, key: key, prompt: instruction, maxTokens: 2000)
                let clean = result.trimmingCharacters(in: .whitespacesAndNewlines)
                if clean.isEmpty { notice = "The AI returned nothing. Your own words are kept." } else if snapshot != text { notice = "You changed the prompt while the AI was working, so its version was not used." } else { aiText = clean }
            } catch {
                notice = "Could not polish: \(error.localizedDescription)"
            }
            aiBusy = false
        }
    }

    // MARK: Send

    private var sendBox: some View {
        BuilderCard(step: nil, title: "Send to an AI site", symbol: "paperplane", collapsible: true, accessory: {
            HStack(spacing: 8) {
                Button { showAddSite = true } label: { BuilderChipLabel(text: "Add site", symbol: "plus") }.buttonStyle(.kdPress)
                Button { editingSites.toggle() } label: { BuilderChipLabel(text: editingSites ? "Done" : "Edit links", symbol: editingSites ? "checkmark" : "pencil") }.buttonStyle(.kdPress)
            }
        }) {
            sendContent
        }
    }

    /// Ask Claude or ChatGPT right here with the person's own subscription (their command-line apps), so the answer comes back into this page.
    private var subscriptionCard: some View {
        PromptSubscriptionCard(prompt: finalPrompt.isEmpty ? text : finalPrompt) { answer in text = answer }
    }

    /// The sites in one slim row that slides sideways, right under the prompt box. Edit links opens the full list below it.
    private var sendStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label("Send to", systemImage: "paperplane").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa).fixedSize()
                if editingSites {
                    Spacer(minLength: 0)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(PromptTargets.shown(targets)) { target in
                                BuilderSiteChip(name: target.name, sending: flashTarget == target.name, enabled: canSend) {
                                    if canSend { send(to: target) } else { notice = "Write a prompt or attach media first, then pick a site." }
                                }
                                .contextMenu {
                                    Button("Edit \(target.name)\u{2026}") { beginEdit(target) }
                                    if !target.builtIn { Button("Read the page again") { learn(target) } }
                                    Button("Delete \(target.name)", role: .destructive) { PromptTargets.delete(target); targets = PromptTargets.load() }
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                Button { showAddSite = true } label: { BuilderChipLabel(text: "Add site", symbol: "plus") }.buttonStyle(.kdPress)
                Button { editingSites.toggle() } label: { BuilderChipLabel(text: editingSites ? "Done" : "Edit", symbol: editingSites ? "checkmark" : "pencil") }.buttonStyle(.kdPress)
            }
            if editingSites { sendContent }
            else if targets.count > PromptTargets.shown(targets).count {
                Text("More sites are saved. Say \u{201C}send to\u{201D} and a site name, or press Edit to choose which show here.").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            }
        }
        .padding(.top, 8)
        .overlay(alignment: .top) { Rectangle().fill(Butter.cocoa.opacity(0.1)).frame(height: 0.5) }
    }

    private var sendContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 10)], alignment: .leading, spacing: 10) {
                ForEach(editingSites ? targets : PromptTargets.shown(targets)) { target in
                    if editingSites {
                        HStack(spacing: 4) {
                            Button { PromptTargets.setFavorite(target.name, !PromptTargets.isFavorite(target.name)); targets = PromptTargets.load() } label: { Image(systemName: PromptTargets.isFavorite(target.name) ? "star.fill" : "star").foregroundStyle(Butter.coral) }
                                .buttonStyle(.kdBorderless).help(PromptTargets.isFavorite(target.name) ? "Favourite: shown on this page. Click to hide it (voice still works)." : "Click to show this site on this page.")
                            Text(target.name).font(ZervaFonts.text(13.5, .semibold)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            Button { PromptTargets.move(target.name, by: -1); targets = PromptTargets.load() } label: { Image(systemName: "arrow.up") }.buttonStyle(.kdBorderless).help("Move up (higher rank)")
                            Button { PromptTargets.move(target.name, by: 1); targets = PromptTargets.load() } label: { Image(systemName: "arrow.down") }.buttonStyle(.kdBorderless).help("Move down")
                            Button { beginEdit(target) } label: { Image(systemName: "pencil") }.buttonStyle(.kdBorderless).help("Edit \(target.name)")
                            Button { PromptTargets.delete(target); targets = PromptTargets.load() } label: { Image(systemName: "trash") }.buttonStyle(.kdBorderless).foregroundStyle(.red).help("Delete \(target.name)")
                        }
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Butter.honey.opacity(0.35)))
                    } else {
                    BuilderSiteTile(name: target.name, sending: flashTarget == target.name, enabled: canSend) {
                        if canSend { send(to: target) } else { notice = "Write a prompt or attach media first, then pick a site." }
                    }
                    .contextMenu {
                        Button("Edit \(target.name)\u{2026}") { beginEdit(target) }
                        if !target.builtIn { Button("Read the page again") { learn(target) } }
                        Button("Delete \(target.name)", role: .destructive) { PromptTargets.delete(target); targets = PromptTargets.load() }
                    }
                    }
                }
                if editingSites, !PromptTargets.hidden().isEmpty {
                    Button { PromptTargets.restoreBuiltIns(); targets = PromptTargets.load() } label: { Label("Bring back removed sites", systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity) }
                        .buttonStyle(.kdBordered)
                }
            }
            if !editingSites, targets.count > PromptTargets.shown(targets).count {
                let shownNames = Set(PromptTargets.shown(targets).map { $0.name })
                let hiddenSites = targets.filter { !shownNames.contains($0.name) }
                Text("\(hiddenSites.count) more site\(hiddenSites.count == 1 ? "" : "s") not shown (this page shows up to \(PromptTargets.maxShown)). Say “send to \(hiddenSites[0].voice?.lowercased() ?? hiddenSites[0].name.lowercased())” or star and rank them in Edit links.").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            } else if editingSites {
                Text("Star a site to show it. Use the arrows to rank them: the top \(PromptTargets.maxShown) starred sites are shown, the rest still work by voice. You can add as many sites and models as you like.").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            }
            Text("Attached media goes into the site's own upload box, so the site's own sign-in is used.")
                .font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            ForEach(targets.filter { $0.learned != nil }) { target in
                Text("\(target.name): \(target.learned?.summary ?? "")").font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted)
            }
        }
    }

    private var stepper: some View {
        PromptStepper(steps: [
            (1, "Write prompt", "Type or speak what you want", !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty),
            (2, "Add context", "Collections, media, files", fileCount > 0),
            (3, "Check", "Spelling and names fixed", !finalPrompt.isEmpty),
            (4, "Send", "Opens in the side panel", flashTarget != nil)
        ])
    }

    private var tempLinkRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "link.badge.plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.coral)
            TextField("Temporary link: paste a site address, used for this send only", text: $tempLink).textFieldStyle(.roundedBorder).controlSize(.small)
            Button("Send to link") { sendToTempLink() }.buttonStyle(.kdProminent).controlSize(.small).tint(Butter.coral)
                .disabled(tempLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !canSend)
            Button("Clear") { tempLink = ""; notice = "Temporary link cleared." }.buttonStyle(.kdBordered).controlSize(.small).disabled(tempLink.isEmpty)
                .help("Removes the link. You can also say “clear link”.")
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Butter.honey.opacity(0.35)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.coral.opacity(0.55), lineWidth: 1.5))
    }

    private func sendToTempLink() {
        var address = tempLink.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return }
        if !address.lowercased().hasPrefix("http") { address = "https://" + address }
        let target = PromptTarget(name: "Temporary link", url: address,
                                  editor: ["textarea", "div.rich-editor[contenteditable]", "div.ProseMirror[contenteditable='true']", "[contenteditable='true']", "div[role='textbox']"],
                                  send: ["button[type='submit']", "button[aria-label*='Send' i]", "button[aria-label*='Submit' i]"])
        send(to: target)
    }

    private func send(to target: PromptTarget, raw: String? = nil) {
        // Work out the prompt and the media fresh from the text, so nothing is stale or missed.
        let source = raw ?? text
        let fresh = PromptComposer.compose(source, clips: clips, records: records, apps: apps, vocabulary: vocabulary, autocorrect: autoCorrect)
        var prompt = (raw == nil ? aiText : nil) ?? fresh.text
        if prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { prompt = plainPrompt(source, fresh.attachments) }
        let files = fresh.attachments.flatMap { $0.paths } + manualFiles.flatMap { $0.paths }
        NotificationCenter.default.post(name: .keydoSendPrompt, object: PromptDispatchRequest(target: target, prompt: prompt, files: files))
        let attached = fresh.attachments.count + manualFiles.count
        notice = prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && files.isEmpty
            ? "Opening \(target.name). The prompt is empty, so there is nothing to send yet."
            : "Opening \(target.name) in the side panel and sending your prompt" + (attached > 0 ? " with \(attached) attached media…" : "…")
        lastSite = target.name
        flashTarget = target.name
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if flashTarget == target.name { flashTarget = nil } }
    }

    private static let sendHereHelp = "Sends to the page already open in the browser panel, into the field where your cursor is (or the page's prompt box), and presses send. Shortcut: Option Command Return."

    /// One button for whatever page is open in the browser panel. The field the cursor is in is used first.
    private func sendHere() {
        let fresh = PromptComposer.compose(text, clips: clips, records: records, apps: apps, vocabulary: vocabulary, autocorrect: autoCorrect)
        // The media goes in as real attachments, so the "[image: name]" markers are taken out of the words.
        var prompt = plainPrompt(aiText ?? fresh.text, fresh.attachments)
        if prompt.isEmpty { prompt = plainPrompt(text, fresh.attachments) }
        let files = fresh.attachments.flatMap { $0.paths } + manualFiles.flatMap { $0.paths }
        let placeholder = PromptTarget(name: "Open page", url: "", editor: [], send: [])
        let request = PromptDispatchRequest(target: placeholder, prompt: prompt, files: files)
        request.here = true
        NotificationCenter.default.post(name: .keydoSendPrompt, object: request)
        let attached = fresh.attachments.count + manualFiles.count
        notice = "Sending quietly to the open page, into the field your cursor is in" + (attached > 0 ? ", with \(attached) attached media…" : "…")
    }

    private func beginEdit(_ target: PromptTarget) {
        editSiteName = target.name
        editSiteURL = target.url
        editSiteVoice = target.voice ?? ""
        editSiteError = ""
        siteBeingEdited = target
    }

    private var editSiteSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit AI link").font(ZervaFonts.text(17, .bold))
            TextField("Name", text: $editSiteName).disabled(siteBeingEdited?.builtIn == true)
            TextField("Address", text: $editSiteURL)
            if siteBeingEdited?.builtIn != true {
                TextField("Voice command, for example story bot", text: $editSiteVoice)
                Text("Say “send to \(editSiteVoice.isEmpty ? editSiteName.lowercased() : editSiteVoice.lowercased())” to send to this site. Up to three words.").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            }
            if !editSiteError.isEmpty { Label(editSiteError, systemImage: "exclamationmark.triangle.fill").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.burnt) }
            Text(siteBeingEdited?.builtIn == true
                 ? "The name of a built-in site stays the same. You can point it at another address."
                 : "If you change the address, KeyDo reads the new page again.")
                .font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            HStack {
                Spacer()
                Button("Cancel") { siteBeingEdited = nil }
                Button("Save") {
                    guard let target = siteBeingEdited else { return }
                    let oldURL = target.url
                    if let problem = PromptTargets.edit(target, name: editSiteName, url: editSiteURL, voice: editSiteVoice) { editSiteError = problem; return }
                    targets = PromptTargets.load()
                    siteBeingEdited = nil
                    if !target.builtIn, let updated = targets.first(where: { $0.name == editSiteName.trimmingCharacters(in: .whitespacesAndNewlines) }), updated.url != oldURL, updated.learned == nil { learn(updated) }
                }
                .buttonStyle(.kdProminent)
                .disabled(editSiteURL.trimmingCharacters(in: .whitespaces).isEmpty || editSiteName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private func learn(_ target: PromptTarget) {
        NotificationCenter.default.post(name: .keydoSendPrompt, object: PromptDispatchRequest(target: target, prompt: "", files: [], learnOnly: true))
        notice = "Opening \(target.name) in the side panel to read the page. Sign in there if it asks."
    }

    private var addSiteSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add an AI site").font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa)
            Text("Fill in step 1 and press Add. KeyDo then guides you through the rest, in this order.").font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted)
            setupStep(1, "Name, address and voice command", "Give the site a name that no other site uses, its web address, and the words you will say to send to it.") {
                VStack(spacing: 8) {
                    TextField("Name, for example Mistral", text: $newSiteName).textFieldStyle(.roundedBorder)
                    TextField("Address, for example chat.mistral.ai", text: $newSiteURL).textFieldStyle(.roundedBorder)
                    TextField("Voice command (optional), for example story bot", text: $newSiteVoice).textFieldStyle(.roundedBorder)
                    Text("The voice command is what you say: “send to \(newSiteVoice.isEmpty ? (newSiteName.isEmpty ? "mistral" : newSiteName.lowercased()) : newSiteVoice.lowercased())”. Use one to three words. Leave it empty to use the name.").font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted)
                    if !newSiteError.isEmpty { Label(newSiteError, systemImage: "exclamationmark.triangle.fill").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.burnt) }
                }
            }
            setupStep(2, "Sign in once", "After you press Add, the page opens in the side panel. Sign in there if it asks. KeyDo uses that sign-in, never your password.")
            setupStep(3, "KeyDo reads the page", "It finds the prompt box, the places to add pictures or video, and the Send or Generate button. If something looks wrong later, right-click the site and choose Read the page again.")
            setupStep(4, "Try it", "Write a short prompt, add a file if you like, and press the site's tile. Then you can say “send to \(newSiteName.isEmpty ? "name" : newSiteName.lowercased())” any time.")
            Text("Image and video sites may use up credits when KeyDo presses Generate.").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            HStack {
                Spacer()
                Button("Cancel") { showAddSite = false }
                Button("Add and open") {
                    let addedName = newSiteName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let problem = PromptTargets.addCustom(name: newSiteName, url: newSiteURL, voice: newSiteVoice) { newSiteError = problem; return }
                    targets = PromptTargets.load()
                    if let added = targets.first(where: { $0.name == addedName }) { learn(added) }
                    newSiteName = ""
                    newSiteURL = ""
                    newSiteVoice = ""
                    newSiteError = ""
                    showAddSite = false
                }
                .buttonStyle(.kdProminent).tint(Butter.coral)
                .disabled(newSiteName.trimmingCharacters(in: .whitespaces).isEmpty || newSiteURL.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 470)
        .onAppear { newSiteError = "" }
    }

    private func setupStep<Extra: View>(_ number: Int, _ title: String, _ detail: String, @ViewBuilder extra: () -> Extra) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(ZervaFonts.text(13, .semibold)).foregroundStyle(.white)
                .frame(width: 26, height: 26).background(Butter.coral, in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
                Text(detail).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                extra()
            }
        }
    }

    private func setupStep(_ number: Int, _ title: String, _ detail: String) -> some View {
        setupStep(number, title, detail) { EmptyView() }
    }
}

// MARK: - Sending to the browser side panel

final class PromptDispatchRequest {
    let target: PromptTarget
    let prompt: String
    let files: [String]
    /// Only open the page and read it (prompt box, upload slots, start button); send nothing.
    var learnOnly = false
    /// "Send here": use the page already open in the browser panel (and the field the cursor is in) instead of opening a site.
    var here = false
    /// Never bring KeyDo to the front or touch the clipboard; only the page's own scripts are used.
    var quiet = false

    init(target: PromptTarget, prompt: String, files: [String], learnOnly: Bool = false) {
        self.target = target
        self.prompt = prompt
        self.files = files
        self.learnOnly = learnOnly
    }
}

@MainActor enum PromptDispatcher {
    /// Opens the site in a new browser tab, then types the prompt, pastes the media and presses send.
    /// The browser window that is open, when the person keeps the browser in its own window. Prompts then go there instead of the side panel.
    static func windowBrowser() -> EzMeBrowserTabs? {
        guard BrowserOpenMode.current == "window" else { return nil }
        return EzMeBrowserTabs.lastWindow
    }

    static func start(_ request: PromptDispatchRequest, browser mainBrowser: EzMeBrowserTabs) {
        if request.here { Task { await startHere(request, browser: mainBrowser) }; return }
        let browser = windowBrowser() ?? mainBrowser
        if browser !== mainBrowser { _ = EzMeBrowserTabs.reuseWindow(url: nil) }
        let linked = browser.splitIsLinked
        browser.newTab(request.target.url)
        let tabID = linked ? browser.secondaryID : browser.selectedID
        browser.browserMessage = "Opening \(request.target.name)…"
        Task { await run(request, tabID: tabID, browser: browser) }
    }

    /// Fields a page usually types into, used after the field the cursor is in.
    private static let genericEditors = ["textarea", "div.ProseMirror[contenteditable='true']", "div.rich-editor[contenteditable]", "[contenteditable='true']", "div[role='textbox']", "input[type='text']", "input[type='search']", "input:not([type])"]
    private static let genericSenders = ["button[type='submit']", "button[aria-label*='Send' i]", "button[aria-label*='Submit' i]", "button[data-testid*='send' i]"]

    /// Looks at the page's focused element. If it is a place to type, marks it (and the send button nearest to it) so the normal sender can find it.
    private static let tagScript = """
    (function(){
      function deep(){var e=document.activeElement;while(e&&e.shadowRoot&&e.shadowRoot.activeElement){e=e.shadowRoot.activeElement;}return e;}
      window.__kdT=null;window.__kdS=null;
      var e=deep();
      if(!e||e===document.body||e===document.documentElement) return 'none';
      var tag=(e.tagName||'').toLowerCase();var type=(e.type||'').toLowerCase();
      var typing=tag==='textarea'||(tag==='input'&&['text','search','','email','url'].indexOf(type)>=0)||e.isContentEditable||e.getAttribute('role')==='textbox';
      if(!typing) return 'none';
      window.__kdT=e;e.setAttribute('data-kd-target','1');
      var node=e;
      for(var up=0;up<9&&node;up++){node=node.parentElement||(node.getRootNode&&node.getRootNode().host)||null;if(!node)break;
        var bs=node.querySelectorAll('button[type=submit],button[aria-label*=send i],button[aria-label*=submit i],button[data-testid*=send i],[role=button][aria-label*=send i],button[class*=send-button]');
        for(var i=0;i<bs.length;i++){var r=bs[i].getBoundingClientRect();if(r.width>0&&r.height>0){window.__kdS=bs[i];return 'cursor';}}
      }
      return 'cursor';
    })()
    """

    /// Sends to the page that is already open. A field the cursor is in comes first; otherwise the page's usual prompt box.
    private static func startHere(_ request: PromptDispatchRequest, browser mainBrowser: EzMeBrowserTabs) async {
        // The panel in this window and any browser window are both looked at; the field the cursor is in wins, then the page last used.
        var browsers = [mainBrowser]
        if let other = EzMeBrowserTabs.lastWindow, other !== mainBrowser { browsers = BrowserOpenMode.current == "window" ? [other, mainBrowser] : [mainBrowser, other] }
        var chosen: (id: String, web: WKWebView)?
        var browser = mainBrowser
        var cursor = false
        search: for candidateBrowser in browsers {
            var order = [candidateBrowser.selectedID]
            if candidateBrowser.splitEnabled, !candidateBrowser.secondaryID.isEmpty, candidateBrowser.secondaryID != candidateBrowser.selectedID { order.append(candidateBrowser.secondaryID) }
            for id in order {
                guard let web = candidateBrowser.webViews[id], !web.isLoading else { continue }
                if candidateBrowser.tabs.first(where: { $0.id == id })?.url.hasPrefix("ezme://") == true { continue }
                let state = (try? await web.evaluateJavaScript(tagScript)) as? String
                if state == "cursor" { chosen = (id, web); browser = candidateBrowser; cursor = true; break search }
                if chosen == nil { chosen = (id, web); browser = candidateBrowser }
            }
        }
        guard let chosen, let tab = browser.tabs.first(where: { $0.id == chosen.id }), !tab.url.hasPrefix("ezme://") else {
            browser.browserMessage = "Open the page you want in the browser (panel or window) first: an AI chat, a form, a message box. Click where the text should go, then press Send here."
            return
        }
        let host = URL(string: tab.url)?.host ?? tab.title
        let name = tab.title.isEmpty || tab.title == "Web page" ? host : tab.title
        let target = PromptTarget(name: name, url: tab.url,
                                  editor: (cursor ? ["[data-kd-target='1']"] : []) + genericEditors,
                                  send: genericSenders)
        let forward = PromptDispatchRequest(target: target, prompt: request.prompt, files: request.files)
        forward.quiet = true
        browser.browserMessage = cursor ? "Sending to the field your cursor is in on \(name)…" : "Sending to the open page \(name)…"
        await run(forward, tabID: chosen.id, browser: browser)
    }

    private static func literal(_ items: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: items), let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    private static func literal(_ item: String) -> String {
        let wrapped = literal([item])
        return String(wrapped.dropFirst().dropLast())
    }

    private static let findScript = """
    function kdRoots(){var roots=[document];for(var n=0;n<roots.length&&n<60;n++){var all=roots[n].querySelectorAll('*');for(var k=0;k<all.length;k++){if(all[k].shadowRoot)roots.push(all[k].shadowRoot);}}return roots;}
    function kdAll(sel){var out=[],roots=kdRoots();for(var n=0;n<roots.length;n++){try{var l=roots[n].querySelectorAll(sel);for(var i=0;i<l.length;i++)out.push(l[i]);}catch(e){}}return out;}
    function kdFind(sels){if(sels.indexOf("[data-kd-target='1']")>=0&&window.__kdT&&window.__kdT.isConnected)return window.__kdT;for(var i=0;i<sels.length;i++){var c=kdAll(sels[i]);var best=null,ba=0;for(var j=0;j<c.length;j++){var r=c[j].getBoundingClientRect();var st=getComputedStyle(c[j]);if(r.width>0&&r.height>0&&st.visibility!=='hidden'&&st.display!=='none'&&c[j].type!=='search'&&!(c[j].closest&&c[j].closest('nav,header'))){var a=r.width*r.height;if(a>ba){ba=a;best=c[j];}}}if(best){return best;}}return null;}
    """

    /// Reads the page: visible prompt boxes, file upload inputs and buttons that look like "Generate" or "Send".
    private static let analyzeScript = """
    (function(){
      function vis(e){var r=e.getBoundingClientRect();var s=getComputedStyle(e);return r.width>20&&r.height>10&&s.visibility!=='hidden'&&s.display!=='none';}
      function label(e){return (e.getAttribute('aria-label')||e.getAttribute('placeholder')||e.getAttribute('data-placeholder')||e.title||'').trim().slice(0,90);}
      var eds=[].slice.call(document.querySelectorAll('textarea,[contenteditable="true"],[role="textbox"],input[type="text"],input:not([type])')).filter(vis).map(function(e){var r=e.getBoundingClientRect();return {label:label(e),area:r.width*r.height};}).sort(function(a,b){return b.area-a.area;});
      var files=[].slice.call(document.querySelectorAll('input[type=file]')).map(function(i){return (i.getAttribute('accept')||'').toLowerCase();});
      var btns=[].slice.call(document.querySelectorAll('button,[role=button],a[class*=btn],div[class*=btn],div[class*=button]')).filter(vis).map(function(b){var r=b.getBoundingClientRect();return {text:(b.innerText||b.getAttribute('aria-label')||'').replace(/\\s+/g,' ').trim().slice(0,40),area:r.width*r.height};}).filter(function(b){return b.text.length>0&&b.text.length<=30&&/^(generate|create|send|submit|run|start|make|animate|render|go|imagine|produce)\\b/i.test(b.text);}).sort(function(a,b){return b.area-a.area;});
      return JSON.stringify({editors:eds.slice(0,4),files:files,buttons:btns.slice(0,4),title:document.title});
    })()
    """

    private struct AnalysisEditor: Decodable { var label: String }
    private struct AnalysisButton: Decodable { var text: String }
    private struct Analysis: Decodable { var editors: [AnalysisEditor]; var files: [String]; var buttons: [AnalysisButton]; var title: String }

    private static func learn(_ request: PromptDispatchRequest, tabID: String, browser: EzMeBrowserTabs) async {
        let name = request.target.name
        browser.browserMessage = "Reading \(name)… Sign in there if it asks."
        var steady = 0
        for _ in 0..<110 {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let web = browser.webViews[tabID], !web.isLoading else { continue }
            guard let json = try? await web.evaluateJavaScript(analyzeScript) as? String, let data = json.data(using: .utf8),
                  let found = try? JSONDecoder().decode(Analysis.self, from: data) else { continue }
            guard !found.editors.isEmpty || !found.files.isEmpty else { steady = 0; continue }
            steady += 1
            guard steady >= 2 else { continue } // the page has stopped changing
            let accept = found.files.joined(separator: " ")
            let kind = accept.contains("video") ? "video" : (accept.contains("image") || !found.files.isEmpty ? "image" : "chat")
            let hint = found.editors.first?.label ?? ""
            let button = found.buttons.first?.text ?? ""
            var parts: [String] = []
            parts.append(found.editors.isEmpty ? "no prompt box" : "prompt box" + (hint.isEmpty ? "" : " \u{201C}\(hint)\u{201D}"))
            parts.append(found.files.isEmpty ? "no upload slots" : "\(found.files.count) upload slot" + (found.files.count == 1 ? "" : "s"))
            parts.append(button.isEmpty ? "no start button found yet" : "button \u{201C}\(button)\u{201D}")
            let learned = LearnedPage(summary: parts.joined(separator: " · "), promptHint: hint, uploadSlots: found.files.count, kind: kind, generateLabel: button)
            PromptTargets.setLearned(learned, for: name)
            NotificationCenter.default.post(name: .keydoPromptTargetsChanged, object: nil)
            browser.browserMessage = "Read \(name): \(learned.summary)."
            return
        }
        browser.browserMessage = "Could not read \(name) yet. Sign in to it in the side panel, then choose \u{201C}Read the page again\u{201D}."
    }

    /// Puts files into the page like a person would: into its file inputs, else as a paste, else as a drop.
    /// Returns where they went ("input", "paste", "drop") or "none".
    private static func attach(_ files: [String], to web: WKWebView, editors: String) async -> String {
        _ = try? await web.evaluateJavaScript("window.__kdF={};window.__kdM={};'ok'")
        var index = 0
        for path in files {
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), data.count <= 120_000_000 else { continue }
            let ext = URL(fileURLWithPath: path).pathExtension
            let mime = UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
            _ = try? await web.evaluateJavaScript("window.__kdM[\(index)]={name:\(literal(URL(fileURLWithPath: path).lastPathComponent)),type:\(literal(mime))};window.__kdF[\(index)]='';'ok'")
            let chunk = 1_500_000 // a multiple of 3, so every piece is valid base64 on its own
            var offset = 0
            while offset < data.count {
                let piece = data.subdata(in: offset..<min(offset + chunk, data.count)).base64EncodedString()
                _ = try? await web.evaluateJavaScript("window.__kdF[\(index)]+='\(piece)';'ok'")
                offset += chunk
            }
            index += 1
        }
        guard index > 0 else { return "none" }
        let script = """
        (function(){\(findScript)
        var metas=window.__kdM||{},data=window.__kdF||{},files=[];
        Object.keys(metas).sort(function(a,b){return a-b;}).forEach(function(k){var bin=atob(data[k]||'');var arr=new Uint8Array(bin.length);for(var i=0;i<bin.length;i++)arr[i]=bin.charCodeAt(i);files.push(new File([arr],metas[k].name,{type:metas[k].type}));});
        window.__kdF={};window.__kdM={};
        if(!files.length)return 'none';
        function accepts(inp,f){var a=(inp.getAttribute('accept')||'').toLowerCase().trim();if(!a)return true;var ext='.'+f.name.split('.').pop().toLowerCase(),t=(f.type||'').toLowerCase();return a.split(',').some(function(p){p=p.trim();if(p===ext||p===t)return true;if(p.slice(-2)==='/*')return t.indexOf(p.slice(0,-1))===0;return false;});}
        function put(inp,list){var dt=new DataTransfer();list.forEach(function(f){dt.items.add(f);});inp.files=dt.files;inp.dispatchEvent(new Event('input',{bubbles:true}));inp.dispatchEvent(new Event('change',{bubbles:true}));}
        var remaining=files.slice(),placed=0;
        var home=window.__kdT&&window.__kdT.isConnected?window.__kdT.getRootNode():null;kdAll('input[type=file]').filter(function(i){return !i.disabled;}).sort(function(a,b){return (b.getRootNode()===home?1:0)-(a.getRootNode()===home?1:0);}).forEach(function(inp){
          var ok=remaining.filter(function(f){return accepts(inp,f);});if(!ok.length)return;
          if(inp.multiple){put(inp,ok);remaining=remaining.filter(function(f){return ok.indexOf(f)<0;});placed+=ok.length;}
          else{put(inp,[ok[0]]);remaining=remaining.filter(function(f){return f!==ok[0];});placed+=1;}
        });
        if(placed>0)return 'input';
        var el=kdFind(\(editors))||document.activeElement||document.body;el.focus();
        var dt=new DataTransfer();files.forEach(function(f){dt.items.add(f);});
        var ev;try{ev=new ClipboardEvent('paste',{bubbles:true,cancelable:true,clipboardData:dt});}catch(e){ev=new Event('paste',{bubbles:true,cancelable:true});try{Object.defineProperty(ev,'clipboardData',{value:dt});}catch(e2){}}
        if(!el.dispatchEvent(ev))return 'paste';
        var target=el.closest('[class*=drop],[class*=upload]')||el,handled=false;
        ['dragenter','dragover','drop'].forEach(function(type){var d;try{d=new DragEvent(type,{bubbles:true,cancelable:true,dataTransfer:dt});}catch(e){d=new Event(type,{bubbles:true,cancelable:true});try{Object.defineProperty(d,'dataTransfer',{value:dt});}catch(e2){}}
          if(!target.dispatchEvent(d)&&type==='drop')handled=true;});
        return handled?'drop':'none';})()
        """
        let result = try? await web.evaluateJavaScript(script)
        return (result as? String) ?? "none"
    }

    /// A prompt box found by what it is, for sites whose own selectors do not match: the biggest visible text area or editable box.
    private static let anyScript = """
    function kdAny(){var c=kdAll('textarea,[contenteditable="true"],[contenteditable=""],[role="textbox"],input[type="text"],input:not([type])').filter(function(e){var r=e.getBoundingClientRect();var s=getComputedStyle(e);return r.width>40&&r.height>18&&s.visibility!=='hidden'&&s.display!=='none'&&!e.disabled&&!e.readOnly&&e.type!=='search'&&e.type!=='password';});c.sort(function(a,b){var x=a.getBoundingClientRect(),y=b.getBoundingClientRect();return y.width*y.height-x.width*x.height;});return c[0]||null;}
    """

    /// Types the prompt into the site's prompt box. Returns false when no prompt box could be found.
    /// Plain text boxes take the text directly. Rich editors (ChatGPT, Claude, Gemini and most image sites) only count text that arrives
    /// as a real paste, so the prompt is pasted for real; typing it from script would show the words but leave the Send button off.
    private static func typePrompt(_ prompt: String, in web: WKWebView, editors: String, quiet: Bool = false) async -> Bool {
        let focus = """
        (function(){\(findScript)\(anyScript)
        var el=kdFind(\(editors))||kdAny(); if(!el) return 'none'; el.focus();
        if(el.tagName==='TEXTAREA'||el.tagName==='INPUT'){
          var text=\(literal(prompt));
          var proto=el.tagName==='TEXTAREA'?HTMLTextAreaElement.prototype:HTMLInputElement.prototype;
          Object.getOwnPropertyDescriptor(proto,'value').set.call(el,text);
          el.dispatchEvent(new Event('input',{bubbles:true}));
          el.dispatchEvent(new Event('change',{bubbles:true}));
          return 'ok';
        }
        document.execCommand('selectAll',false,null);
        return 'rich';})()
        """
        let state = (try? await web.evaluateJavaScript(focus)) as? String
        if state == "none" || state == nil { return false }
        if state == "ok" { return true }
        if quiet {
            // Quiet: the page's own insert command, no clipboard and no window change.
            let inside = """
            (function(){\(findScript)\(anyScript)
            var el=kdFind(\(editors))||kdAny(); if(!el) return 'none'; el.focus();
            var text=\(literal(prompt));
            document.execCommand('selectAll',false,null);
            var okIns=document.execCommand('insertText',false,text);
            if(!okIns||((el.innerText||el.textContent||'').trim().length===0)){
              el.textContent=text;
              try{el.dispatchEvent(new InputEvent('input',{bubbles:true,inputType:'insertText',data:text}));}catch(e){el.dispatchEvent(new Event('input',{bubbles:true}));}
            }
            return 'ok';})()
            """
            _ = try? await web.evaluateJavaScript(inside)
            try? await Task.sleep(nanoseconds: 300_000_000)
            return await promptPresent(prompt, in: web, editors: editors)
        }
        // A rich editor: paste the prompt for real, with the page focused.
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(prompt, forType: .string)
        NSApp.activate(ignoringOtherApps: true)
        web.window?.makeKeyAndOrderFront(nil)
        web.window?.makeFirstResponder(web)
        _ = web.tryToPerform(#selector(NSText.paste(_:)), with: nil)
        try? await Task.sleep(nanoseconds: 450_000_000)
        if await promptPresent(prompt, in: web, editors: editors) { return true }
        // Last resort: put the text in from script.
        let fallback = """
        (function(){\(findScript)\(anyScript)
        var el=kdFind(\(editors))||kdAny(); if(!el) return 'none'; el.focus();
        var text=\(literal(prompt));
        document.execCommand('selectAll',false,null);
        var okIns=document.execCommand('insertText',false,text);
        if(!okIns||((el.innerText||el.textContent||'').trim().length===0)){
          el.textContent=text;
          try{el.dispatchEvent(new InputEvent('input',{bubbles:true,inputType:'insertText',data:text}));}catch(e){el.dispatchEvent(new Event('input',{bubbles:true}));}
        }
        return 'ok';})()
        """
        return ((try? await web.evaluateJavaScript(fallback)) as? String) == "ok"
    }

    /// True when the prompt box still holds the start of the prompt (some sites clear it when a file is added).
    private static func promptPresent(_ prompt: String, in web: WKWebView, editors: String) async -> Bool {
        let head = String(prompt.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        let script = """
        (function(){\(findScript)\(anyScript)
        var el=kdFind(\(editors))||kdAny(); if(!el) return 'no';
        var v=(el.value!==undefined&&el.tagName!=='DIV')?el.value:(el.innerText||el.textContent||'');
        var norm=function(t){return (t||'').replace(/\\s+/g,' ').trim();};
        return norm(v).indexOf(norm(\(literal(head))))>=0?'yes':'no';})()
        """
        return ((try? await web.evaluateJavaScript(script)) as? String) == "yes"
    }

    /// Types the prompt and checks it stayed, trying a few times because pages re-draw their box while they load.
    private static func settlePrompt(_ prompt: String, in web: WKWebView, editors: String, quiet: Bool = false) async -> Bool {
        var typed = false
        for _ in 0..<3 {
            if await promptPresent(prompt, in: web, editors: editors) { return true }
            typed = await typePrompt(prompt, in: web, editors: editors, quiet: quiet)
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        // Reading the box back can fail on odd editors even when the typing worked; only a missing box counts as failure.
        return await promptPresent(prompt, in: web, editors: editors) || typed
    }

    private static func run(_ request: PromptDispatchRequest, tabID: String, browser: EzMeBrowserTabs) async {
        if request.learnOnly { await learn(request, tabID: tabID, browser: browser); return }
        let name = request.target.name
        let editors = literal(request.target.editor)
        let senders = literal(request.target.send)

        // 1. Wait for the page and its prompt box. A page that shows its upload input first is given time to draw the prompt box too.
        var web: WKWebView?
        var fileOnlyRounds = 0
        for _ in 0..<200 {
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard let candidate = browser.webViews[tabID], !candidate.isLoading else { continue }
            let found = try? await candidate.evaluateJavaScript("(function(){\(findScript)\(anyScript) if(kdFind(\(editors))||kdAny()) return 'editor'; return document.querySelector('input[type=file]')?'file':'no';})()")
            let state = (found as? String) ?? "no"
            if state == "editor" { web = candidate; break }
            if state == "file" {
                fileOnlyRounds += 1
                if fileOnlyRounds >= 25 || request.prompt.isEmpty { web = candidate; break }
            }
        }
        guard let web else {
            browser.browserMessage = "Could not find the \(name) prompt box. Sign in to \(name) in the side panel, then press the button again."
            return
        }

        // 2. Type the prompt, and make sure it is really in the box.
        var promptOK = true
        if !request.prompt.isEmpty {
            promptOK = await settlePrompt(request.prompt, in: web, editors: editors, quiet: request.quiet)
        } else {
            _ = try? await web.evaluateJavaScript("(function(){\(findScript)\(anyScript) var el=kdFind(\(editors))||kdAny(); if(el){el.focus();} return 'ok';})()")
        }

        // 3. Attach the media: into the page's own upload inputs when it has them, else as a paste or a drop.
        let files = request.files.filter { FileManager.default.fileExists(atPath: $0) }
        if !files.isEmpty {
            try? await Task.sleep(nanoseconds: 400_000_000)
            var placed = await attach(files, to: web, editors: editors)
            if placed == "none" && request.quiet {
                browser.browserMessage = "\(name) would not take the media quietly. Press Copy media, click the box and paste with \u{2318}V."
            } else if placed == "none" {
                // Last resort: a real paste from the clipboard, with the prompt box focused.
                _ = try? await web.evaluateJavaScript("(function(){\(findScript) var el=kdFind(\(editors)); if(el){el.focus();} return 'ok';})()")
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                if files.count == 1, let image = NSImage(contentsOfFile: files[0]), ["png", "jpg", "jpeg", "heic", "webp", "tiff", "bmp"].contains(URL(fileURLWithPath: files[0]).pathExtension.lowercased()) {
                    pasteboard.writeObjects([image])
                } else {
                    pasteboard.writeObjects(files.map { URL(fileURLWithPath: $0) as NSURL })
                }
                NSApp.activate(ignoringOtherApps: true)
                web.window?.makeKeyAndOrderFront(nil)
                web.window?.makeFirstResponder(web)
                _ = web.tryToPerform(#selector(NSText.paste(_:)), with: nil)
                placed = "clipboard"
            }
            if placed != "none" { browser.browserMessage = "Attached \(files.count) file\(files.count == 1 ? "" : "s") to \(name) (\(placed))…" }
            let bytes = files.reduce(0.0) { total, path in
                total + Double((try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.doubleValue ?? 0)
            }
            let wait = min(3.0 + bytes / 1_000_000 * 0.6, 25.0)
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            // Some sites clear the prompt box when a file is added, so put the prompt back if it went.
            if !request.prompt.isEmpty { promptOK = await settlePrompt(request.prompt, in: web, editors: editors, quiet: request.quiet) }
        } else {
            try? await Task.sleep(nanoseconds: 350_000_000)
        }

        // 4. Press send as soon as the site allows it.
        let click = """
        (function(){\(findScript)
        var sels=\(senders);
        var mine=window.__kdS;if(mine&&mine.isConnected){var mr=mine.getBoundingClientRect();if(mr.width>0&&mr.height>0&&!mine.disabled&&mine.getAttribute('aria-disabled')!=='true'){mine.click();return 'clicked';}}
        for(var i=0;i<sels.length;i++){var c=kdAll(sels[i]);for(var j=0;j<c.length;j++){var b=c[j];var r=b.getBoundingClientRect();
          if(r.width>0&&r.height>0&&!b.disabled&&b.getAttribute('aria-disabled')!=='true'){b.click();return 'clicked';}}}
        var want=\(literal(request.target.learned?.generateLabel ?? "")).toLowerCase();
        var all=kdAll('button,[role=button],a[class*=btn],div[class*=btn],div[class*=button]');
        for(var k=0;k<all.length;k++){var b=all[k];var r=b.getBoundingClientRect();if(!(r.width>0&&r.height>0))continue;
          var t=(b.innerText||b.getAttribute('aria-label')||'').replace(/\\s+/g,' ').trim().toLowerCase();if(!t||t.length>60)continue;
          var hit=want?(t===want||t.indexOf(want)===0||t.split(/[\\s(]/)[0]===want.split(/[\\s(]/)[0]):/^(generate|create|send|submit|run|start|animate|make|imagine)\\b/.test(t);
          var off=b.disabled||b.getAttribute('aria-disabled')==='true'||/disabled/.test(b.className||'');
          if(hit&&!off){b.click();return 'clicked';}}
        return 'wait';})()
        """
        if !promptOK {
            // The page would not take the prompt: keep it on the clipboard so one paste finishes the job.
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(request.prompt, forType: .string)
            browser.browserMessage = "\(name) would not take the typed prompt, so it is copied. Click the prompt box and press \u{2318}V."
            return
        }
        for _ in 0..<40 {
            let result = try? await web.evaluateJavaScript(click)
            if (result as? String) == "clicked" {
                browser.browserMessage = "Sent to \(name)."
                return
            }
            try? await Task.sleep(nanoseconds: 750_000_000)
        }
        let enter = "(function(){\(findScript)\(anyScript) var el=kdFind(\(editors))||kdAny(); if(!el) return 'none'; el.focus(); ['keydown','keypress','keyup'].forEach(function(t){el.dispatchEvent(new KeyboardEvent(t,{key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true}));}); return 'enter';})()"
        _ = try? await web.evaluateJavaScript(enter)
        browser.browserMessage = "The prompt is in \(name). Press send there if it did not start."
    }
}


/// The four steps across the top, each with a short line under it.
struct PromptStepper: View {
    var steps: [(Int, String, String, Bool)]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(spacing: 10) {
                    ZStack {
                        Circle().fill(step.3 ? Butter.coral : Butter.coral.opacity(0.12)).frame(width: 34, height: 34)
                        if step.3 { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white) }
                        else { Text("\(step.0)").font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.coral) }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(step.1).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.cocoa)
                        Text(step.2).font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                    }
                }
                if index < steps.count - 1 {
                    Rectangle().fill(Butter.coral.opacity(0.18)).frame(height: 2).frame(maxWidth: .infinity).padding(.horizontal, 12)
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(Butter.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.coral.opacity(0.14)))
        .transaction { $0.animation = nil }
    }
}


/// Tones for rewriting and rephrasing a prompt.
enum RewriteTone {
    static let all = ["Clear", "Professional", "Friendly", "Persuasive", "Concise", "Detailed", "Creative", "Formal", "Casual", "Confident"]

    static func guidance(_ tone: String) -> String {
        switch tone {
        case "Professional": return "Tone: professional, precise and calm, like a senior colleague."
        case "Friendly": return "Tone: warm and friendly, plain words, short sentences."
        case "Persuasive": return "Tone: persuasive. Lead with the benefit, give one strong reason, end with a clear ask."
        case "Concise": return "Tone: as short as possible. Cut every word that does not change the meaning."
        case "Detailed": return "Tone: thorough. State the goal, the context, the format wanted and what good looks like."
        case "Creative": return "Tone: vivid and original, with concrete images, never clich\u{E9}s."
        case "Formal": return "Tone: formal and respectful, complete sentences, no slang."
        case "Casual": return "Tone: relaxed and conversational, like a message to a friend."
        case "Confident": return "Tone: confident and direct, no hedging words such as maybe or just."
        default: return "Tone: clear, natural and easy to follow."
        }
    }
}
