import SwiftUI

@main
struct KeyDoMain: App {
    @StateObject private var model = AppModel()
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
                .onChange(of: scenePhase) { phase in
                    if phase == .active { model.refreshInstalledApps() }
                }
        }
    }
}

/// The page, the dock at the bottom, and the small coral message that says what just happened.
struct RootView: View {
    @EnvironmentObject var model: AppModel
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
        .sheet(isPresented: $model.showDictation) { VoiceView() }
    }
}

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
