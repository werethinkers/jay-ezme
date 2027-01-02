import SwiftUI

/// Settings: turn the keyboard on, try it, and where to go in the iPhone's Settings.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var trial = ""
    @AppStorage("keydo.name") private var name = ""
    @AppStorage("keydo.aloud") private var aloud = true
    @AppStorage("keydo.morning") private var morning = false

    var body: some View {
        KDScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Settings").font(ZervaFonts.text(34, .bold))
                    KDHeading(text: "You")
                    KDTextField(placeholder: "Your name, for cards", text: $name)
                    VStack(spacing: 14) {
                        Toggle("KeyDo talks back", isOn: $aloud)
                        Toggle("Ask for my plan every morning", isOn: Binding(get: { morning }, set: { on in
                            morning = on
                            Task { @MainActor in if !(await Reminders.morning(on)) { morning = false; model.say("Allow notifications for KeyDo in Settings") } }
                        }))
                    }
                    .font(ZervaFonts.text(16, .semibold)).foregroundColor(Butter.cocoa).tint(Butter.coral).kdCard()
                    if !model.facts.isEmpty {
                        KDHeading(text: "What KeyDo remembers")
                        ForEach(model.facts, id: \.self) { fact in
                            HStack { Text(fact).font(ZervaFonts.text(15)).foregroundColor(Butter.cocoa); Spacer(); Button { model.facts.removeAll { $0 == fact } } label: { Image(systemName: "xmark").foregroundColor(Butter.inkMuted) }.accessibilityLabel("Forget this") }.kdCard(padding: 12, radius: 14)
                        }
                    }
                    KDHeading(text: "Turn on the keyboard")
                    VStack(alignment: .leading, spacing: 12) {
                        step(1, "Open Settings, then General, Keyboard, Keyboards, Add New Keyboard, and choose KeyDo.")
                        step(2, "Tap KeyDo in that list and turn on Allow Full Access. The tools and voice need it.")
                        step(3, "In any app, hold the globe key and choose KeyDo.")
                        Button("Open iPhone Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(KDProminentStyle())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kdCard()
                    KDHeading(text: "In the keyboard")
                    KeyboardToolsView()
                    KDHeading(text: "Try it here")
                    KDTextField(placeholder: "Tap here and switch to KeyDo", text: $trial, lines: 2...4)
                    KDHeading(text: "About")
                    HStack(spacing: 12) {
                        KDMark(size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("KeyDo").font(ZervaFonts.text(17, .bold))
                            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                                .font(ZervaFonts.text(14)).foregroundColor(Butter.inkMuted)
                        }
                        Spacer()
                    }
                    .kdCard(padding: 12, radius: 16)
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(ZervaFonts.text(14, .bold)).foregroundColor(Butter.onCoral)
                .frame(width: 26, height: 26).background(Circle().fill(Butter.coral))
            Text(text).font(ZervaFonts.text(15)).foregroundColor(Butter.cocoa)
        }
    }
}
