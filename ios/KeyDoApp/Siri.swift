import AppIntents
import Foundation

/// "Hey Siri, make a card with KeyDo". These also show up in Shortcuts, Spotlight and on the Action button.
struct TalkIntent: AppIntent {
    static var title: LocalizedStringResource = "Talk to KeyDo"
    static var description = IntentDescription("Opens KeyDo and listens.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Doorbell.shared.ring = .talk; return .result() }
}
struct CardIntent: AppIntent {
    static var title: LocalizedStringResource = "Make a card"
    static var description = IntentDescription("Opens KeyDo on a new card.")
    static var openAppWhenRun = true
    @Parameter(title: "Name", default: "") var name: String
    @MainActor func perform() async throws -> some IntentResult { Doorbell.shared.ring = .card(name); return .result() }
}
struct ReplyIntent: AppIntent {
    static var title: LocalizedStringResource = "Write a reply"
    static var description = IntentDescription("Opens KeyDo to answer a message.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Doorbell.shared.ring = .reply; return .result() }
}
struct KeyDoPhrases: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TalkIntent(), phrases: ["Talk to \(.applicationName)", "Ask \(.applicationName)"], shortTitle: "Talk", systemImageName: "waveform")
        AppShortcut(intent: CardIntent(), phrases: ["Make a card with \(.applicationName)", "Birthday card with \(.applicationName)"], shortTitle: "Card", systemImageName: "gift")
        AppShortcut(intent: ReplyIntent(), phrases: ["Write a reply with \(.applicationName)"], shortTitle: "Reply", systemImageName: "arrowshape.turn.up.left")
    }
}
/// What Siri, a notification or the keyboard asked for, until the app is on screen.
@MainActor final class Doorbell: ObservableObject {
    enum Ring: Equatable { case talk, card(String), reply }
    static let shared = Doorbell()
    @Published var ring: Ring?
}
