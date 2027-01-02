import SwiftUI
import UserNotifications

@main
struct KeyDoMain: App {
    @StateObject private var model = AppModel()
    @UIApplicationDelegateAdaptor(Notes.self) private var notes
    @Environment(\.scenePhase) private var scenePhase

    init() {
        ZervaFonts.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(Butter.coral)
                .onOpenURL { model.handle($0) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.refreshInstalledApps() }
                }
        }
    }
}

/// A tap on a birthday reminder opens the card with the name already on it.
final class Notes: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool { UNUserNotificationCenter.current().delegate = self; return true }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let name = response.notification.request.content.userInfo["card"] as? String, morning = response.notification.request.identifier == "keydo.morning"
        Task { @MainActor in if let name { Doorbell.shared.ring = .card(name) } else if morning { Doorbell.shared.ring = .talk } }
        done()
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void) { show([.banner, .sound]) }
}

/// The page, the dock at the bottom, and the small coral message that says what just happened.
struct RootView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var bell = Doorbell.shared
    @Namespace private var glide

    var body: some View {
        ZStack(alignment: .top) {
            Butter.butter.ignoresSafeArea()
            Group {
                switch model.tab {
                case .today: TodayView()
                case .shortcuts: ShortcutListView()
                case .tools: ToolsView()
                case .settings: SettingsView()
                }
            }
            if let toast = model.toast {
                Text(toast)
                    .font(ZervaFonts.text(15, .semibold))
                    .foregroundColor(Butter.onCoral)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Butter.coral))
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.toast)
        .safeAreaInset(edge: .bottom) { KDDock(tab: $model.tab, glide: glide) }
        .sheet(isPresented: $model.showDictation, onDismiss: { model.dictateForKeyboard = false }) { VoiceView(forKeyboard: model.dictateForKeyboard) }
        .sheet(isPresented: Binding(get: { model.card != nil }, set: { if !$0 { model.card = nil } })) { CardView(card: model.card ?? Card()) }
        .sheet(isPresented: Binding(get: { model.reply != nil }, set: { if !$0 { model.reply = nil } })) { ReplyView(tone: model.reply ?? "friendly") }
        .sheet(isPresented: Binding(get: { model.poster != nil }, set: { if !$0 { model.poster = nil; model.posterWish = "" } })) { PosterView(poster: model.poster ?? Poster(), wish: model.posterWish) }
        #if DEBUG
        .onAppear { Self.show(UserDefaults.standard.string(forKey: "shot") ?? "", model) }
        #endif
        .onChange(of: bell.ring, initial: true) { _, ring in
            guard let ring else { return }
            bell.ring = nil
            switch ring {
            case .talk: model.showDictation = true
            case .reply: model.openReply("friendly")
            case .card(let name): var card = Card(); card.name = name; model.openCard(card)
            }
        }
    }
}

#if DEBUG
extension RootView {
    /// Only for the pictures of the test build: opens one page with made-up names.
    static func show(_ page: String, _ model: AppModel) {
        if page.isEmpty { return }
        model.plan = "Send Olivia the final poster"
        var card = Card()
        card.name = "Olivia"; card.from = "Leo"
        switch page {
        case "card": model.card = card
        case "sticker": card.design = "sticker"; card.name = "Mia"; card.tone = 1; model.card = card
        case "certificate": card.occasion = "certificate"; card.name = "Olivia Carter"; card.message = "for finishing the design course"; model.card = card
        case "reply": model.reply = "friendly"
        case "poster": var one = Poster(); one.title = "Coffee Morning"; one.line = "Come and say hello"; one.foot = "Saturday at 9"; one.theme = "coffee"; model.poster = one
        case "talk": model.showDictation = true
        case "tools": model.tab = .tools
        case "settings": model.tab = .settings
        default: break
        }
    }
}
#endif

/// The charcoal dock, like the Mac app's: a white pill glides to the place you choose.
struct KDDock: View {
    @Binding var tab: AppModel.Tab
    var glide: Namespace.ID

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppModel.Tab.allCases, id: \.self) { item in
                let active = item == tab
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { tab = item }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.symbol).font(.system(size: 17, weight: .semibold))
                        Text(item.rawValue).font(ZervaFonts.text(11.5, active ? .bold : .medium))
                    }
                    .foregroundColor(active ? Butter.dockInk : Color.white.opacity(0.86))
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Butter.dockChosen)
                                .matchedGeometryEffect(id: "kdDock", in: glide)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(KDPressStyle(scale: 0.92))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Butter.deep))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Butter.dockLine, lineWidth: 1))
        .padding(.horizontal, 16).padding(.bottom, 6)
    }
}
